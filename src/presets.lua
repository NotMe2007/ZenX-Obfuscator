-- This Script is Part of the Prometheus Obfuscator by levno-710
--
-- presets.lua
--
-- This Script provides the predefined obfuscation presets for Prometheus

return {
	-- Roblox: light, fast protection for Roblox (Luau) scripts.
	-- Junk code paths, encrypted strings in a shuffled array, numbers written
	-- as math, all wrapped in a function. No VM, so big scripts stay fast.
	-- Use Medium or Strong for heavier protection.
	["Roblox"] = {
		LuaVersion = "LuaU",
		VarNamePrefix = "",
		NameGenerator = "MangledShuffled",
		PrettyPrint = false,
		Seed = 0,
		Steps = {
			{ Name = "JunkCode", Settings = { Density = 0.25, MaxPerBlock = 2 } },
			{ Name = "EncryptStrings", Settings = {} },
			{
				Name = "ConstantArray",
				Settings = {
					Threshold = 1,
					StringsOnly = true,
					Shuffle = true,
					Rotate = true,
					LocalWrapperThreshold = 0,
				},
			},
			{ Name = "NumbersToExpressions", Settings = {} },
			{ Name = "WrapInFunction", Settings = {} },
		},
	},

	-- RobloxVM: our VM for Roblox (Luau) scripts. The code runs inside a
	-- custom VM that is different every build, with the tamper lock and
	-- encrypted strings. Lighter than Medium (no flattened code around the
	-- VM, less junk code), so hubs start faster and the file is smaller.
	-- Roblox can't load real bytecode, so this is the "bytecode" option.
	["RobloxVM"] = {
		LuaVersion = "LuaU",
		VarNamePrefix = "",
		NameGenerator = "MangledShuffled",
		PrettyPrint = false,
		Seed = 0,
		Steps = {
			{ Name = "AntiDeobfuscator", Settings = { CrashMode = "loop" } },
			{ Name = "JunkCode", Settings = { Density = 0.1, MaxPerBlock = 1 } },
			{ Name = "Vmify", Settings = { Aliases = 2, Decoys = 8, MaskOpcodes = true } },
			{ Name = "EncryptStrings", Settings = { HoistVmStrings = true } },
			{ Name = "AntiTamper", Settings = { UseDebug = false } },
			{
				Name = "ConstantArray",
				Settings = {
					Threshold = 1,
					StringsOnly = true,
					Shuffle = true,
					Rotate = true,
					LocalWrapperThreshold = 0,
				},
			},
			{ Name = "WrapInFunction", Settings = {} },
		},
	},

	-- Minifies your code. Does not obfuscate it. No performance loss.
	["Minify"] = {
		LuaVersion = "Lua51",
		VarNamePrefix = "",
		NameGenerator = "MangledShuffled",
		PrettyPrint = false,
		Seed = 0,
		Steps = {},
	},

	-- Weak obfuscation. Very readable, low performance loss.
	["Weak"] = {
		LuaVersion = "Lua51",
		VarNamePrefix = "",
		NameGenerator = "MangledShuffled",
		PrettyPrint = false,
		Seed = 0,
		Steps = {
			{ Name = "JunkCode", Settings = { Density = 0.2, MaxPerBlock = 2 } },
			{ Name = "Cff", Settings = {} },
			{
				Name = "ConstantArray",
				Settings = {
					Threshold = 1,
					StringsOnly = true
				},
			},
			{ Name = "NumbersToExpressions", Settings = {} },
			{ Name = "WrapInFunction", Settings = {} },
		},
	},

	-- Standalone control-flow flattening for tests and custom pipelines.
	-- It is not recommended to use this preset for obfuscation.
	-- Use the Weak, Medium, or Strong for obfuscation instead.
	["Cff"] = {
		LuaVersion = "Lua51",
		VarNamePrefix = "",
		NameGenerator = "MangledShuffled",
		PrettyPrint = false,
		Seed = 0,
		Steps = {
			{ Name = "Cff", Settings = {} },
		},
	},

	-- Standalone register VM for tests and custom pipelines.
	["Vmify"] = {
		LuaVersion = "Lua51",
		VarNamePrefix = "",
		NameGenerator = "MangledShuffled",
		PrettyPrint = false,
		Seed = 0,
		Steps = {
			{ Name = "Vmify", Settings = {} },
		},
	},

	-- Medium obfuscation. Moderate obfuscation, moderate performance loss.
	["Medium"] = {
		LuaVersion = "Lua51",
		VarNamePrefix = "",
		NameGenerator = "MangledShuffled",
		PrettyPrint = false,
		Seed = 0,
		Steps = {
			{ Name = "AntiDeobfuscator", Settings = { CrashMode = "loop" } },
			{ Name = "JunkCode", Settings = { Density = 0.15, MaxPerBlock = 2 } },
			{ Name = "Vmify", Settings = { Aliases = 2, Decoys = 8, MaskOpcodes = true } },
			{ Name = "EncryptStrings", Settings = { HoistVmStrings = true } },
			{
				Name = "AntiTamper",
				Settings = {
					UseDebug = false,
				},
			},
			{
				Name = "ConstantArray",
				Settings = {
					Threshold = 1,
					StringsOnly = true,
					Shuffle = true,
					Rotate = true,
					LocalWrapperThreshold = 0,
				},
			},
			{ Name = "WrapInFunction", Settings = {} },
			{ Name = "Cff", Settings = { ExcludeVm = true } },
			{ Name = "NumbersToExpressions", Settings = { SkipVmData = true } },
		},
	},

	-- Strong obfuscation, high performance loss.
	["Strong"] = {
		LuaVersion = "Lua51",
		VarNamePrefix = "",
		NameGenerator = "MangledShuffled",
		PrettyPrint = false,
		Seed = 0,
		Steps = {
			{ Name = "AntiDeobfuscator", Settings = { CrashMode = "memory" } },
			{ Name = "JunkCode", Settings = { Density = 0.25, MaxPerBlock = 3 } },
			{ Name = "Vmify", Settings = { Aliases = 3, Decoys = 12, MaskOpcodes = true } },
			{ Name = "EncryptStrings", Settings = {} },
			{
				Name = "AntiTamper",
				Settings = {
					UseDebug = false,
				},
			},
			{ Name = "Cff", Settings = {} },
			{
				Name = "ConstantArray",
				Settings = {
					Threshold = 1,
					StringsOnly = true,
					Shuffle = true,
					Rotate = true,
					LocalWrapperThreshold = 0
				},
			},
			{
				Name = "NumbersToExpressions",
				Settings = {
					NumberRepresentationMutation = true,
					SkipVmData = true,
				},
			},
			{ Name = "WrapInFunction", Settings = {} },
		},
	},
}
