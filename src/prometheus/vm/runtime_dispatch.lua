-- Opcode bodies are kept separate from runtime.lua so both files stay small.
local M = {}
local callBodies = require("prometheus.vm.runtime_calls")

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

local function decoyBody(names)
    if math.random(1, 3) == 1 then
        -- A copy of a real handler: indistinguishable from another alias.
        return bodies[names[math.random(#names)]]
    end
    return decoyTemplates[math.random(#decoyTemplates)]()
end

-- Accepts a layout from vm/layout.lua or a plain {name = id} opcode map.
function M.build(layout)
    local entries = {}
    if layout.handlers then
        local names = {}
        for _, slot in ipairs(layout.handlers) do
            if slot.name then names[#names + 1] = slot.name end
        end
        table.sort(names)
        for _, slot in ipairs(layout.handlers) do
            local body
            if slot.name then
                body = bodies[slot.name]
                assert(body, "Missing VM handler for opcode " .. tostring(slot.name))
            else
                body = decoyBody(names)
            end
            if slot.perm then body = renameOperands(reshape(body), slot.perm) end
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

    local function emit(first, last, depth)
        local prefix = string.rep("    ", depth)
        if first == last then
            local entry = entries[first]
            return prefix .. "if opcode == " .. tostring(entry.id) .. " then\n"
                .. indent(entry.body, prefix .. "    ") .. "\n"
                .. prefix .. "else\n"
                .. prefix .. "    nativeError('unknown VM opcode: ' .. tostring(opcode), 0)\n"
                .. prefix .. "end"
        end

        local middle = math.floor((first + last) / 2)
        local split = entries[middle].id
        return prefix .. "if opcode <= " .. tostring(split) .. " then\n"
            .. emit(first, middle, depth + 1) .. "\n"
            .. prefix .. "else\n"
            .. emit(middle + 1, last, depth + 1) .. "\n"
            .. prefix .. "end"
    end

    assert(#entries > 0, "No VM opcodes registered")
    return emit(1, #entries, 0)
end

return M
