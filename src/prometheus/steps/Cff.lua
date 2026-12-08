-- This Script is Part of the Prometheus Obfuscator by levno-710
--
-- Cff.lua
--
-- Compile the script into Lua statements executed by a randomized block dispatcher.

local Step = require("prometheus.step");
local Compiler = require("prometheus.cff.compiler");
local flattenVm = require("prometheus.vm.flatten");
local shareStrings = require("prometheus.cff.strings");
local generalIteration = require("prometheus.generaliter");

local Cff = Step:extend();
Cff.Description = "Flattens control flow into Lua statements executed by a randomized block dispatcher.";
Cff.Name = "Cff";

Cff.SettingsDescriptor = {
    ExcludeVm = {type = "boolean", default = false},
}

function Cff:init(_) end

function Cff:apply(ast, pipeline)
    generalIteration(ast, pipeline);
    if self.ExcludeVm and ast.vmRuntime then
        local compiler = Compiler:new();
        compiler.sourceMap = pipeline and pipeline.SourceMap;
        compiler.nativeExpressions = {[ast.vmRuntime] = true};
        if ast.vmData then compiler.nativeExpressions[ast.vmData] = true; end
        -- The startup data decoder runs once per digit of VM data; flattened it
        -- made big scripts take seconds to start. Its output is what matters,
        -- and the tamper lock protects the data either way.
        if ast.vmRebuild then compiler.nativeExpressions[ast.vmRebuild] = true; end
        local flattened = compiler:compile(ast);
        flattened.vmRuntime = compiler.nativeResults[ast.vmRuntime];
        flattened.vmData = compiler.nativeResults[ast.vmData];
        flattened.vmRebuild = ast.vmRebuild and compiler.nativeResults[ast.vmRebuild];
        return shareStrings(flattened);
    end
    if ast.vmRuntime then
        local flattened = flattenVm(ast);
        if flattened then return shareStrings(flattened); end
    end
	local compiler = Compiler:new();
    compiler.sourceMap = pipeline and pipeline.SourceMap;

    return shareStrings(compiler:compile(ast));
end

return Cff;
