-- Luau generalized iteration: for k, v in tbl do
local arr = { "a", "b", "c" }
local out = {}
for i, v in arr do
	out[#out + 1] = `{i}={v}`
end
print(table.concat(out, " "))

local sum = 0
for _, v in { 1, 2, 3, 4 } do
	sum += v
end
print(sum)

local Range = {}
Range.__iter = function(self)
	local i = self.from - 1
	return function()
		i += 1
		if i <= self.to then
			return i, i * i
		end
		return nil
	end
end
local r = setmetatable({ from = 2, to = 5 }, Range)
for i, sq in r do
	print("range", i, sq)
end

local calls = 0
local callable = setmetatable({}, {
	__call = function(self, state, control)
		calls += 1
		if calls <= 3 then
			return calls
		end
		return nil
	end,
})
for n in callable do
	print("callable", n)
end

local function getItems()
	return { x = 1 }
end
for k, v in getItems() do
	print("call result", k, v)
end

local hidden = setmetatable({ real = true }, { __index = function() return "fallback" end })
for k, v in hidden do
	print("plain table with metatable", k, v)
end

for k, v in pairs({ only = "pairs" }) do
	print(k, v)
end
for i, v in ipairs({ "ip" }) do
	print(i, v)
end
for k, v in next, { n = "next" } do
	print(k, v)
end
local nested = { { 1, 2 }, { 3 } }
local flat = {}
for _, inner in nested do
	for _, v in inner do
		flat[#flat + 1] = v
	end
end
print(table.concat(flat, ","))
