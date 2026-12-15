-- ZenX: per-build VM mutation. The instruction set and the register numbers
-- change every build, so tooling written against one build does not fit the
-- next. Both parts work on the compiled prototypes, before they are packed:
--   shuffleRegisters  each function numbers its registers in its own random order
--   fuse              a random set of instruction pairs that often follow each
--                     other becomes one instruction with one handler
-- Handler variants and the dispatch tree shape are in runtime_dispatch.lua.
local opcodes = require('prometheus.vm.opcodes')
local shuffle = require('prometheus.util').shuffle
local Mutate = {}

local names = {}
for name, id in pairs(opcodes) do names[id] = name end

-- What each operand of an instruction is, in order:
--   r  a register (0 = none)    R  a list of registers
--   -  something else (constant, upvalue, child, jump target, count, mode)
local KINDS = {
    LOAD = 'r-', NIL = 'r', MOVE = 'rr', CLEAR = 'r', CELL = 'rr', GETCELL = 'rr', SETCELL = 'rr',
    GETUP = 'r-', SETUP = '-r', GLOBAL = 'r-', SETGLOBAL = '-r',
    GETTABLE = 'rrr', SETTABLE = 'rrr', TABLE = 'r', EXPAND = 'r-r',
    ARGS = 'rRr', TAKE = 'rr-', VARARG = 'r', CALL = 'rrr-', RETURN = 'r',
    TAILCALL = 'rr', CLOSURE = 'r-', JMP = '-', JFALSE = 'r-', JTRUE = 'r-',
    ADD = 'rrr', SUB = 'rrr', MUL = 'rrr', DIV = 'rrr', MOD = 'rrr', POW = 'rrr', CONCAT = 'rrr',
    LT = 'rrr', LE = 'rrr', GT = 'rrr', GE = 'rrr', EQ = 'rrr', NE = 'rrr', IDIV = 'rrr',
    NOT = 'rr', NEG = 'rr', LEN = 'rr',
    FORPREP = 'rrr', FORCHECK = 'rrrr', CLEARS = 'R',
    CALL0 = 'rrR-', CALL1 = 'rrR-', CALL2 = 'rrR-', CALL3 = 'rrR-',
    TAILCALL0 = 'rR', TAILCALL1 = 'rR', TAILCALL2 = 'rR', TAILCALL3 = 'rR',
    RETURN0 = '', RETURN1 = 'r', RETURN2 = 'rr', RETURN3 = 'rrr',
    BRANCH = 'r--',
}
for name in pairs(opcodes) do
    assert(KINDS[name], 'Missing VM operand kinds for ' .. name)
end
Mutate.KINDS = KINDS

-- Number one function's registers (and those its closures capture) in a new
-- random order. Registers stay 1..maxRegister, so the register table keeps
-- its fast array part.
local function shuffleProto(proto)
    local count = proto.maxRegister or 0
    local perm = {}
    for i = 1, count do perm[i] = i end
    shuffle(perm)
    -- 0 means "no register" (like the result of a call whose value is unused).
    local function reg(register)
        if register == 0 then return 0 end
        return assert(perm[register], 'VM register out of range')
    end
    -- Register lists can be shared between instructions: map each list once.
    local lists = {}
    local function list(registers)
        if not lists[registers] then
            local copy = {}
            for i, register in ipairs(registers) do copy[i] = reg(register) end
            lists[registers] = copy
        end
        return lists[registers]
    end
    local code = {}
    for pc, instruction in ipairs(proto.code) do
        local kinds = assert(KINDS[names[instruction[1]]], 'Unknown VM instruction')
        local copy = {}
        for i = 1, #instruction do copy[i] = instruction[i] end
        for k = 1, #kinds do
            local kind, value = kinds:sub(k, k), copy[k + 1]
            if value ~= nil then
                if kind == 'r' then
                    copy[k + 1] = reg(value)
                elseif kind == 'R' then
                    copy[k + 1] = list(value)
                end
            end
        end
        code[pc] = copy
    end
    proto.code = code
    for i, param in ipairs(proto.params) do
        proto.params[i] = {reg(param[1]), param[2]}
    end
    -- A closure copies captured registers of this function when it is made.
    for _, child in ipairs(proto.children) do
        for i, capture in ipairs(child.captures) do
            if capture[1] == 0 then child.captures[i] = {0, reg(capture[2])} end
        end
        shuffleProto(child)
    end
end

function Mutate.shuffleRegisters(proto)
    shuffleProto(proto)
    return proto
end

-- Pairs whose first instruction always falls through to the second: never a
-- jump or a return. IDIV stays alone (its handler is only in Luau output).
local NOT_FIRST = {
    JMP = true, JFALSE = true, JTRUE = true, RETURN = true, TAILCALL = true,
    RETURN0 = true, RETURN1 = true, RETURN2 = true, RETURN3 = true,
    TAILCALL0 = true, TAILCALL1 = true, TAILCALL2 = true, TAILCALL3 = true,
    IDIV = true, BRANCH = true,
}
local function fusable(first, second)
    return not NOT_FIRST[first] and second ~= 'IDIV'
end

-- Fused instructions get semantic numbers above every real one.
Mutate.FUSED_BASE = 1000
local CANDIDATES = 24 -- the most common pairs a build picks from
local MIN_FUSED, MAX_FUSED = 6, 12

local function eachProto(proto, fn)
    fn(proto)
    for _, child in ipairs(proto.children) do eachProto(child, fn) end
end

local function jumpTargets(code)
    local targets = {}
    for _, instruction in ipairs(code) do
        local name = names[instruction[1]]
        if name == 'JMP' then
            targets[instruction[2]] = true
        elseif name == 'JFALSE' or name == 'JTRUE' then
            targets[instruction[3]] = true
        elseif name == 'BRANCH' then
            targets[instruction[3]], targets[instruction[4]] = true, true
        end
    end
    return targets
end

-- Pick a random set of the pairs that appear most often (never across a jump
-- target) and rewrite every function to use them. A fused instruction is
-- {semantic, fused = {first, second}}. Returns the pairs, for the layout:
-- {{semantic = n, first = 'LOAD', second = 'GETTABLE'}, ...}.
function Mutate.fuse(proto)
    local counts = {}
    eachProto(proto, function(p)
        local targets = jumpTargets(p.code)
        for i = 1, #p.code - 1 do
            local first, second = names[p.code[i][1]], names[p.code[i + 1][1]]
            if not targets[i + 1] and fusable(first, second) then
                local key = first .. '+' .. second
                counts[key] = (counts[key] or 0) + 1
            end
        end
    end)
    local candidates = {}
    for key, count in pairs(counts) do candidates[#candidates + 1] = {key = key, count = count} end
    table.sort(candidates, function(left, right)
        if left.count ~= right.count then return left.count > right.count end
        return left.key < right.key
    end)
    while #candidates > CANDIDATES do candidates[#candidates] = nil end
    shuffle(candidates)
    local wanted = math.min(#candidates, math.random(MIN_FUSED, MAX_FUSED))
    local chosen, pairsList = {}, {}
    for i = 1, wanted do
        local first, second = candidates[i].key:match('^(%w+)%+(%w+)$')
        local def = {semantic = Mutate.FUSED_BASE + i, first = first, second = second}
        chosen[candidates[i].key] = def
        pairsList[#pairsList + 1] = def
    end
    if #pairsList == 0 then return pairsList end
    eachProto(proto, function(p)
        local code, targets = p.code, jumpTargets(p.code)
        local out, newIndex = {}, {}
        local i, count = 1, #code
        while i <= count do
            local instruction, following = code[i], code[i + 1]
            newIndex[i] = #out + 1
            local def = following and not targets[i + 1]
                and chosen[names[instruction[1]] .. '+' .. names[following[1]]]
            if def then
                out[#out + 1] = {def.semantic, fused = {instruction, following}}
                i = i + 2
            else
                out[#out + 1] = instruction
                i = i + 1
            end
        end
        newIndex[count + 1] = #out + 1
        local function retarget(ins)
            local name = names[ins[1]]
            if name == 'JMP' then
                ins[2] = assert(newIndex[ins[2]], 'VM jump target lost')
            elseif name == 'JFALSE' or name == 'JTRUE' then
                ins[3] = assert(newIndex[ins[3]], 'VM jump target lost')
            elseif name == 'BRANCH' then
                ins[3] = assert(newIndex[ins[3]], 'VM jump target lost')
                ins[4] = assert(newIndex[ins[4]], 'VM jump target lost')
            end
        end
        for _, ins in ipairs(out) do
            if ins.fused then
                retarget(ins.fused[1])
                retarget(ins.fused[2])
            else
                retarget(ins)
            end
        end
        p.code = out
    end)
    return pairsList
end

-- Where an instruction's jump targets are: {operand index, ...}.
local function targetSlots(name)
    if name == 'JMP' then return {2} end
    if name == 'JFALSE' or name == 'JTRUE' then return {3} end
    if name == 'BRANCH' then return {3, 4} end
end

-- Instructions after which the next one never runs.
local ENDS = {
    JMP = true, RETURN = true, TAILCALL = true,
    RETURN0 = true, RETURN1 = true, RETURN2 = true, RETURN3 = true,
    TAILCALL0 = true, TAILCALL1 = true, TAILCALL2 = true, TAILCALL3 = true,
}

-- Light control flow flattening inside the VM (Vmify ShuffleBlocks): each
-- function's basic blocks in a random order (the first stays first, the
-- function starts there). A block that ran into the next one now jumps
-- there; a conditional jump followed by its fall-through becomes one BRANCH
-- with both targets, so the extra jumps cost little.
function Mutate.shuffleBlocks(proto)
    eachProto(proto, function(p)
        local code, count = p.code, #p.code
        if count < 3 then return end
        local leaders = {[1] = true}
        for pc, instruction in ipairs(code) do
            local name = names[instruction[1]]
            local slots = targetSlots(name)
            if slots then
                for _, slot in ipairs(slots) do leaders[instruction[slot]] = true end
                leaders[pc + 1] = true
            elseif ENDS[name] then
                leaders[pc + 1] = true
            end
        end
        local blocks = {}
        local first = 1
        for pc = 2, count + 1 do
            if leaders[pc] or pc == count + 1 then
                blocks[#blocks + 1] = {first = first, last = pc - 1}
                first = pc
            end
        end
        local order = {}
        for b = 2, #blocks do order[#order + 1] = blocks[b] end
        shuffle(order)
        table.insert(order, 1, blocks[1])
        -- Jumps keep old targets until every block is placed.
        local out, newIndex, jumps = {}, {}, {}
        for _, block in ipairs(order) do
            for pc = block.first, block.last do
                newIndex[pc] = #out + 1
                out[#out + 1] = code[pc]
                if targetSlots(names[code[pc][1]]) then jumps[#jumps + 1] = code[pc] end
            end
            local lastInstruction = code[block.last]
            local name = names[lastInstruction[1]]
            local following = block.last + 1
            if name == 'JFALSE' or name == 'JTRUE' then
                -- if R[a] then pc = whenTrue else pc = whenFalse end
                local whenTrue, whenFalse = following, lastInstruction[3]
                if name == 'JTRUE' then whenTrue, whenFalse = lastInstruction[3], following end
                local branch = {opcodes.BRANCH, lastInstruction[2], whenTrue, whenFalse}
                out[#out] = branch
                jumps[#jumps] = branch
            elseif not ENDS[name] then
                local jump = {opcodes.JMP, following}
                out[#out + 1] = jump
                jumps[#jumps + 1] = jump
            end
        end
        newIndex[count + 1] = #out + 1
        for _, jump in ipairs(jumps) do
            for _, slot in ipairs(targetSlots(names[jump[1]])) do
                jump[slot] = assert(newIndex[jump[slot]], 'VM jump target lost')
            end
        end
        p.code = out
    end)
    return proto
end

-- Every jump goes through the function's jump table: its operand is a
-- state, and p.jumps[state] is the instruction. States are in random order.
function Mutate.hideJumps(proto)
    eachProto(proto, function(p)
        local states, targets = {}, {}
        local list = {}
        local function each(instruction, fn)
            if instruction.fused then
                each(instruction.fused[1], fn)
                each(instruction.fused[2], fn)
                return
            end
            local slots = targetSlots(names[instruction[1]])
            if slots then
                for _, slot in ipairs(slots) do fn(instruction, slot) end
            end
        end
        for _, instruction in ipairs(p.code) do
            each(instruction, function(ins, slot)
                local target = ins[slot]
                if not states[target] then
                    targets[#targets + 1] = target
                    states[target] = true
                end
            end)
        end
        shuffle(targets)
        local jumps = {}
        for state, target in ipairs(targets) do
            jumps[state] = target
            states[target] = state
        end
        for _, instruction in ipairs(p.code) do
            each(instruction, function(ins, slot) ins[slot] = states[ins[slot]] end)
        end
        p.jumps = jumps
    end)
    return proto
end

return Mutate
