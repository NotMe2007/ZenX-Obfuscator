-- Checks the tamper lock: an obfuscated script must refuse to run after a
-- string, a number or a whole record of its protected data is changed or cut out.
-- usage: lua5.1 tests/luau/tamper_check.lua   (from the repo root, needs luau)
local LUA = os.getenv("LUA") or "lua5.1"
local LUAU = os.getenv("LUAU") or "luau"
local tmp = os.tmpname()
local src, obf, bad = tmp .. ".src.lua", tmp .. ".obf.lua", tmp .. ".bad.lua"

local function write(path, text)
	local f = assert(io.open(path, "wb")); f:write(text); f:close()
end
local function read(path)
	local f = assert(io.open(path, "rb")); local text = f:read("*a"); f:close(); return text
end
local function run(path)
	local p = io.popen(LUAU .. " " .. path .. " 2>&1")
	local out = p:read("*a"); p:close()
	return out
end

write(src, [[
local function checkKey(key: string): boolean
	return key == "ZENX-1234"
end
if not checkKey("wrong") then
	print("bad key, stopping")
	return
end
print("secret feature unlocked")
]])

local failures = 0
for _, preset in ipairs({"Vmify", "RobloxVM", "Medium", "Strong"}) do
	local status = os.execute(LUA .. " cli.lua --nocolors --LuaU --preset " .. preset .. " --out " .. obf .. " " .. src .. " > /dev/null")
	assert(status == 0 or status == true, "obfuscation failed for preset " .. preset)
	local code = read(obf)
	local expected = run(obf)
	if expected ~= "bad key, stopping\n" then
		print("FAIL tamper [" .. preset .. "]: untouched script printed: " .. expected)
		failures = failures + 1
	end
	-- The VM data is packed into one long quoted string (vm/data.lua): the
	-- longest string literal in the output.
	local best, bestStart, bestEnd = 0, nil, nil
	local i = 1
	while i <= #code do
		local ch = code:sub(i, i)
		if ch == '"' or ch == "'" then
			local j = i + 1
			while j <= #code and code:sub(j, j) ~= ch do
				if code:sub(j, j) == "\\" then j = j + 1 end
				j = j + 1
			end
			if j - i - 1 > best then best, bestStart, bestEnd = j - i - 1, i + 1, j - 1 end
			i = j + 1
		else
			i = i + 1
		end
	end
	local cases = {}
	if bestStart and best > 200 then
		local data = code:sub(bestStart, bestEnd)
		-- Swap two different neighbouring digits in the middle
		local middle = math.floor(#data / 2)
		local k = middle
		while k < #data and data:sub(k, k) == data:sub(k + 1, k + 1) do k = k + 1 end
		local swapped = data:sub(1, k - 1) .. data:sub(k + 1, k + 1) .. data:sub(k, k) .. data:sub(k + 2)
		cases["edit a number"] = code:sub(1, bestStart - 1) .. swapped .. code:sub(bestEnd + 1)
		-- Cut a piece out
		cases["cut a record"] = code:sub(1, bestStart - 1) .. data:sub(1, middle) .. data:sub(middle + 13)
			.. code:sub(bestEnd + 1)
	end
	if not cases["cut a record"] or not cases["edit a number"] then
		print("FAIL tamper [" .. preset .. "]: could not find the protected data")
		failures = failures + 1
	end
	for name, changed in pairs(cases) do
		if not changed or changed == code then
			print("FAIL tamper [" .. preset .. "] " .. name .. ": could not find the data to change")
			failures = failures + 1
		else
			write(bad, changed)
			local out = run(bad)
			if out:find("secret feature unlocked", 1, true) or out == expected then
				print("FAIL tamper [" .. preset .. "] " .. name .. ": the changed script still ran: " .. out)
				failures = failures + 1
			end
		end
	end
end
os.remove(src); os.remove(obf); os.remove(bad); os.remove(tmp)
print("tamper checks: " .. (failures == 0 and "passed" or (failures .. " failed")))
os.exit(failures == 0 and 0 or 1)
