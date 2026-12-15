-- Opcode bodies are kept separate from runtime.lua so both files stay small.
local M = {}
local callBodies = require("prometheus.vm.runtime_calls")
local shuffle = require("prometheus.util").shuffle

local bodies = {
    LOAD = [==[R[a] = K[b]]==],
    NIL = [==[R[a] = nil]==],
    MOVE = [==[R[a] = R[b]]==],
    CLEAR = [==[R[a] = nil]==],
    CELL = [==[x = R[b]; R[a] = { x }]==],
    GETCELL = [==[R[a] = R[b][1]]==],
    SETCELL = [==[R[a][1] = R[b]]==],
    GETUP = [==[R[a] = U[b][1]]==],
    SETUP = [==[U[a][1] = R[b]]==],
    GLOBAL = [==[R[a] = Env[K[b]]]==],
    SETGLOBAL = [==[Env[K[a]] = R[b]]==],
    GETTABLE = [==[R[a] = R[b][R[c]]]==],
    SETTABLE = [==[R[a][R[b]] = R[c]]==],
    TABLE = [==[R[a] = {}]==],
    EXPAND = [==[
        x = R[c]
        for y = 1, x[__COUNT_KEY__] do
            R[a][b + y - 1] = x[y]
        end
    ]==],
    ARGS = [==[
        x = { [__COUNT_KEY__] = 0 }
        for _, y in nativeIpairs(b) do
            x[__COUNT_KEY__] = x[__COUNT_KEY__] + 1
            x[x[__COUNT_KEY__]] = R[y]
        end
        if c ~= 0 then
            y = R[c]
            for d = 1, y[__COUNT_KEY__] do
                x[__COUNT_KEY__] = x[__COUNT_KEY__] + 1
                x[x[__COUNT_KEY__]] = y[d]
            end
        end
        R[a] = x
    ]==],
    TAKE = [==[R[a] = R[b][c]]==],
    VARARG = [==[R[a] = V]==],
    RETURN = [==[
        x = R[a]
        return nativeUnpack(x, 1, x[__COUNT_KEY__])
    ]==],
    CLOSURE = [==[
        x = P[__FIELD_children__][b]
        y = {}
        for d = 1, #x[__FIELD_captures__] do
            local capture = x[__FIELD_captures__][d]
            if capture[1] == 0 then
                y[d] = R[capture[2]]
            else
                y[d] = U[capture[2]]
            end
        end
        R[a] = make(x, y, Env)
    ]==],
    JMP = [==[pc = a]==],
    BRANCH = [==[x = R[a]; R[a] = nil; if x then pc = b else pc = c end]==],
    JFALSE = [==[x = R[a]; R[a] = nil; if not x then pc = b end]==],
    JTRUE = [==[x = R[a]; R[a] = nil; if x then pc = b end]==],
    ADD = [==[R[a] = R[b] + R[c]]==],
    SUB = [==[R[a] = R[b] - R[c]]==],
    MUL = [==[R[a] = R[b] * R[c]]==],
    DIV = [==[R[a] = R[b] / R[c]]==],
    MOD = [==[R[a] = R[b] % R[c]]==],
    IDIV = [==[R[a] = R[b] // R[c]]==],
    POW = [==[R[a] = R[b] ^ R[c]]==],
    CONCAT = [==[R[a] = R[b] .. R[c]]==],
    LT = [==[R[a] = R[b] < R[c]]==],
    LE = [==[R[a] = R[b] <= R[c]]==],
    GT = [==[R[a] = R[b] > R[c]]==],
    GE = [==[R[a] = R[b] >= R[c]]==],
    EQ = [==[R[a] = R[b] == R[c]]==],
    NE = [==[R[a] = R[b] ~= R[c]]==],
    NOT = [==[R[a] = not R[b]]==],
    NEG = [==[R[a] = -R[b]]==],
    LEN = [==[R[a] = #R[b]]==],
    FORPREP = [==[
        x = nativeTonumber(R[a])
        if x == nil then nativeError("'for' initial value must be a number", 0) end
        R[a] = x
        x = nativeTonumber(R[b])
        if x == nil then nativeError("'for' limit must be a number", 0) end
        R[b] = x
        x = nativeTonumber(R[c])
        if x == nil then nativeError("'for' step must be a number", 0) end
        R[c] = x
    ]==],
    FORCHECK = [==[
        if R[d] ~= R[d] then
            R[a] = false
        elseif R[d] > 0 then
            R[a] = R[b] <= R[c]
        else
            R[a] = R[b] >= R[c]
        end
    ]==],
}

callBodies.merge(bodies)

local OPERANDS = {"a", "b", "c", "d"}

-- Rename the operand variables a, b, c, d of a handler body all at once
-- (semantic operand k is read from variable OPERANDS[perm[k]]). A bijection,
-- so loop variables that reuse an operand name stay correct. Quoted strings
-- are left alone.
local function renameOperands(body, perm)
    local map = {}
    for k = 1, 4 do map[OPERANDS[k]] = OPERANDS[perm[k]] end
    local out, i, n = {}, 1, #body
    while i <= n do
        local quote = body:find("[\"']", i)
        local chunk = body:sub(i, (quote or n + 1) - 1)
        out[#out + 1] = (chunk:gsub("%f[%w_]([abcd])%f[^%w_]", map))
        if not quote then break end
        local mark, close = body:sub(quote, quote), quote + 1
        while close <= n do
            local char = body:sub(close, close)
            if char == "\\" then
                close = close + 2
            elseif char == mark then
                break
            else
                close = close + 1
            end
        end
        out[#out + 1] = body:sub(quote, close)
        i = close + 1
    end
    return table.concat(out)
end

-- Same result, different shape: simple binary handlers may load their
-- operands into temporaries first, in either order. Register reads have no
-- side effects, so the order does not matter.
local function reshape(body)
    local target, left, op, right = body:match("^R%[(%a)%] = R%[(%a)%] (%S+) R%[(%a)%]$")
    if target and math.random(1, 3) ~= 1 then
        if math.random(1, 2) == 1 then
            return ("x = R[%s]; y = R[%s]; R[%s] = x %s y"):format(left, right, target, op)
        end
        return ("y = R[%s]; x = R[%s]; R[%s] = x %s y"):format(right, left, target, op)
    end
    local moved, from = body:match("^R%[(%a)%] = ([RK])%[b%]$")
    if moved and math.random(1, 2) == 1 then
        return ("x = %s[b]; R[%s] = x"):format(from, moved)
    end
    return body
end

-- Handlers for opcode numbers no instruction uses. They look like real ones.
local decoyOps = {"+", "-", "*", "/", "%", ".."}
local decoyCompares = {"<", "<=", "==", "~="}
local decoyTemplates = {
    function() return "R[a] = R[b] " .. decoyOps[math.random(#decoyOps)] .. " K[c]" end,
    function() return "R[a] = K[b] " .. decoyOps[math.random(#decoyOps)] .. " R[c]" end,
    function() return "x = R[b]; R[a] = x[K[c]]" end,
    function() return "R[a][K[b]] = R[c]" end,
    function() return "pc = pc + a" end,
    function() return "x = R[a]; if x " .. decoyCompares[math.random(#decoyCompares)] .. " K[b] then pc = c end" end,
    function() return "R[a] = #K[b]" end,
    function() return "U[a][1] = K[b]" end,
    function() return "R[a] = { R[b], R[c] }" end,
    function() return "x = R[b]; R[a] = x and R[c] or K[d]" end,
    function() return "x = R[a]; R[a] = R[b]; R[b] = x" end,
    function() return "R[a] = R[b] " .. decoyCompares[math.random(#decoyCompares)] .. " K[c]" end,
}

-- ZenX: equal ways to write a handler. A mutating build picks one per
-- handler (aliases of one instruction can differ), so a tool cannot spot an
-- instruction by its handler text. Only register reads (no side effects, the
-- register table has no metatable) move or go through temporaries; every
-- operation that can call a metamethod keeps its operands in the same order:
-- `R[c] > R[b]` is the same comparison as `R[b] < R[c]` in Lua and Luau.
local VARIANTS = {
    LOAD = {"x = K[b]; R[a] = x"},
    MOVE = {"x = R[b]; R[a] = x"},
    CELL = {"R[a] = { R[b] }"},
    GETCELL = {"x = R[b]; R[a] = x[1]"},
    SETCELL = {"x = R[a]; x[1] = R[b]"},
    GETUP = {"x = U[b]; R[a] = x[1]"},
    SETUP = {"x = U[a]; x[1] = R[b]"},
    GLOBAL = {"x = K[b]; R[a] = Env[x]"},
    SETGLOBAL = {"x = K[a]; Env[x] = R[b]"},
    GETTABLE = {"x = R[b]; R[a] = x[R[c]]", "x, y = R[b], R[c]; R[a] = x[y]"},
    SETTABLE = {"x = R[a]; x[R[b]] = R[c]", "x, y = R[a], R[b]; x[y] = R[c]"},
    TAKE = {"x = R[b]; R[a] = x[c]"},
    JFALSE = {
        "x = R[a]; R[a] = nil; if x then else pc = b end",
        "x = R[a]; R[a] = nil; if x == nil or x == false then pc = b end",
        "x = R[a]; R[a] = nil; pc = x and pc or b",
    },
    JTRUE = {
        "x = R[a]; R[a] = nil; if not x then else pc = b end",
        "x = R[a]; R[a] = nil; pc = x and b or pc",
    },
    NOT = {"x = R[b]; R[a] = x == nil or x == false", "if R[b] then R[a] = false else R[a] = true end"},
    EQ = {"R[a] = not (R[b] ~= R[c])"},
    NE = {"R[a] = not (R[b] == R[c])"},
    LT = {"R[a] = R[c] > R[b]"},
    GT = {"R[a] = R[c] < R[b]"},
    LE = {"R[a] = R[c] >= R[b]"},
    GE = {"R[a] = R[c] <= R[b]"},
    LEN = {"x = R[b]; R[a] = #x"},
    NEG = {"x = R[b]; R[a] = -x"},
    RETURN1 = {"x = R[a]; return x"},
    RETURN2 = {"x, y = R[a], R[b]; return x, y"},
}

-- With a jump table (Vmify ShuffleBlocks) a jump's operand is a state, and
-- T (the function's jump table) gives the instruction it goes to.
local JUMP_BODIES = {
    JMP = {"pc = T[a]", "x = T[a]; pc = x"},
    JFALSE = {
        "x = R[a]; R[a] = nil; if not x then pc = T[b] end",
        "x = R[a]; R[a] = nil; if x then else pc = T[b] end",
        "x = R[a]; R[a] = nil; if x == nil or x == false then pc = T[b] end",
    },
    JTRUE = {
        "x = R[a]; R[a] = nil; if x then pc = T[b] end",
        "x = R[a]; R[a] = nil; if not x then else pc = T[b] end",
    },
    BRANCH = {
        "x = R[a]; R[a] = nil; if x then pc = T[b] else pc = T[c] end",
        "x = R[a]; R[a] = nil; if not x then pc = T[c] else pc = T[b] end",
        "x = R[a]; R[a] = nil; pc = T[x and b or c]",
    },
}

local function variant(name, mutate, jumpTable)
    if jumpTable and JUMP_BODIES[name] then
        local list = JUMP_BODIES[name]
        return list[mutate and math.random(1, #list) or 1]
    end
    local list = VARIANTS[name]
    if mutate and list then
        local pick = math.random(0, #list)
        if pick > 0 then return list[pick] end
    end
    return bodies[name]
end

local function decoyBody(names)
    if math.random(1, 3) == 1 then
        -- A copy of a real handler: indistinguishable from another alias.
        return bodies[names[math.random(#names)]]
    end
    return decoyTemplates[math.random(#decoyTemplates)]()
end

-- One handler body, its operands renamed for the slot's operand order.
local function handlerBody(name, perm, mutate, jumpTable)
    local body = variant(name, mutate, jumpTable)
    assert(body, "Missing VM handler for opcode " .. tostring(name))
    if perm then body = renameOperands(reshape(body), perm) end
    return body
end

-- A fused instruction runs its first handler, loads the second half's
-- operands (stored in operands2) and runs the second handler.
local function fusedBody(slot, layout)
    local first = handlerBody(slot.first, slot.perm, layout.mutate, layout.jumpTable)
    local second = handlerBody(slot.second, slot.perm2, layout.mutate, layout.jumpTable)
    local order = {1, 2, 3, 4}
    if layout.mutate then shuffle(order) end
    local targets, reads = {}, {}
    for i, k in ipairs(order) do
        targets[i] = OPERANDS[k]
        reads[i] = "I[" .. tostring(layout.operands2[k]) .. "]"
    end
    return "do\n" .. first .. "\nend\n"
        .. table.concat(targets, ", ") .. " = " .. table.concat(reads, ", ") .. "\n"
        .. "do\n" .. second .. "\nend"
end

-- Accepts a layout from vm/layout.lua or a plain {name = id} opcode map.
function M.build(layout)
    local entries = {}
    if layout.handlers then
        local names = {}
        for _, slot in ipairs(layout.handlers) do
            if slot.name and not slot.first then names[#names + 1] = slot.name end
        end
        table.sort(names)
        for _, slot in ipairs(layout.handlers) do
            local body
            if slot.first then
                body = fusedBody(slot, layout)
            elseif slot.name then
                body = handlerBody(slot.name, slot.perm, layout.mutate, layout.jumpTable)
            else
                body = decoyBody(names)
                if slot.perm then body = renameOperands(reshape(body), slot.perm) end
            end
            entries[#entries + 1] = { id = slot.id, name = slot.name, body = body }
        end
    else
        for name, id in pairs(layout) do
            local body = bodies[name]
            assert(body and type(id) == "number", "Missing VM handler for opcode " .. tostring(name))
            entries[#entries + 1] = { id = id, name = name, body = body }
        end
    end
    table.sort(entries, function(left, right) return left.id < right.id end)
    for i = 2, #entries do
        assert(entries[i - 1].id < entries[i].id, "Duplicate VM opcode ID")
    end

    local function indent(source, prefix)
        return prefix .. source:gsub("\n", "\n" .. prefix)
    end

    -- A mutating build splits the tree at a random point near the middle,
    -- at a random number between the two halves, and writes each test in
    -- one of several equal forms.
    local mutate = layout.handlers and layout.mutate
    local function emit(first, last, depth)
        local prefix = string.rep("    ", depth)
        if first == last then
            local entry = entries[first]
            local test = "opcode == " .. tostring(entry.id)
            if mutate and math.random(1, 2) == 1 then test = tostring(entry.id) .. " == opcode" end
            return prefix .. "if " .. test .. " then\n"
                .. indent(entry.body, prefix .. "    ") .. "\n"
                .. prefix .. "else\n"
                .. prefix .. "    nativeError('unknown VM opcode: ' .. tostring(opcode), 0)\n"
                .. prefix .. "end"
        end

        local middle = math.floor((first + last) / 2)
        local split = entries[middle].id
        if mutate then
            local quarter = math.floor((last - first) / 4)
            middle = math.random(first + quarter, math.max(first + quarter, last - 1 - quarter))
            split = math.random(entries[middle].id, entries[middle + 1].id - 1)
        end
        local low, high = emit(first, middle, depth + 1), emit(middle + 1, last, depth + 1)
        local form = mutate and math.random(1, 6) or 1
        local test
        if form == 1 then test = "opcode <= " .. split
        elseif form == 2 then test = "opcode < " .. (split + 1)
        elseif form == 3 then test = split .. " >= opcode"
        elseif form == 4 then test = (split + 1) .. " > opcode"
        elseif form == 5 then test, low, high = "opcode > " .. split, high, low
        else test, low, high = split .. " < opcode", high, low end
        return prefix .. "if " .. test .. " then\n"
            .. low .. "\n"
            .. prefix .. "else\n"
            .. high .. "\n"
            .. prefix .. "end"
    end

    assert(#entries > 0, "No VM opcodes registered")
    return emit(1, #entries, 0)
end

return M
