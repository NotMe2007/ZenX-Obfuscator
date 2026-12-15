-- @runtime lua51 luajit
require("src.prometheus")
local Prometheus = require("src.prometheus")
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error

local loadstring = loadstring or load

-- 1. Verify math.random() polyfill behavior
for i = 1, 20 do
	local val = math.random()
	assert(type(val) == "number", "math.random() must return a number")
	assert(val >= 0 and val < 1, "math.random() must be in [0, 1), got " .. tostring(val))
end

local intVal = math.random(10)
assert(intVal >= 1 and intVal <= 10 and intVal == math.floor(intVal), "math.random(10) out of range")

local rangeVal = math.random(5, 15)
assert(rangeVal >= 5 and rangeVal <= 15 and rangeVal == math.floor(rangeVal), "math.random(5, 15) out of range")

local largeVal = math.random(1, 2^40)
assert(largeVal >= 1 and largeVal <= 2^40, "math.random(1, 2^40) out of range")

-- 2. Verify deterministic pipeline with explicit seed
local code = 'local a = 10; local b = 20; return a + b'
local configDeterministic = {
	LuaVersion = "Lua51",
	Seed = 12345,
	NameGenerator = "Mangled",
	Steps = {
		{ Name = "Vmify" },
		{ Name = "EncryptStrings" },
		{ Name = "ConstantArray" },
	}
}

local pipe1 = Prometheus.Pipeline:fromConfig(configDeterministic)
local out1 = pipe1:apply(code, "test.lua")
local pipe2 = Prometheus.Pipeline:fromConfig(configDeterministic)
local out2 = pipe2:apply(code, "test.lua")

assert(out1 == out2, "Configured seed must produce deterministic identical output")
local res1 = assert(loadstring(out1))()
assert(res1 == 30, "Obfuscated code with fixed seed must execute correctly, got " .. tostring(res1))

-- 3. Verify non-deterministic pipeline without configured seed (Seed = 0)
local configRandom = {
	LuaVersion = "Lua51",
	Seed = 0,
	Steps = {
		{ Name = "Vmify" },
		{ Name = "EncryptStrings" },
		{ Name = "ConstantArray" },
	}
}

local randomOutputs = {}
for i = 1, 5 do
	local p = Prometheus.Pipeline:fromConfig(configRandom)
	local o = p:apply(code, "test.lua")
	local res = assert(loadstring(o))()
	assert(res == 30, "Obfuscated code with random seed must execute correctly")
	randomOutputs[i] = o
end

local hasDifference = false
for i = 2, 5 do
	if randomOutputs[i] ~= randomOutputs[1] then
		hasDifference = true
		break
	end
end
assert(hasDifference, "Repeated runs without configured seed must produce different outputs")

-- 4. Verify fallback path when OpenSSL / io.popen is unavailable
local savedPopen = io.popen
io.popen = nil
local pFallback = Prometheus.Pipeline:fromConfig(configRandom)
local oFallback = pFallback:apply(code, "fallback.lua")
io.popen = savedPopen

local resFallback = assert(loadstring(oFallback))()
assert(resFallback == 30, "Fallback obfuscation must execute correctly")

-- 5. ZenX: the seed source for Seed = 0, also with no io library at all
-- (the clock + memory address fallback the Windows release uses).
local Pipeline = require("prometheus.pipeline")
local seeds = {}
for i = 1, 5 do
	local seed = Pipeline.systemSeed()
	assert(seed >= 1 and seed < 2147483647 and seed % 1 == 0, "bad system seed " .. tostring(seed))
	seeds[seed] = true
end
local distinct = 0
for _ in pairs(seeds) do distinct = distinct + 1 end
assert(distinct >= 4, "system seeds should differ between calls")
local savedIo = io
io = nil
local ok, fallback = pcall(Pipeline.systemSeed)
io = savedIo
assert(ok and fallback >= 1 and fallback < 2147483647, "fallback seed failed: " .. tostring(fallback))

-- 6. math.random keeps whole numbers in range, also for big and float bounds.
for i = 1, 200 do
	local big = math.random(1, 2^24)
	assert(big >= 1 and big <= 2^24 and big % 1 == 0, "math.random(1, 2^24) out of range")
	if _VERSION == "Lua 5.1" and not jit then -- the polyfill; LuaJIT and Lua 5.3+ have their own
		local cut = math.random(1.9, 3.9)
		assert(cut >= 1 and cut <= 3 and cut % 1 == 0, "math.random(1.9, 3.9) must cut toward zero")
	end
end

print("Random seed and math.random regression checks passed")
