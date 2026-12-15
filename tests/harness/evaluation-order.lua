local loadstring = loadstring or load -- Lua 5.2+ only has load
-- Lua reads a local of the running function when the instruction runs, so a
-- call on the right that changes that local is seen: `x + f()`, `x[f()]`,
-- `t[k] = f()` and `{[k] = f()}`. Fields, globals, upvalues and `..` operands
-- are read before. The VM and Cff must match (found with upstream PR #251's tests).
local Prometheus = require('src.prometheus')
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error

local source = [[
local out = {}
local function add(v) out[#out + 1] = tostring(v) end
local value = 20
local function rhs() value = 100; return 50 end
add(value + rhs()); value = 20; add(value - rhs()); value = 20; add(value < rhs())
value = 20; add(value .. rhs())
local t, k = {}, "a"
local function setk() k = "b"; return 1 end
t[k] = setk()
add(t.a); add(t.b)
local key = "x"
local function f() key = "y"; return 5 end
local tt = {[key] = f()}
add(tt.x); add(tt.y)
local obj = {v = 1}
local function swap() obj = {v = 2}; return 0 end
add(obj.v + swap())
local o2 = {v = 1}
local function swap2() o2 = {v = 2}; return "v" end
add(o2[swap2()])
up = 20
local function grhs() up = 100; return 50 end
add(up + grhs())
local function outer()
	local u = 20
	return function()
		local function bump() u = 100; return 50 end
		return u + bump()
	end
end
add(outer()())
local n = 0
for _, v in function(_, c) if c == nil then return false, 5 elseif c == false then return 1, 6 end end, nil, nil do n = n + v end
add(n)
return table.concat(out, ",")
]]

local expected = assert(loadstring(source))()
assert(expected == "150,50,false,2050,nil,1,nil,5,1,2,70,70,11", "host Lua changed: " .. expected)
for _, preset in ipairs({'Vmify', 'Cff', 'Weak', 'Medium', 'Strong'}) do
    local config = require('src.presets')[preset]
    local generated = Prometheus.Pipeline:fromConfig({LuaVersion = 'Lua51', Seed = 9, Steps = config.Steps})
        :apply(source)
    local got = assert(loadstring(generated))()
    assert(got == expected, preset .. ': evaluation order changed: ' .. tostring(got))
end
print('evaluation order checks passed')
