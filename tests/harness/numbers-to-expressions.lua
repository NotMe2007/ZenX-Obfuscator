local loadstring = loadstring or load -- Lua 5.2+ only has load
local Prometheus = require("src.prometheus")
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error
local oldPath = package.path
package.path = "src/?.lua;" .. package.path
local NumbersToExpressions = require("prometheus.steps.NumbersToExpressions")
local Unparser = require("prometheus.unparser")
package.path = oldPath
local unparser = Unparser:new({LuaVersion = "Lua51"})

-- Exercise every representation directly, including recursive/depth-limit paths.
-- Infinity previously produced invalid scientific/hex text or looped in binary.
for _, representation in ipairs({"hex", "binary", "scientific", "normal"}) do
    for _, mutation in ipairs({false, true}) do
        local step = NumbersToExpressions:new({
            InternalThreshold = 0,
            NumberRepresentationMutation = mutation,
            AllowedNumberRepresentations = {representation},
        })
        for _, depth in ipairs({0, 1, 16}) do
            for _, value in ipairs({math.huge, -math.huge, 0/0}) do
                local node = step:CreateNumberExpression(value, depth)
                local code = unparser:unparseExpression(node, 0)
                local actual = assert(loadstring("return " .. code))()
                assert(type(actual) == "number", representation .. ": " .. code)
                if value ~= value then
                    assert(actual ~= actual, representation .. ": lost NaN")
                else
                    assert(actual == value, representation .. ": changed infinity")
                end
            end
        end
    end
end

-- Hex formatting has a host-dependent integer range; overflow must preserve
-- the original number. Also check ordinary hex values still work.
local hex = NumbersToExpressions:new({
    InternalThreshold = 0,
    NumberRepresentationMutation = true,
    AllowedNumberRepresentations = {"hex"},
})
for _, value in ipairs({0, 255, 2^32, 2^53, 2^63, 2^64, 1.23e30, 1.7976931348623157e308}) do
    local code = unparser:unparseExpression(hex:CreateNumberExpression(value, 1), 0)
    assert(assert(loadstring("return " .. code))() == value, "hex mutation changed " .. tostring(value))
end
assert(type(hex:CreateNumberExpression(255, 1).value) == "string", "ordinary hex mutation was disabled")

-- Decimals come back exactly. The old check compared 14-digit tostring() text,
-- so 1234567.891 could drift in its last digits (seen on a Lua 5.4 host), and
-- % on decimals rounds differently on Lua 5.1, 5.4 and Luau, so it is not used.
local exactStep = NumbersToExpressions:new({})
assert(exactStep.ExpressionGenerators[3](1234567.891, 1) == false, "modulo must not be used for decimals")
assert(exactStep.ExpressionGenerators[3](1234567, 1), "modulo still works for whole numbers")
-- A random offset can make the divisor 0 (x % 0 is an error on Lua 5.3+).
local realRandom = math.random
math.random = function(low, high) if low == 1 and high == 2 ^ 24 then return 5 end return realRandom(low, high) end
local ok, result = pcall(exactStep.ExpressionGenerators[3], -5, 1)
math.random = realRandom
assert(ok and result == false, "modulo must refuse a zero divisor: " .. tostring(result))
math.randomseed(7)
for _ = 1, 40 do
    local values, codes = {}, {}
    for i = 1, 500 do
        local value = i % 2 == 0 and 1234567.891 or math.random(100000000, 99999999999) / 1000
        if i % 5 == 0 then value = -value end
        values[i] = value
        codes[i] = unparser:unparseExpression(exactStep:CreateNumberExpression(value, 0), 0)
    end
    local got = assert(loadstring("return {" .. table.concat(codes, ",") .. "}"))()
    for i = 1, #values do
        assert(got[i] == values[i], string.format("%.17g came back as %.17g from %s", values[i], got[i], codes[i]))
    end
end

local config = {LuaVersion = "Lua51", Seed = 1, Steps = {{Name = "NumbersToExpressions", Settings = {
    NumberRepresentationMutation = true,
    AllowedNumberRepresentations = {"hex"},
}}}}
local generated = Prometheus.Pipeline:fromConfig(config):apply('local n = 1.23e30; assert(n == tonumber("1.23e30"))')
assert(loadstring(generated))()
print("Number mutation regression checks passed")
