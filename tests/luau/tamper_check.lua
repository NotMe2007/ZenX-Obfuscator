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
for _, preset in ipairs({"Vmify", "Medium", "Strong"}) do
	local status = os.execute(LUA .. " cli.lua --nocolors --LuaU --preset " .. preset .. " --out " .. obf .. " " .. src .. " > /dev/null")
	assert(status == 0 or status == true, "obfuscation failed for preset " .. preset)
	local code = read(obf)
	local expected = run(obf)
	if expected ~= "bad key, stopping\n" then
		print("FAIL tamper [" .. preset .. "]: untouched script printed: " .. expected)
		failures = failures + 1
	end
	-- The VM data is the only "{{{" in the output: data table, first shard, first record
	local found = code:find("{{{", 1, true)
	local cases = {}
	if found then
		local recordStart = found + 2
		local depth, i, quote = 0, recordStart, nil
		while i <= #code do
			local ch = code:sub(i, i)
			if quote then
				if ch == "\\" then i = i + 1 elseif ch == quote then quote = nil end
			elseif ch == '"' or ch == "'" then
				quote = ch
			elseif ch == "{" then
				depth = depth + 1
			elseif ch == "}" then
				depth = depth - 1
				if depth == 0 then break end
			end
			i = i + 1
		end
		local recordEnd = i
		local after = code:sub(recordEnd + 1, recordEnd + 1)
		local cutEnd = (after == "," or after == ";") and recordEnd + 1 or recordEnd
		cases["cut a record"] = code:sub(1, recordStart - 1) .. code:sub(cutEnd + 1)
		local fieldEnd = code:find("[,;]", recordStart)
		if fieldEnd and fieldEnd < recordEnd then
			cases["edit a number"] = code:sub(1, fieldEnd - 1) .. "+1" .. code:sub(fieldEnd)
		end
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
