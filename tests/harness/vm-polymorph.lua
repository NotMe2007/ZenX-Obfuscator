local loadstring = loadstring or load -- Lua 5.2+ only has load
-- ZenX: opcode aliases, per-handler operand order, decoy handlers and masked
-- opcodes (vm/layout.lua, vm/runtime_dispatch.lua) keep programs working.
local Prometheus = require('src.prometheus')
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error
local Layout = require('prometheus.vm.layout')
local opcodes = require('prometheus.vm.opcodes')
local Runtime = require('prometheus.vm.runtime')

local options = {aliases = 3, decoys = 10, mask = true}
for _, seed in ipairs({1, 4, 17, 99}) do
    math.randomseed(seed)
    local layout = Layout.new(nil, options)
    local seen, decoys, real = {}, 0, 0
    for _, slot in ipairs(layout.handlers) do
        assert(slot.id >= 1 and slot.id <= 4095 and slot.id % 1 == 0 and not seen[slot.id],
            'handler ids must be distinct whole numbers in 1..4095')
        seen[slot.id] = true
        local perm = {}
        for k = 1, 4 do perm[slot.perm[k]] = true end
        assert(perm[1] and perm[2] and perm[3] and perm[4], 'operand order must be a permutation')
        if slot.decoy then decoys = decoys + 1 else real = real + 1 end
    end
    assert(decoys == 10, 'wrong number of decoys')
    for name, semantic in pairs(opcodes) do
        if name ~= 'IDIV' then
            local list = layout.aliases[semantic]
            assert(list and #list >= 1 and #list <= 3, 'each opcode needs 1 to 3 numbers: ' .. name)
            assert(layout.opcodes[name] == list[1].id and layout.ids[semantic] == list[1].id)
        end
    end
    -- Encoding then decoding (as the runtime does) gives back one of the
    -- instruction's own numbers, with each operand where its handler reads it.
    local mask = layout.mask
    for pc = 1, 300 do
        local semantic = opcodes.ADD
        local encoded = layout:encode({semantic, 11, 22, 33}, pc)
        local id = (encoded[1] - pc * mask.mul - mask.add) % mask.mod
        local slot
        for _, candidate in ipairs(layout.aliases[semantic]) do
            if candidate.id == id then slot = candidate end
        end
        assert(slot, 'decoded opcode is not an alias of the instruction')
        for k, expected in ipairs({11, 22, 33}) do
            assert(encoded[layout.operands[slot.perm[k]]] == expected, 'operand stored in the wrong slot')
        end
    end
    -- Each function has its own mask (same modulus): the runtime reads the
    -- function's multiplier and offset, so the same instruction is a
    -- different number in every function.
    local functionMasks = {}
    for f = 1, 4 do
        local own = layout:functionMask()
        assert(own.mod == mask.mod and own.mul >= 7 and own.add >= 0 and own.add < own.mod)
        functionMasks[own.mul .. ':' .. own.add] = true
        for pc = 1, 40 do
            local encoded = layout:encode({opcodes.ADD, 11, 22, 33}, pc, own)
            local id = (encoded[1] - pc * own.mul - own.add) % own.mod
            local found = false
            for _, candidate in ipairs(layout.aliases[opcodes.ADD]) do
                if candidate.id == id then found = true end
            end
            assert(found, 'decoded opcode (function mask) is not an alias of the instruction')
        end
    end
    local count = 0
    for _ in pairs(functionMasks) do count = count + 1 end
    assert(count == 4, 'functions should get different masks')
    assert(layout.fields.maskMul and layout.fields.maskAdd, 'masked layouts store the mask per function')
    -- Every number (aliases and decoys) has a handler in the dispatcher.
    local source = Runtime.build(layout)
    local _, leaves = source:gsub('if opcode == %d+ then', '')
    assert(leaves == #layout.handlers, 'dispatcher must have one handler per opcode number')
    assert(loadstring(source:gsub('__PROTOTYPES__', '{}')), 'runtime must compile')
    assert(source:find('maskMul', 1, true) and not source:find('pc * ' .. mask.mul, 1, true),
        'the runtime must unmask with the function\'s own mask')
end

-- The same instruction is stored as different numbers.
math.randomseed(5)
local layout = Layout.new(nil, options)
local values = {}
for pc = 1, 50 do values[layout:encode({opcodes.MOVE, 1, 2}, pc)[1]] = true end
local distinct = 0
for _ in pairs(values) do distinct = distinct + 1 end
assert(distinct > 40, 'masked opcodes should differ by position')

local function compile(source, settings, version, seed)
    local generated = Prometheus.Pipeline:fromConfig({
        LuaVersion = version or 'Lua51', Seed = seed or 1,
        Steps = {{Name = 'Vmify', Settings = settings}},
    }):apply(source)
    return assert(loadstring(generated))
end

local program = [[
    local function fib(n) if n < 2 then return n end return fib(n - 1) + fib(n - 2) end
    local parts = {}
    for i = 1, 12 do parts[#parts + 1] = fib(i) end
    local t = setmetatable({}, {__index = function(_, k) return k .. "?" end})
    local sum = 0
    for _, v in ipairs({5, 6, 7}) do sum = sum + v * 2 - 1 end
    local s = ("ab"):rep(2) .. tostring(10 % 4) .. tostring(2 ^ 3) .. tostring(-sum)
    return table.concat(parts, ","), t.x, sum, s, select("#", 1, nil, 3), #parts, not nil
]]
local expected = {assert(loadstring(program))()}
for _, seed in ipairs({1, 4, 17}) do
    for _, settings in ipairs({
        {}, {Aliases = 1, Decoys = 0, MaskOpcodes = false}, {Aliases = 4, Decoys = 64, MaskOpcodes = true},
        {Aliases = 2, Decoys = 0, MaskOpcodes = false}, {Aliases = 1, Decoys = 5, MaskOpcodes = true},
    }) do
        local got = {compile(program, settings, 'Lua51', seed)()}
        assert(#got == #expected, 'result count changed')
        for i = 1, #expected do
            assert(got[i] == expected[i], 'result ' .. i .. ' changed: ' .. tostring(got[i]))
        end
    end
end
print('VM opcode aliases, decoys, operand order and masking checks passed')
