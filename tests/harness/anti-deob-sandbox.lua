-- ZenX: AntiDeobfuscator CheckSandbox. A normal run never trips it, and mock
-- environments / env loggers that rewrite core functions in plain Lua do.
local Prometheus = require('src.prometheus')
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error

local MESSAGE = 'SANDBOX'
local program = [[
    local parts = {}
    for i = 1, 5 do parts[#parts + 1] = tostring(i) end
    local ok, err = pcall(error, "inner", 0)
    return table.concat(parts) .. tostring(ok) .. err
]]
local EXPECTED = '12345falseinner'

local function build(steps, seed)
    return Prometheus.Pipeline:fromConfig({LuaVersion = 'Lua51', Seed = seed, Steps = steps})
        :apply(program)
end

local function antiDeob(extra)
    local settings = {
        CrashMode = 'error', Message = MESSAGE, CheckSandbox = true,
        CheckPlaceId = false, CheckJobId = false, CheckExecutor = false,
        CheckEnvProxy = false, CheckUserId = false, CheckDebugMock = false,
    }
    for k, v in pairs(extra or {}) do settings[k] = v end
    return {Name = 'AntiDeobfuscator', Settings = settings}
end

-- Run source with the globals of env (a copy of _G with some changes).
local function run(source, changes)
    local env = {}
    for k, v in pairs(_G) do env[k] = v end
    for k, v in pairs(changes or {}) do
        if v == 'nil' then env[k] = nil else env[k] = v end
    end
    env._G = env
    local chunk
    if setfenv then
        chunk = assert(loadstring(source))
        setfenv(chunk, env)
    else
        chunk = assert(load(source, 'protected', 't', env))
    end
    return pcall(chunk)
end

local realPcall, realError, realSelect, realType = pcall, error, select, type
local mockGame = setmetatable({}, {__index = function() return function() end end})
local proxyGame = newproxy and newproxy(true)
if proxyGame then getmetatable(proxyGame).__index = function() return 0 end end

local trips = {
    -- An env logger that wraps pcall to log calls.
    ['pcall in plain Lua'] = {pcall = function(f, ...) return realPcall(f, ...) end},
    -- A stub that never calls the function.
    ['stub pcall'] = {pcall = function() return true end},
    -- An error hook that turns objects into strings.
    ['error hook'] = {error = function(m, level) realError(tostring(m), level) end},
    ['select in plain Lua'] = {select = function(...) return realSelect(...) end},
    ['type in plain Lua'] = {type = function(v) return realType(v) end},
    -- Mock Roblox: a table game, no typeof.
    ['table game'] = {game = mockGame},
    -- A userdata game with a fake typeof that answers every member.
    ['userdata game'] = proxyGame and {game = proxyGame, typeof = function() return 'Instance' end} or nil,
}
if setfenv then
    -- Lua 5.1: a fake setfenv that does nothing.
    trips['fake setfenv'] = {setfenv = function(f) return f end}
end

-- Things a real run may look like: no debug library, no getfenv/setfenv.
local fine = {
    ['plain'] = {},
    ['no debug'] = {debug = 'nil'},
    ['no getfenv/setfenv'] = {getfenv = 'nil', setfenv = 'nil'},
}

for _, steps in ipairs({
    {antiDeob()},
    {antiDeob(), {Name = 'Vmify', Settings = {}}},
    {antiDeob({CrashMode = 'error'}), {Name = 'Vmify', Settings = {}},
        {Name = 'EncryptStrings', Settings = {}}, {Name = 'WrapInFunction', Settings = {}}},
}) do
    for _, seed in ipairs({3, 11}) do
        local source = build(steps, seed)
        for name, changes in pairs(fine) do
            local ok, result = run(source, changes)
            assert(ok and result == EXPECTED, ('%s run tripped the check: %s'):format(name, tostring(result)))
        end
        for name, changes in pairs(trips) do
            local ok, err = run(source, changes)
            -- With Vmify, a stub pcall already stops the VM's own unpacking.
            local stopped = err == MESSAGE or (name == 'stub pcall' and err == 'VM data damaged')
            assert(not ok and stopped, ('%s was not caught: %s %s'):format(name, tostring(ok), tostring(err)))
        end
    end
end

-- Off by default: the same mock environments are not checked.
local source = build({{Name = 'AntiDeobfuscator', Settings = {CrashMode = 'error', Message = MESSAGE,
    CheckPlaceId = false, CheckUserId = false}}}, 5)
for name, changes in pairs(trips) do
    if name ~= 'stub pcall' then
        local ok, result = run(source, changes)
        assert(ok and result == EXPECTED, ('CheckSandbox off still tripped on %s: %s'):format(name, tostring(result)))
    end
end

print('AntiDeobfuscator sandbox checks passed')
