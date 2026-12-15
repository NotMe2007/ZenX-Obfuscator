local loadstring = loadstring or load -- Lua 5.2+ only has load
-- Upstream issue #85: source parentheses were written on top of the ones the
-- unparser adds, giving ((a+b)). Only (f()) and (...) need them kept, since
-- they cut a call down to one value. Every case must still mean the same.
local Prometheus = require('src.prometheus')
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error

local source = [[
local G, V, y = ...
local function f(...) return ... end
local t = {x = 7}
local out = {}
local function add(...) for i = 1, select("#", ...) do out[#out + 1] = tostring((select(i, ...))) end end
add((G + V) * y, G + (V * y), (G - V) - y, G - (V - y), (G - V) - (y - G))
add(not (G == V), (not G) == V, -(G + V), -(-G), (-2) ^ G, -(2) ^ G, (-G) ^ 2)
add(((f or print))(1), (f(1, 2)), select("#", (f(1, 2, 3))), select("#", f(1, 2, 3)))
add(("abc"):upper(), (t).x, ({1, 2})[2], #("ab" .. "c"), (G < V) == true)
add((G and V) or y, G and (V or y), (G or V) and y, ("a" .. "b") .. "c", 2 ^ (3 ^ 2), (2 ^ 3) ^ 2)
add((function(a) return a * 2 end)(21), (f)(5), ((f))(6), (...))
return table.concat(out, ",")
]]

local function run(code)
    return assert(loadstring(code))(3, 4, 5)
end
local expected = run(source)
for _, preset in ipairs({'Minify', 'Roblox', 'Weak'}) do
    local config = require('src.presets')[preset]
    local generated = Prometheus.Pipeline:fromConfig({LuaVersion = 'Lua51', Seed = 5, Steps = config.Steps})
        :apply(source)
    assert(run(generated) == expected, preset .. ': parentheses changed the result')
    if preset == 'Minify' then
        -- like ((e+X)) or ((B or print)): two pairs around one plain expression
        assert(not generated:find('%(%([^()]*%)%)'), 'Minify still writes doubled parentheses: ' .. generated)
        assert(generated:find('(-2)^', 1, true), '(-2)^x must keep its parentheses')
    end
end
print('parentheses checks passed')
