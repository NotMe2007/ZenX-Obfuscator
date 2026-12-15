-- This Script is Part of the Prometheus Obfuscator by levno-710
--
-- prometheus.lua
--
-- This file is the entrypoint for Prometheus

-- Configure package.path for require
local function script_path()
	local str = debug.getinfo(2, "S").source:sub(2)
	return str:match("(.*[/%\\])")
end

local oldPkgPath = package.path;
package.path = script_path() .. "?.lua;" .. package.path;

-- Math.random Fix for Lua5.1
-- Check if fix is needed
if not pcall(function()
    return math.random(1, 2^40);
end) then
    local oldMathRandom = math.random;
    -- ZenX: two draws per number. On Windows, Lua 5.1's math.random() has only
    -- 15 bits (MSVC rand), so a key like math.random(1, 2^24) could only be one
    -- of 32768 values. The second draw fills in between them.
    local function fraction()
        return (oldMathRandom() + oldMathRandom() / 32768) % 1;
    end
    math.random = function(a, b)
        if not a then
            return fraction();
        end
        if not b then
            return math.random(1, a);
        end
        -- Whole numbers, cut toward zero like Lua 5.1's own math.random.
        a = a < 0 and math.ceil(a) or math.floor(a);
        b = b < 0 and math.ceil(b) or math.floor(b);
        if a > b then
            a, b = b, a;
        end
        return math.floor(fraction() * (b - a + 1)) + a;
    end
end

-- newproxy polyfill
_G.newproxy = _G.newproxy or function(arg)
    if arg then
        return setmetatable({}, {});
    end
    return {};
end


-- Require Prometheus Submodules
local Pipeline = require("prometheus.pipeline");
local highlight = require("highlightlua");
local colors = require("colors");
local Logger = require("logger");
local Presets = require("presets");
local Config = require("config");
local util = require("prometheus.util");
local SourceMap = require("prometheus.sourcemap");
local Traceback = require("prometheus.traceback");

-- Restore package.path
package.path = oldPkgPath;

-- Export
return {
    Pipeline = Pipeline;
    SourceMap = SourceMap;
    Traceback = Traceback;
    colors = colors;
    Config = util.readonly(Config); -- Readonly
    Logger = Logger;
    highlight = highlight;
    Presets = Presets;
}

