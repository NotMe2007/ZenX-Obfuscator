local loadstring = loadstring or load -- Lua 5.2+ only has load
-- 0x / 0b literals are read like Luau reads them: rounded once to a double,
-- 2^64 when they don't fit in 64 bits, with "_" allowed (also before x / b).
-- tonumber(s, 16) wrapped to negative numbers past 2^63 on Lua 5.3+ hosts,
-- like the web page.
local Prometheus = require('src.prometheus')
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error

local source = [[return 0b1010, 0B11, 0b__1__0_, 0_b_1_0_, 0xFF, 0_x_F_F_, 0xFFFFFFFF,
    0x1FFFFFFFFFFFFF, 0x20000000000001, 0x20000000000003, 0x8000000000000000,
    0xFFFFFFFFFFFFF800, 0xFFFFFFFFFFFFFFFF, 0x10000000000000000, 1_000, 1_.2_5]]
local expected = {10, 3, 2, 2, 255, 255, 4294967295,
    9007199254740991, 9007199254740992, 9007199254740996, 2 ^ 63,
    18446744073709549568, 2 ^ 64, 2 ^ 64, 1000, 1.25}

local generated = Prometheus.Pipeline:fromConfig({LuaVersion = 'LuaU', Seed = 1, Steps = {}}):apply(source)
local got = {assert(loadstring(generated))()}
for i, want in ipairs(expected) do
    assert(got[i] == want, string.format('literal %d: got %.17g, want %.17g', i, got[i] or 0 / 0, want))
end
assert(not pcall(function()
    Prometheus.Pipeline:fromConfig({LuaVersion = 'LuaU', Seed = 1, Steps = {}}):apply('return 0x')
end), '0x with no digits is an error')
print('radix number checks passed')
