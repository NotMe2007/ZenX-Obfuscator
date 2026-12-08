-- Luau floor division
print(7 // 2, -7 // 2, 7.5 // 2, 7 // -2, 1 // 0 == math.huge)
local a = 17
a //= 5
print(a)
local t = { v = 100 }
t.v //= 7
print(t.v)
local function half(x)
	return x // 2
end
print(half(9), half(-9))
local V = setmetatable({}, {
	__idiv = function(lhs, rhs)
		return "idiv:" .. tostring(rhs)
	end,
})
print(V // 3)
local total = 0
for i = 1, 20 do
	total += i // 3
end
print(total)
local counter = 1000
local function make()
	return function()
		counter //= 2
		return counter
	end
end
local step = make()
print(step(), step(), step())
