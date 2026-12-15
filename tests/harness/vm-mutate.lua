local loadstring = loadstring or load -- Lua 5.2+ only has load
-- ZenX: per-build VM mutation (vm/mutate.lua, Vmify setting Mutate):
-- registers renumbered per function, fused instruction pairs, handler
-- variants and a random dispatch tree keep programs working, and two builds
-- get different VMs.
local Prometheus = require('src.prometheus')
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error
local Parser = require('prometheus.parser')
local Enums = require('prometheus.enums')
local Compiler = require('prometheus.vm.compiler')
local Mutate = require('prometheus.vm.mutate')
local Layout = require('prometheus.vm.layout')
local Runtime = require('prometheus.vm.runtime')
local opcodes = require('prometheus.vm.opcodes')

local function compileProto(source)
    local ast = Parser:new({LuaVersion = Enums.LuaVersion.Lua51}):parse(source)
    return Compiler:compile(ast)
end

local program = [[
    local function fib(n) if n < 2 then return n end return fib(n - 1) + fib(n - 2) end
    local parts = {}
    for i = 1, 12 do parts[#parts + 1] = fib(i) end
    local counter = 0
    local function bump(step, ...)
        counter = counter + step + select("#", ...)
        return counter, ...
    end
    local a, b, c = bump(2, "x", nil)
    local obj = {n = 0}
    function obj:add(x) self.n = self.n + x; return self end
    for i = 1, 20 do obj:add(i % 3) end
    local t = setmetatable({}, {__index = function(_, k) return k .. "?" end,
        __lt = function(x, y) return rawget(x, "v") < rawget(y, "v") end})
    local p, q = setmetatable({v = 1}, getmetatable(t)), setmetatable({v = 2}, getmetatable(t))
    local closures = {}
    for i = 1, 3 do closures[i] = function() return i * counter end end
    local sum, k = 0, 0
    while true do
        k = k + 1
        if k > 10 then break end
        if k % 2 == 0 then sum = sum + k else sum = sum - 1 end
    end
    local s = ("ab"):rep(2) .. tostring(10 % 4) .. tostring(2 ^ 3) .. tostring(-sum)
    local flags = {not nil, not 0, 1 == 1, 1 ~= 1, 2 <= 3, 3 >= 4, p < q, q > p, #parts}
    return table.concat(parts, ","), t.x, a, b, c, obj.n, closures[1](), closures[3](),
        sum, s, tostring(flags[1]) .. tostring(flags[2]) .. tostring(flags[3])
        .. tostring(flags[4]) .. tostring(flags[5]) .. tostring(flags[6])
        .. tostring(flags[7]) .. tostring(flags[8]) .. flags[9]
]]
local expected = {assert(loadstring(program))()}

local function build(settings, seed)
    return Prometheus.Pipeline:fromConfig({
        LuaVersion = 'Lua51', Seed = seed,
        Steps = {{Name = 'Vmify', Settings = settings}},
    }):apply(program)
end

-- 1. Same results with mutation on, in every combination of the other settings.
for _, seed in ipairs({1, 4, 17, 23, 99}) do
    for _, settings in ipairs({
        {}, {Mutate = true, Aliases = 1, Decoys = 0, MaskOpcodes = false},
        {Mutate = true, Aliases = 4, Decoys = 64, MaskOpcodes = true}, {Mutate = false},
    }) do
        local got = {assert(loadstring(build(settings, seed)))()}
        assert(#got == #expected, 'result count changed')
        for i = 1, #expected do
            assert(got[i] == expected[i], ('seed %d result %d changed: %s'):format(seed, i, tostring(got[i])))
        end
    end
end

-- 2. Register shuffle: a permutation of 1..maxRegister per function, also in
-- params and in the captures of child closures.
math.randomseed(7)
local proto = compileProto(program)
local before = compileProto(program)
Mutate.shuffleRegisters(proto)
local function checkProto(p, q)
    assert(p.maxRegister == q.maxRegister, 'maxRegister must not change')
    assert(#p.code == #q.code, 'instruction count must not change')
    for i, param in ipairs(p.params) do
        assert(param[1] >= 1 and param[1] <= p.maxRegister and param[2] == q.params[i][2])
    end
    for i, child in ipairs(p.children) do checkProto(child, q.children[i]) end
end
checkProto(proto, before)

-- 3. Fusion: pairs become one instruction, jumps still land on real
-- instructions, and each build picks its own set.
local function fusedSet(seed)
    math.randomseed(seed)
    local p = compileProto(program)
    local count = 0
    for _ in ipairs(p.code) do count = count + 1 end
    local pairsList = Mutate.fuse(p)
    assert(#pairsList >= 1, 'a build should fuse some pairs')
    local fusedCount = 0
    for pc, ins in ipairs(p.code) do
        if ins.fused then
            fusedCount = fusedCount + 1
            assert(ins[1] > Mutate.FUSED_BASE, 'fused instructions get their own numbers')
        elseif ins[1] == opcodes.JMP then
            assert(p.code[ins[2]] or ins[2] == #p.code + 1, 'jump past the code')
        elseif ins[1] == opcodes.JFALSE or ins[1] == opcodes.JTRUE then
            assert(p.code[ins[3]] or ins[3] == #p.code + 1, 'jump past the code')
        end
    end
    local keys = {}
    for _, def in ipairs(pairsList) do keys[#keys + 1] = def.first .. '+' .. def.second end
    table.sort(keys)
    return table.concat(keys, ' '), fusedCount
end
local sets = {}
for _, seed in ipairs({1, 2, 3, 4, 5, 6}) do
    local set, fusedCount = fusedSet(seed)
    assert(fusedCount > 0, 'no instruction was fused')
    sets[set] = true
end
local distinct = 0
for _ in pairs(sets) do distinct = distinct + 1 end
assert(distinct >= 4, 'builds should fuse different sets of pairs')

-- 4. Two mutating builds of the same layout settings get different runtime text.
local texts = {}
for _, seed in ipairs({1, 2, 3}) do
    math.randomseed(seed)
    local layout = Layout.new(nil, {aliases = 2, decoys = 8, mask = true, mutate = true},
        {{semantic = Mutate.FUSED_BASE + 1, first = 'LOAD', second = 'GETTABLE'}})
    local source = Runtime.build(layout)
    assert(loadstring((source:gsub('__PROTOTYPES__', '{}'))), 'mutated runtime must compile')
    texts[source] = true
end
distinct = 0
for _ in pairs(texts) do distinct = distinct + 1 end
assert(distinct == 3, 'mutated runtimes should differ')

print('VM mutation (register shuffle, fused instructions, handler variants, dispatch tree) checks passed')
