local loadstring = loadstring or load -- Lua 5.2+ only has load
-- ZenX: the VM's strings are locked with their chunk's key (vm/data.lua), so
-- they never sit in the output as plain text or as a stand-alone decrypt call,
-- with or without EncryptStrings, and two builds store them differently.
local Prometheus = require('src.prometheus')
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error

local secrets = {'ZenxSecretAlpha', 'zenx_secret_beta', 'Hello, zenx world', 'zenxSharedName'}
-- (a 9000-byte literal checks the long-string path of the decoder)
local program = 'local long = "' .. ('zenx|'):rep(1800) .. [["
    local t = {zenxSharedName = 1}
    local function f(x) return x.zenxSharedName, "zenx_secret_beta" end
    local function g(x) return x.zenxSharedName, ("ZenxSecretAlpha"):rep(2) end
    local a, b = f(t)
    local c, d = g(t)
    return a .. b .. c .. d .. #long .. "Hello, zenx world"
]]
local expected = assert(loadstring(program))()

local function build(steps, seed)
    return Prometheus.Pipeline:fromConfig({LuaVersion = 'Lua51', Seed = seed, Steps = steps}):apply(program)
end

local outputs = {}
for _, steps in ipairs({
    {{Name = 'Vmify', Settings = {}}},
    {{Name = 'Vmify', Settings = {Mutate = false, ShuffleBlocks = false, Aliases = 1, Decoys = 0}}},
    {{Name = 'Vmify', Settings = {}}, {Name = 'EncryptStrings', Settings = {}}},
    {{Name = 'Vmify', Settings = {}}, {Name = 'SplitStrings', Settings = {}}, {Name = 'ConstantArray', Settings = {StringsOnly = true}}},
}) do
    for _, seed in ipairs({2, 9, 31}) do
        local out = build(steps, seed)
        for _, secret in ipairs(secrets) do
            assert(not out:find(secret, 1, true), 'VM string in plain text: ' .. secret)
        end
        assert(assert(loadstring(out))() == expected, 'locked VM strings must decrypt to the same values')
        if #steps == 1 then outputs[#outputs + 1] = out end
    end
end
assert(outputs[1] ~= outputs[2], 'builds must differ')

-- Host side: conceal/reveal round-trip, and a different key gives other bytes.
local Data = require('prometheus.vm.data')
for seed = 1, 4 do
    math.randomseed(seed)
    local format = Data.newFormat()
    for _, text in ipairs({'', 'a', 'Hello, %*!', ('\0\255xyz'):rep(50)}) do
        local stored = Data.conceal(text, 12345 + seed, 3, format.cipher)
        assert(#stored == #text and Data.reveal(stored, 12345 + seed, 3, format.cipher) == text, 'string lock round-trip')
        if #text > 3 then
            assert(stored ~= text and Data.reveal(stored, 12346 + seed, 3, format.cipher) ~= text, 'the key must matter')
        end
    end
end

print('VM string lock checks passed')
