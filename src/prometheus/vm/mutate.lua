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
    IDIV = true,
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

return Mutate
