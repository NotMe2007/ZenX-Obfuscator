-- Luau function attributes
@native
local function sum(n)
	local s = 0
	for i = 1, n do
		s += i
	end
	return s
end

@checked
function globalAdd(a: number, b: number): number
	return a + b
end

local M = {}
@native
function M.mul(a, b)
	return a * b
end

@deprecated
local function old()
	return "old"
end

print(sum(10), globalAdd(1, 2), M.mul(3, 4), old())
