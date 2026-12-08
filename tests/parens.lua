-- (f()) and (...) must give exactly one value, wherever they are used
local function two() return 1, 2 end
local obj = {}
function obj:pair() return "x", "y" end

local s = "a1a2"
print(tonumber((s:gsub("a", ""))))
print(select("#", (two())))
print(select("#", (obj:pair())))

local function count(...) return select("#", (...)) end
print(count(5, 6, 7))

local t = {(two())}
print(#t)

local function ret() return (two()) end
print(select("#", ret()))

local a, b = (two())
print(a, b)

local c, d
c, d = (obj:pair())
print(c, d)

-- without parens everything stays multi-value
print(select("#", two()))
print(#{two()})
