-- This Script is Part of the Prometheus Obfuscator by levno-710
-- AntiDeobfuscator step added in this fork (not part of the original Prometheus)
--
-- AntiDeobfuscator.lua
--
-- This Script provides an Obfuscation Step that detects and crashes deobfuscators
-- Specifically targets WeAreDevs-Deobfuscator mock environment

local Step = require("prometheus.step");
local Ast = require("prometheus.ast");
local RandomStrings = require("prometheus.randomStrings")
local Parser = require("prometheus.parser");
local Enums = require("prometheus.enums");
local logger = require("logger");
local Source = require("prometheus.source");
local util = require("prometheus.util");

local AntiDeobfuscator = Step:extend();
AntiDeobfuscator.Description = "This Step detects and crashes deobfuscators like WeAreDevs-Deobfuscator by checking for mock environment signatures.";
AntiDeobfuscator.Name = "Anti Deobfuscator";

AntiDeobfuscator.SettingsDescriptor = {
    CrashMode = {
        type = "enum",
        values = {"loop", "memory", "error"},
        default = "loop",
        description = "How to crash when deobfuscator is detected: loop (infinite), memory (allocation), error (throw)"
    },
    Message = {
        type = "string",
        default = "Access Denied",
        description = "The error text for CrashMode \"error\""
    },
    CheckPlaceId = {
        type = "boolean",
        default = true,
        description = "Check for fake PlaceId (123456)"
    },
    CheckJobId = {
        type = "boolean",
        default = true,
        description = "Check for fake JobId containing 'deadbeef'"
    },
    CheckExecutor = {
        type = "boolean",
        default = true,
        description = "Check identifyexecutor for exact 'Synapse X', '2.0.0' combo"
    },
    CheckEnvProxy = {
        type = "boolean",
        default = true,
        description = "Check if getgenv() returns 'EnvProxy' when stringified"
    },
    CheckHttpPayload = {
        type = "boolean",
        default = false,
        description = "Check for fake HTTP payload 'KEY_1234_ABC_FAKE_PAYLOAD' (off by default: it makes the protected script send a web request to httpbin.org every time it runs)"
    },
    CheckUserId = {
        type = "boolean",
        default = true,
        description = "Check for fake UserId (1)"
    },
    CheckDebugMock = {
        type = "boolean",
        default = true,
        description = "Check debug.getinfo for 'mock' source"
    },
    CheckSandbox = {
        type = "boolean",
        default = false,
        description = "Behaviour checks against mock environments and env loggers: core builtins are real C functions, pcall/xpcall/error/select/getfenv/setfenv do exactly what they should, and game (when there is one) is a real Roblox Instance. Never flags a function just for being hooked. Off by default until tested on more executors"
    },
    Obfuscate = {
        type = "boolean",
        default = true,
        description = "Obfuscate the detection strings to make bypass harder"
    }
}

function AntiDeobfuscator:init(settings)
    
end

function AntiDeobfuscator:apply(ast, pipeline)
    local crashCode = "";
    
    if self.CrashMode == "loop" then
        crashCode = [[while true do local _ = _ end]];
    elseif self.CrashMode == "memory" then
        crashCode = [[while true do local x = {} for i = 1, 999999 do x[i] = "XXXXXXXXXX" end end]];
    else
        crashCode = 'error("' .. util.escape(self.Message) .. '", 0)';
    end

    -- Use plain strings - the EncryptStrings step will obfuscate them
    local function makeStr(s)
        return '"' .. s .. '"'
    end
    
    local code = [[
do
    local _ANTI_DEOB_DETECTED = false
    local _ANTI_DEOB_RAN = ]] .. (self.CheckSandbox and "false" or "true") .. [[

    local _ANTI_DEOB_CRASH = function() ]] .. crashCode .. [[ end
    
    -- Wrap in pcall to prevent errors from stopping checks
    -- (with CheckSandbox, a stub pcall that never calls it counts as detected)
    pcall(function()
        _ANTI_DEOB_RAN = true
]];

    -- ZenX: sandbox checks. They test what core functions do, never whether a
    -- function is hooked (executors hook on purpose, and keep hooks native).
    -- A check that errors is skipped by the pcall, so it can only miss, never
    -- flag a real run.
    if self.CheckSandbox then
        code = code .. [[
        do
            local _debug = debug
            local _info = _debug and _debug.info
            local _getinfo = _debug and _debug.getinfo
            -- Real Lua, LuaJIT and Luau builtins are C functions; a mock
            -- environment or env logger writes its copies in plain Lua.
            local function _native(f)
                if type(f) ~= "function" then return false end
                if type(_info) == "function" then return _info(f, "s") == "[C]" end
                if type(_getinfo) == "function" then
                    local _i = _getinfo(f, "S")
                    return type(_i) ~= "table" or _i.what == "C"
                end
                return true
            end
            local _s, _t, _m = string, table, math
            local _core = {pcall, xpcall, error, select, type, rawget, setmetatable,
                _s.byte, _s.char, _s.sub, _t.concat, _m.floor}
            for _i = 1, 12 do
                if not _native(_core[_i]) then _ANTI_DEOB_DETECTED = true end
            end
            -- pcall, xpcall and error hand back the exact error object.
            local _e = {}
            local _ok, _got = pcall(error, _e)
            if _ok ~= false or _got ~= _e then _ANTI_DEOB_DETECTED = true end
            local _calls, _seen = 0, nil
            _ok, _got = xpcall(function() error(_e) end, function(m)
                _calls = _calls + 1
                _seen = m
                return m
            end)
            if _ok ~= false or _got ~= _e or _seen ~= _e or _calls ~= 1 then _ANTI_DEOB_DETECTED = true end
            -- select counts nils, pcall returns every value.
            if select("#", nil, nil, nil) ~= 3 or select("#", pcall(type, nil)) ~= 2 then
                _ANTI_DEOB_DETECTED = true
            end
            -- getfenv and setfenv round-trip on a fresh function (Lua 5.1, Luau).
            -- Only a new table is used, so the script's own environment stays
            -- as it was (Luau keeps its fast paths).
            if getfenv and setfenv then
                local _f, _env = function() end, {}
                if setfenv(_f, _env) ~= _f or getfenv(_f) ~= _env then _ANTI_DEOB_DETECTED = true end
            end
            -- Roblox: game is a real Instance, and a made-up member errors.
            if game ~= nil then
                if type(game) ~= "userdata" or type(typeof) ~= "function" or typeof(game) ~= ]] .. makeStr("Instance") .. [[ then
                    _ANTI_DEOB_DETECTED = true
                end
                local _found = pcall(function() return game[]] .. makeStr(RandomStrings.randomString(16)) .. [[] end)
                if _found then _ANTI_DEOB_DETECTED = true end
            end
        end
]];
    end

    -- Check 1: Fake PlaceId
    if self.CheckPlaceId then
        code = code .. [[
        -- Check fake PlaceId (deobfuscator uses 123456)
        if game and game.PlaceId == 123456 then
            _ANTI_DEOB_DETECTED = true
        end
]];
    end

    -- Check 2: Fake JobId
    if self.CheckJobId then
        code = code .. [[
        -- Check fake JobId (deobfuscator uses "deadbeef-...")
        -- Only the exact prefix: real JobIds are random hex, so a plain "dead" match would hit real servers
        if game and game.JobId then
            local _jid = tostring(game.JobId)
            if _jid:sub(1, 8) == ]] .. makeStr("deadbeef") .. [[ then
                _ANTI_DEOB_DETECTED = true
            end
        end
]];
    end

    -- Check 3: Executor identity
    if self.CheckExecutor then
        code = code .. [[
        -- Check identifyexecutor (deobfuscator returns exactly "Synapse X", "2.0.0")
        if identifyexecutor then
            local _n, _v = identifyexecutor()
            if _n == ]] .. makeStr("Synapse X") .. [[ and _v == ]] .. makeStr("2.0.0") .. [[ then
                -- Double check with PlaceId
                if game and game.PlaceId == 123456 then
                    _ANTI_DEOB_DETECTED = true
                end
            end
        end
]];
    end

    -- Check 4: EnvProxy detection
    if self.CheckEnvProxy then
        code = code .. [[
        -- Check getgenv proxy (deobfuscator returns "EnvProxy" on tostring)
        if getgenv then
            local _env = getgenv()
            if tostring(_env) == ]] .. makeStr("EnvProxy") .. [[ then
                _ANTI_DEOB_DETECTED = true
            end
        end
]];
    end

    -- Check 5: HTTP fake payload
    if self.CheckHttpPayload then
        code = code .. [[
        -- Check HTTP response (deobfuscator returns "KEY_1234_ABC_FAKE_PAYLOAD")
        if game and game.HttpGet then
            local _ok, _res = pcall(function()
                return game:HttpGet(]] .. makeStr("https://httpbin.org/get") .. [[)
            end)
            if _ok and _res == ]] .. makeStr("KEY_1234_ABC_FAKE_PAYLOAD") .. [[ then
                _ANTI_DEOB_DETECTED = true
            end
        end
]];
    end

    -- Check 6: UserId
    if self.CheckUserId then
        code = code .. [[
        -- Check fake UserId (deobfuscator uses 1)
        if game then
            local _ok, _uid = pcall(function()
                return game:GetService(]] .. makeStr("Players") .. [[).LocalPlayer.UserId
            end)
            if _ok and _uid == 1 then
                _ANTI_DEOB_DETECTED = true
            end
        end
]];
    end

    -- Check 7: Debug mock
    if self.CheckDebugMock then
        code = code .. [[
        -- Check debug.getinfo (deobfuscator returns source="mock")
        if debug and debug.getinfo then
            local _info = debug.getinfo(1)
            if _info and (_info.source == ]] .. makeStr("mock") .. [[ or _info.short_src == ]] .. makeStr("mock") .. [[) then
                _ANTI_DEOB_DETECTED = true
            end
        end
]];
    end

    -- Close pcall and add crash trigger
    code = code .. [[
    end)
    
    -- Crash if detected
    if _ANTI_DEOB_DETECTED or not _ANTI_DEOB_RAN then
        _ANTI_DEOB_CRASH()
    end
    
    -- Also schedule delayed check (in case deobfuscator delays execution)
    pcall(function()
        if task and task.spawn then
            task.spawn(function()
                task.wait(0.05)
                if _ANTI_DEOB_DETECTED then
                    _ANTI_DEOB_CRASH()
                end
            end)
        elseif spawn then
            spawn(function()
                wait(0.05)
                if _ANTI_DEOB_DETECTED then
                    _ANTI_DEOB_CRASH()
                end
            end)
        end
    end)
end
]];

    local parsed = Parser:new({LuaVersion = Enums.LuaVersion.Lua51}):parse(code, Source.internal("AntiDeobfuscator", code));
    local doStat = parsed.body.statements[1];
    table.insert(ast.body.statements, 1, doStat);

    return ast;
end

return AntiDeobfuscator;
