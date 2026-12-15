-- Choose instruction encoding and metadata keys per VM. Compiler IR stays semantic.
local opcodes = require('prometheus.vm.opcodes')
local shuffle = require('prometheus.util').shuffle
-- chunk and seal: a function's stub until its chunk is unpacked (vm/data.lua).
-- jumps: the function's jump table (Vmify ShuffleBlocks).
local fields = {'code', 'constants', 'captures', 'params', 'vararg', 'maxRegister', 'children', 'chunk', 'seal', 'jumps'}
local Layout = {}
Layout.__index = Layout

-- Opcodes whose handler uses LuaU-only syntax. They are left out of the
-- runtime unless the compiled script needs them, so Lua 5.1 output stays valid.
local optional = {IDIV = true}

local ID_RANGE = 4095

-- One opcode mask (multiplier and offset) per function: the same number means
-- a different instruction in every function. The modulus is shared.
local function newMask(modulus)
    return {mul = math.random(7, 65521), add = math.random(0, modulus - 1), mod = modulus}
end

-- options (all optional, all off by default):
--   aliases  most opcode numbers per instruction type (1 = one number each)
--   decoys   handlers for opcode numbers that are never used
--   mask     store opcodes mixed with their position, so equal instructions
--            look different in the data and the numbers mean nothing on their own
--   mutate   handler variants and a random dispatch tree (runtime_dispatch.lua)
-- fused: instruction pairs from Mutate.fuse() that get a handler of their own.
function Layout.new(include, options, fused)
    include = include or {}
    options = options or {}
    local maxAliases = math.max(1, math.floor(options.aliases or 1))
    local decoys = math.max(0, math.floor(options.decoys or 0))
    local polymorphic = maxAliases > 1 or decoys > 0
    local entries = {}
    for name, id in pairs(opcodes) do
        if not optional[name] or include[name] then
            entries[#entries + 1] = {name = name, id = id}
        end
    end
    table.sort(entries, function(left, right) return left.id < right.id end)
    for _, def in ipairs(fused or {}) do
        entries[#entries + 1] = {name = def.first .. '+' .. def.second, id = def.semantic,
            first = def.first, second = def.second}
    end
    -- One handler slot per opcode number: real opcodes (maybe several numbers
    -- each) and decoys that no instruction uses.
    local slots = {}
    for _, entry in ipairs(entries) do
        local count = maxAliases > 1 and math.random(1, maxAliases) or 1
        for alias = 1, count do
            slots[#slots + 1] = {name = entry.name, semantic = entry.id, alias = alias,
                first = entry.first, second = entry.second}
        end
    end
    for decoy = 1, decoys do slots[#slots + 1] = {decoy = decoy} end
    -- Opcode numbers: a shuffled 1..N for a plain layout. A polymorphic one
    -- spreads them over 1..ID_RANGE instead, so the numbers do not give away
    -- how many handlers there are and differ more between builds. They stay
    -- below 4096 so unmasked code still packs as small numbers.
    local ids = {}
    if polymorphic then
        local taken = {}
        for i = 1, #slots do
            local id
            repeat id = math.random(1, ID_RANGE) until not taken[id]
            taken[id] = true
            ids[i] = id
        end
    else
        for i = 1, #slots do ids[i] = i end
        shuffle(ids)
    end
    -- operands: where a, b, c, d are stored in an instruction. A fused
    -- instruction keeps its second half's operands in operands2.
    local layout = setmetatable({opcodes = {}, ids = {}, aliases = {}, handlers = {},
        operands = shuffle({2, 3, 4, 5}), operands2 = shuffle({6, 7, 8, 9}),
        mutate = options.mutate and true or false,
        jumpTable = options.shuffleBlocks and true or false}, Layout)
    for i, slot in ipairs(slots) do
        slot.id = ids[i]
        layout.handlers[i] = slot
        if slot.name then
            local list = layout.aliases[slot.semantic] or {}
            layout.aliases[slot.semantic] = list
            list[#list + 1] = slot
            if slot.alias == 1 then
                layout.opcodes[slot.name] = slot.id
                layout.ids[slot.semantic] = slot.id
            end
        end
    end
    layout.fields = {}
    local used = {}
    for _, name in ipairs(fields) do
        local key
        repeat key = math.random(1024, 16777215) until not used[key]
        used[key] = true
        layout.fields[name] = key
    end
    -- Counted tuples also contain positive array indices, so keep metadata negative.
    layout.countKey = -math.random(1024, 16777215)
    layout.polymorphic = polymorphic
    if polymorphic then
        -- Every handler reads its operands in its own order, so two numbers
        -- for the same instruction also differ in where the operands are.
        for _, slot in ipairs(layout.handlers) do
            slot.perm = shuffle({1, 2, 3, 4})
            if slot.first then slot.perm2 = shuffle({1, 2, 3, 4}) end
        end
    end
    if options.mask then
        layout.mask = newMask(math.random(1048576, 16777216))
        -- Each function stores its own multiplier and offset under these keys.
        for _, name in ipairs({'maskMul', 'maskAdd'}) do
            local key
            repeat key = math.random(1024, 16777215) until not used[key]
            used[key] = true
            layout.fields[name] = key
        end
    end
    return layout
end

-- A new mask for one function, or nil when the layout does not mask opcodes.
function Layout:functionMask()
    return self.mask and newMask(self.mask.mod)
end

-- pc is the instruction's position in its prototype (from 1). It is needed
-- when the layout masks opcodes. mask is the function's own mask (from
-- Layout:functionMask()); without one the layout's shared mask is used.
function Layout:encode(instruction, pc, mask)
    local semantic = instruction[1]
    local list = self.aliases[semantic]
    local slot = list and (#list == 1 and list[1] or list[math.random(1, #list)])
    local id = slot and slot.id or self.ids[semantic] or semantic
    mask = self.mask and (mask or self.mask)
    if mask then
        id = (id + assert(pc, 'Masked VM layouts need the instruction position') * mask.mul
            + mask.add) % mask.mod
    end
    local encoded = {id}
    local length = 1
    if instruction.fused then
        -- First half in operands, second half in operands2, each in its
        -- handler's own order.
        local halves = {
            {instruction.fused[1], slot and slot.perm, self.operands},
            {instruction.fused[2], slot and slot.perm2, self.operands2},
        }
        for _, half in ipairs(halves) do
            local part, order, slots = half[1], half[2], half[3]
            for operand = 2, #part do
                local variable = order and order[operand - 1] or operand - 1
                local where = assert(slots[variable], 'Missing VM operand slot')
                encoded[where] = part[operand]
                length = math.max(length, where)
            end
        end
        return encoded, length
    end
    local perm = slot and slot.perm
    for operand = 2, #instruction do
        local variable = perm and perm[operand - 1] or operand - 1
        local where = assert(self.operands[variable], 'Missing VM operand slot')
        encoded[where] = instruction[operand]
        length = math.max(length, where)
    end
    return encoded, length
end

return Layout
