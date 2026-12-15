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
    local _ANTI_DEOB_CRASH = function() ]] .. crashCode .. [[ end
    
    -- Wrap in pcall to prevent errors from stopping checks
    pcall(function()
]];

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
    if _ANTI_DEOB_DETECTED then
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
