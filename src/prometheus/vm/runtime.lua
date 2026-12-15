-- Builds the Lua 5.1 runtime used by the bytecode emitter. The emitter replaces
-- __PROTOTYPES__ with the startup reconstruction call before parsing the source.
local dispatch = require("prometheus.vm.runtime_dispatch")
local Layout = require("prometheus.vm.layout")

local Runtime = {}

-- Do not query `getfenv(wrapper)` from the wrapper body: that self-reference
-- forms a closure cycle that Cff can keep alive after the wrapper is discarded.
local template = [=[
return (function(prototypes, ...)
__HEADER__

local function pack(...)
    return { [__COUNT_KEY__] = nativeSelect("#", ...), ... }
end

local make

-- ZenX: the register table starts with room for every register, so the
-- registers (numbered in a random order per function) all sit in its fast
-- array part instead of the hash part. table.create on Luau, an unpack of
-- nils elsewhere; very big functions just start empty.
local function registers(count)
    if count > 4096 then return {} end
    if nativeCreate then return nativeCreate(count) end
    return { nativeUnpack(blank, 1, count) }
end

local function loop(P, U, Env, R, V)
    __CODE_AND_CONSTANTS__
    local pc = 1
    local I, opcode, a, b, c, d, x, y, z
    while true do
        I = code[pc]
        opcode = __DECODE_OPCODE__
        pc = pc + 1
        __FETCH_OPERANDS__
        __DISPATCH__
        __CLEANUP__
    end
end

-- Unpacks a function's chunk into its stub (vm/data.lua) on the first call.
local loadChunk = prototypes[2]

local function start(P, U, Env, ...)
    if P[__FIELD_chunk__] then
        loadChunk(P[__FIELD_chunk__], P[__FIELD_seal__] + 536870912, P)
        P[__FIELD_chunk__], P[__FIELD_seal__] = nil, nil
    end
    local R
    local params = P[__FIELD_params__]
    local V
    if not P[__FIELD_vararg__] and #params <= __FAST_PARAMS__ then
        R = registers(P[__FIELD_maxRegister__])
        local argc = nativeSelect("#", ...)
        for i = 1, #params do
            local param = params[i]
            local value
            if i <= argc then value = nativeSelect(i, ...) end
            if param[2] then
                R[param[1]] = { value }
            else
                R[param[1]] = value
            end
        end
    else
        local incoming = pack(...)
        R = registers(P[__FIELD_maxRegister__])
        for i = 1, #params do
            local param = params[i]
            local value = incoming[i]
            if param[2] then
                R[param[1]] = { value }
            else
                R[param[1]] = value
            end
        end
        V = { [__COUNT_KEY__] = 0 }
        if P[__FIELD_vararg__] then
            local first = #params + 1
            if incoming[__COUNT_KEY__] > #params then
                V[__COUNT_KEY__] = incoming[__COUNT_KEY__] - #params
            end
            for i = 1, V[__COUNT_KEY__] do
                V[i] = incoming[first + i - 1]
            end
        end
        incoming = nil
    end
    return loop(P, U, Env, R, V)
end

make = function(P, U, inheritedEnv)
    local wrapper
    if nativeGetfenv and nativeSetfenv then
        wrapper = function(...)
            local Env = nativeGetfenv(1)
            return start(P, U, Env, ...)
        end
        nativeSetfenv(wrapper, inheritedEnv)
    else
        wrapper = function(...)
            return start(P, U, inheritedEnv, ...)
        end
    end
    return wrapper
end

local entryEnv = nativeGetfenv and nativeGetfenv(1) or _ENV or _G
return make(prototypes[1], {}, entryEnv)(...)
end)(__PROTOTYPES__, ...)
]=]

local shuffle = require("prometheus.util").shuffle

local HEADER = {
    "local nativeGetfenv, nativeSetfenv = getfenv, setfenv",
    "local nativeUnpack = unpack or table.unpack",
    "local nativeTonumber, nativeError = tonumber, error",
    "local nativeSelect, nativeIpairs = select, ipairs",
    "local nativeCreate, blank = table.create, {}",
}

-- Equal ways to write the opcode unmask (I[1] - pc * mul - add) % mod.
-- mul and add are the running function's own (maskMul, maskAdd), read once
-- when the function starts; mod is shared.
local DECODE = {
    function(m) return "(I[1] - pc * maskMul - maskAdd) % " .. m.mod end,
    function(m) return "(I[1] - (pc * maskMul + maskAdd)) % " .. m.mod end,
    function(m) return "(I[1] - maskAdd - maskMul * pc) % " .. m.mod end,
    function(m) return "(I[1] - maskAdd + " .. m.mod .. " - pc * maskMul) % " .. m.mod end,
}

-- A polymorphic layout (Vmify with aliases or decoys) also gets runtime text
-- that differs per build: line order, operand fetch order, the opcode unmask
-- expression and the fast-path size for calls. Otherwise the text is fixed.
function Runtime.build(layout)
    layout = layout or Layout.new()
    local vary = layout.polymorphic
    local function pick(list) return vary and list[math.random(1, #list)] or list[1] end
    local function order(list)
        local copy = {}
        for i, item in ipairs(list) do copy[i] = item end
        return vary and shuffle(copy) or copy
    end

    local operands = layout.operands
    local pairsList = {}
    for k, name in ipairs({"a", "b", "c", "d"}) do pairsList[k] = {name, "I[" .. tostring(operands[k]) .. "]"} end
    pairsList = order(pairsList)
    local names, reads = {}, {}
    for k, pair in ipairs(pairsList) do names[k], reads[k] = pair[1], pair[2] end
    local fetch = table.concat(names, ", ") .. " = " .. table.concat(reads, ", ")

    local decode = "I[1]"
    if layout.mask then decode = pick(DECODE)(layout.mask) end

    local cleared = order({"I", "opcode", "a", "b", "c", "d", "x", "y", "z"})
    local nils = {}
    for k = 1, #cleared do nils[k] = "nil" end
    local cleanup = table.concat(cleared, ", ") .. " = " .. table.concat(nils, ", ")

    local codeAndConstants = pick({
        "local code, K = P[__FIELD_code__], P[__FIELD_constants__]",
        "local K, code = P[__FIELD_constants__], P[__FIELD_code__]",
    })
    if layout.jumpTable then
        codeAndConstants = codeAndConstants .. "\n    local T = P[__FIELD_jumps__]"
    end
    if layout.mask then
        codeAndConstants = codeAndConstants .. "\n    " .. pick({
            "local maskMul, maskAdd = P[__FIELD_maskMul__], P[__FIELD_maskAdd__]",
            "local maskAdd, maskMul = P[__FIELD_maskAdd__], P[__FIELD_maskMul__]",
        })
    end

    local parts = {
        __HEADER__ = table.concat(order(HEADER), "\n"),
        __FETCH_OPERANDS__ = fetch,
        __DECODE_OPCODE__ = decode,
        __CLEANUP__ = cleanup,
        __CODE_AND_CONSTANTS__ = codeAndConstants,
        __FAST_PARAMS__ = tostring(vary and math.random(2, 4) or 3),
    }
    local source = template:gsub("__[%u_]+__", function(name)
        if name == "__DISPATCH__" then return dispatch.build(layout) end
        return parts[name]
    end)
    source = source:gsub('__FIELD_(%w+)__', function(name)
        return tostring(assert(layout.fields[name], 'Missing VM prototype key'))
    end):gsub('__COUNT_KEY__', function() return tostring(layout.countKey) end)
    return source
end

return Runtime
