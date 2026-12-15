-- This Script is Part of the Prometheus Obfuscator by levno-710
--
-- pipeline.lua
--
-- This Script provides a configurable obfuscation pipeline that can obfuscate code using different modules
-- These modules can simply be added to the pipeline.

local Enums = require("prometheus.enums");
local util = require("prometheus.util");
local Parser = require("prometheus.parser");
local analyzeBindings = require("prometheus.bindinganalysis");
local renameVariables = require("prometheus.names");
local Unparser = require("prometheus.unparser");
local logger = require("logger");
local Source = require("prometheus.source");
local Progress = require("prometheus.progress");

local NameGenerators = require("prometheus.namegenerators");

local Steps = require("prometheus.steps");
local LuaVersion = Enums.LuaVersion;

-- On Windows, os.clock can be used. On other systems, os.time must be used for benchmarking.
local isWindows = package and package.config and type(package.config) == "string" and package.config:sub(1,1) == "\\";
local function gettime()
	if isWindows then
		return os.clock();
	else
		return os.time();
	end
end

local Pipeline = {
	NameGenerators = NameGenerators;
	Steps = Steps;
	DefaultSettings = {
		LuaVersion = LuaVersion.LuaU; -- The Lua Version to use for the Tokenizer, Parser and Unparser
		PrettyPrint = false; -- Note that Pretty Print is currently not producing Pretty results
		SourceMap = false;
		SourceMapIncludeSources = true;
		Seed = 0; -- The Seed. 0 or below uses the current time as a seed
		VarNamePrefix = ""; -- The Prefix that every variable will start with
	}
}


-- ZenX: the seed for a build with Seed = 0. Every per-build choice (opcode
-- numbers, keys, data format) comes from it, so it must differ between runs.
-- Order: /dev/urandom, then openssl (not on Windows, which usually has none
-- and would print an error), then the clock mixed with a fresh table's
-- address (address space layout randomization) and the memory in use.
local SEED_MOD = 2147483647

local function hexToSeed(text)
	local seed = 0
	for i = 1, #text do
		seed = (seed * 16 + tonumber(text:sub(i, i), 16)) % SEED_MOD
	end
	return seed
end

local function urandomSeed()
	if not io or not io.open then return nil end
	local file = io.open("/dev/urandom", "rb")
	if not file then return nil end
	local bytes = file:read(12)
	file:close()
	if type(bytes) ~= "string" or #bytes < 12 then return nil end
	return hexToSeed((bytes:gsub(".", function(char) return string.format("%02x", char:byte()) end)))
end

local function opensslSeed()
	local windows = package and package.config and package.config:sub(1, 1) == "\\"
	if windows or not io or not io.popen then return nil end
	local handle = io.popen("openssl rand -hex 12 2>/dev/null")
	if not handle then return nil end
	local text = handle:read("*a")
	handle:close()
	text = type(text) == "string" and text:gsub("%s+", "") or ""
	if #text ~= 24 or not text:match("^%x+$") then return nil end
	return hexToSeed(text)
end

local function mixedSeed()
	local seed = 0
	local function mix(value)
		seed = (seed * 31 + math.floor(value) % SEED_MOD) % SEED_MOD
	end
	mix((os and os.time) and os.time() or 1)
	mix((os and os.clock) and os.clock() * 1000000 or 0)
	local address = tostring({}):match("(%x+)$")
	if address then mix(hexToSeed(address)) end
	mix(collectgarbage("count") * 1024)
	return seed
end

function Pipeline.systemSeed()
	local ok, seed = pcall(urandomSeed)
	if not (ok and seed) then ok, seed = pcall(opensslSeed) end
	if not (ok and seed) then
		local windows = package and package.config and package.config:sub(1, 1) == "\\"
		if not windows then
			logger:warn("No system random source found. Seeding from the clock and memory addresses.")
		end
		seed = mixedSeed()
	end
	if seed == 0 then seed = 1 end
	return seed
end

function Pipeline:new(settings)
	local luaVersion = settings.luaVersion or settings.LuaVersion or Pipeline.DefaultSettings.LuaVersion;
	local conventions = Enums.Conventions[luaVersion];
	if(not conventions) then
		logger:error("The Lua Version \"" .. luaVersion
			.. "\" is not recognized by the Tokenizer! Please use one of the following: \"" .. table.concat(util.keys(Enums.Conventions), "\",\"") .. "\"");
	end

	local prettyPrint = settings.PrettyPrint or Pipeline.DefaultSettings.PrettyPrint;
	local prefix = settings.VarNamePrefix or Pipeline.DefaultSettings.VarNamePrefix;
	local seed = settings.Seed or 0;

	local pipeline = {
		LuaVersion = luaVersion;
		PrettyPrint = prettyPrint;
		SourceMap = settings.SourceMap == true;
		SourceMapIncludeSources = settings.SourceMapIncludeSources ~= false;
		VarNamePrefix = prefix;
		Seed = seed;
		parser = Parser:new({
			LuaVersion = luaVersion;
		});
		unparser = Unparser:new({
			LuaVersion = luaVersion;
			PrettyPrint = prettyPrint;
			SourceMap = settings.SourceMap == true;
			SourceMapIncludeSources = settings.SourceMapIncludeSources ~= false;
			Highlight = settings.Highlight;
		});
		namegenerator = Pipeline.NameGenerators.MangledShuffled;
		conventions = conventions;
		steps = {};
	}

	setmetatable(pipeline, self);
	self.__index = self;

	return pipeline;
end

function Pipeline:fromConfig(config)
	config = config or {};
	local pipeline = Pipeline:new({
		LuaVersion = config.LuaVersion or LuaVersion.Lua51;
		PrettyPrint = config.PrettyPrint or false;
		SourceMap = config.SourceMap == true;
		SourceMapIncludeSources = config.SourceMapIncludeSources ~= false;
		VarNamePrefix = config.VarNamePrefix or "";
		Seed = config.Seed or 0;
	});

	pipeline:setNameGenerator(config.NameGenerator or "MangledShuffled")

	-- Add all Steps defined in Config
	local steps = config.Steps or {};
	for i, step in ipairs(steps) do
		if type(step.Name) ~= "string" then
			logger:error("Step.Name must be a String");
		end
		local constructor = pipeline.Steps[step.Name];
		if not constructor then
			logger:error(string.format("The Step \"%s\" was not found!", step.Name));
		end
		pipeline:addStep(constructor:new(step.Settings or {}));
	end

	return pipeline;
end

function Pipeline:addStep(step)
	table.insert(self.steps, step);
end

function Pipeline:resetSteps(_)
	self.steps = {};
end

function Pipeline:getSteps()
	return self.steps;
end

function Pipeline:setOption(name, _)
	assert(false, "TODO");
	if(Pipeline.DefaultSettings[name] ~= nil) then

	else
		logger:error(string.format("\"%s\" is not a valid setting"));
	end
end

function Pipeline:setLuaVersion(luaVersion)
	local conventions = Enums.Conventions[luaVersion];
	if(not conventions) then
		logger:error("The Lua Version \"" .. luaVersion
			.. "\" is not recognized by the Tokenizer! Please use one of the following: \"" .. table.concat(util.keys(Enums.Conventions), "\",\"") .. "\"");
	end

	self.parser = Parser:new({
		luaVersion = luaVersion;
	});
	self.unparser = Unparser:new({
		LuaVersion = luaVersion;
		PrettyPrint = self.PrettyPrint;
		SourceMap = self.SourceMap;
		SourceMapIncludeSources = self.SourceMapIncludeSources;
	});
	self.conventions = conventions;
end

function Pipeline:getLuaVersion()
	return self.luaVersion;
end

function Pipeline:setNameGenerator(nameGenerator)
	if(type(nameGenerator) == "string") then
		nameGenerator = Pipeline.NameGenerators[nameGenerator];
	end

	if(type(nameGenerator) == "function" or type(nameGenerator) == "table") then
		self.namegenerator = nameGenerator;
		return;
	else
		logger:error("The Argument to Pipeline:setNameGenerator must be a valid NameGenerator function or function name e.g: \"mangled\"")
	end
end

function Pipeline:apply(code, filename)
	local startTime = gettime();
	filename = filename or "Anonymous Script";
	logger:info(string.format("Applying Obfuscation Pipeline to %s ...", filename));

	-- Files saved as "UTF-8 with BOM" (Notepad, some editors) start with 3
	-- invisible bytes that Lua and Luau skip. Swap them for spaces, so every
	-- position (errors, source maps) still matches the file.
	if type(code) == "string" and code:sub(1, 3) == "\239\187\191" then
		code = "   " .. code:sub(4);
	end

	-- Seed the Random Generator
	if(self.Seed > 0) then
		math.randomseed(self.Seed);
	else
		math.randomseed(Pipeline.systemSeed());
	end

	logger:info("Parsing ...");
	local parserStartTime = gettime();

	local sourceLen = string.len(code);
	Progress.stage("Parsing");
	local ast = self.parser:parse(code, filename);
	-- Empty, whitespace or comments only: there is nothing to protect
	local hasCode = #ast.body.statements > 0;
	if not hasCode then
		logger:warn("The source has no runnable code (it is empty, or only comments or types), so the output is only the obfuscator's own wrapper.");
	end

	local parserTimeDiff = gettime() - parserStartTime;
	logger:info(string.format("Parsing Done in %.2f seconds", parserTimeDiff));

	-- User Defined Steps
	for i, step in ipairs(self.steps) do
		local stepStartTime = gettime();
		logger:info(string.format("Applying Step \"%s\" ...", step.Name or "Unnamed"));
		Progress.stage(string.format("Step \"%s\"", step.Name or "Unnamed"));
		local newAst = step:apply(ast, self);
		if type(newAst) == "table" then
			ast = newAst;
		end
		Source.fill(ast, Source.generated(step.Name or 'step'));
		analyzeBindings(ast);
		logger:info(string.format("Step \"%s\" Done in %.2f seconds", step.Name or "Unnamed", gettime() - stepStartTime));
	end

	-- Rename Variables Step
	Progress.stage("Renaming Variables");
	self:renameVariables(ast);

	local map;
	Progress.stage("Code Generation");
	code, map = self:unparse(ast);
	Progress.finish();

	local timeDiff = gettime() - startTime;
	logger:info(string.format("Obfuscation Done in %.2f seconds", timeDiff));

	-- A ratio against an empty (inf%) or comment-only source means nothing
	if hasCode and sourceLen > 0 then
		logger:info(string.format("Generated Code size is %.2f%% of the Source Code size", (string.len(code) / sourceLen)*100))
	else
		logger:info(string.format("Generated Code size is %d bytes (the source has no code)", string.len(code)))
	end

	return code, map;
end

function Pipeline:unparse(ast)
	local startTime = gettime();
	logger:info("Generating Code ...");

	-- Options can be changed directly by existing programmatic consumers.
	self.unparser.sourceMap = self.SourceMap;
	self.unparser.includeSources = self.SourceMapIncludeSources;
	self.unparser.prettyPrint = self.PrettyPrint;
	local unparsed, map = self.unparser:unparse(ast);

	local timeDiff = gettime() - startTime;
	logger:info(string.format("Code Generation Done in %.2f seconds", timeDiff));

	return unparsed, map;
end

function Pipeline:renameVariables(ast)
	analyzeBindings(ast);
	local startTime = gettime();
	logger:info("Renaming Variables ...");


	local generatorFunction = self.namegenerator or Pipeline.NameGenerators.mangled;
	if(type(generatorFunction) == "table") then
		if (type(generatorFunction.prepare) == "function") then
			generatorFunction.prepare(ast);
		end
		generatorFunction = generatorFunction.generateName;
	end

	if not self.unparser:isValidIdentifier(self.VarNamePrefix) and #self.VarNamePrefix ~= 0 then
		logger:error(string.format("The Prefix \"%s\" is not a valid Identifier in %s", self.VarNamePrefix, self.LuaVersion));
	end

	renameVariables(ast, {
		Keywords = self.conventions.Keywords;
		generateName = generatorFunction;
		prefix = self.VarNamePrefix;
	});

	local timeDiff = gettime() - startTime;
	logger:info(string.format("Renaming Done in %.2f seconds", timeDiff));
end

return Pipeline;
