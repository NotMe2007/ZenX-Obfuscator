local loadstring = loadstring or load -- Lua 5.2+ only has load
-- ZenX: Strong uses scientific number literals. math.log10 is gone in Lua 5.3+
-- (the web page runs Lua 5.4), so building must not need it.
math.log10 = nil
local Prometheus = require("src.prometheus")
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error
local oldPath = package.path
package.path = "src/?.lua;" .. package.path
local NumbersToExpressions = require("prometheus.steps.NumbersToExpressions")
local Unparser = require("prometheus.unparser")
package.path = oldPath
local unparser = Unparser:new({LuaVersion = "Lua51"})

local step = NumbersToExpressions:new({
    InternalThreshold = 0,
    NumberRepresentationMutation = true,
    AllowedNumberRepresentations = {"scientific"},
})
math.randomseed(3)
for _, value in ipairs({1, 7, 10, 99, 100, 1000, 12345, 0.5, 0.001, 123.25, 1e15, -42, 65520}) do
    for _ = 1, 5 do
        local code = unparser:unparseExpression(step:CreateNumberExpression(value, 0), 0)
        local actual = assert(loadstring("return " .. code))()
        assert(actual == value, "scientific literal changed " .. value .. " into " .. code)
    end
end

-- Zero literals keep their sign (1/-0 is -inf).
local negative = Prometheus.Pipeline:fromConfig({
    LuaVersion = "Lua51", Seed = 1,
    Steps = {{Name = "NumbersToExpressions", Settings = {}}},
}):apply("local function z() return -0.0 end return 1 / z()") -- (-0.0: on Lua 5.3+ an integer -0 has no sign)
assert(assert(loadstring(negative))() == -math.huge, "NumbersToExpressions turned -0 into +0")
print("NumbersToExpressions works without math.log10 and keeps -0")
