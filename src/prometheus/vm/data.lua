-- Scatter the emitted table graph; rebuild ordinary tables once before VM startup.
local unpack = unpack or table.unpack
local Ast = require('prometheus.ast')
local Unparser = require('prometheus.unparser')
local Enums = require('prometheus.enums')
local shuffle = require('prometheus.util').shuffle
local Progress = require('prometheus.progress')
local Data = {}

-- Tamper lock: every whole number in the data (table ids, keys, opcodes,
-- operands, number constants) is stored shifted by a secret key. At startup
-- rebuild() hashes all of the data, strings included, and only the untouched
-- data hashes to the value that recovers the key. Cutting out or changing any
-- part of the data scrambles every number, so the script stops working.
local HASH_MOD = 2147483647
local LOCK_RANGE = 1073741824 -- 2^30
local LOCK_HALF = 536870912 -- 2^29

local function whole(value)
    return type(value) == 'number' and value == value and value >= -LOCK_HALF
        and value < LOCK_HALF and value % 1 == 0
end

-- On a Lua 5.3+ host, 8.0 is a float and must stay one (it prints as 8.0
-- there), so only real integers are locked; floats go to the numbers list.
local mathType = math.type
local function lockable(value)
    return whole(value) and (not mathType or mathType(value) == 'integer')
end

-- floor() keeps the hash an integer on Lua 5.3+ when a whole float like 8.0
-- is mixed in; otherwise every unlocked number would turn into a float.
local function hashValue(hash, value, mul)
    local kind = type(value)
    if kind == 'number' then
        if whole(value) then
            return (hash * mul + math.floor(value % HASH_MOD)) % HASH_MOD
        end
        return (hash * mul + 3) % HASH_MOD
    elseif kind == 'string' then
        hash = (hash * mul + #value) % HASH_MOD
        for i = 1, #value do
            hash = (hash * mul + string.byte(value, i)) % HASH_MOD
        end
        return hash
    elseif kind == 'boolean' then
        return (hash * mul + (value and 2 or 1)) % HASH_MOD
    end
    return hash
end

-- Packed data (ZenX): the tables are written as one string of digits (about
-- a quarter of the old size), next to a list of the strings, a list of the
-- other numbers and the digit alphabet, which is shuffled per build:
--   rebuild({data, strings, numbers, alphabet}, count, root, seal)
-- The data is, per table (tables in random order): its locked id, its entry
-- count, then each entry (in random order) as key and value. A key or value is
-- one number whose remainder mod 7 says what it is: a small whole number
-- locked mod 2^13, a whole number locked mod 2^30, a locked table id, an index
-- into strings, an index into numbers, true or false. Digits are
-- little-endian; the second half of the alphabet marks "more digits follow".
-- Every stored value goes into the tamper hash, in the order it is read.
--
-- The format changes per build (Data.newFormat): the digit base, the hash's
-- start value and multiplier, which remainder means which kind of value, and
-- the order of the decoder's branches. DEFAULT_FORMAT is a fixed one for
-- callers that pass none.
local TAGS = 7
local SMALL_RANGE = 8192 -- 2^13
local SMALL_HALF = 4096
local KINDS = {'small', 'int', 'ref', 'str', 'num', 'yes', 'no'}
-- Canonical kind numbers, as Data.decode() reports them.
local CANONICAL = {small = 0, int = 1, ref = 2, str = 3, num = 4, yes = 5, no = 6}

Data.DEFAULT_FORMAT = {
    base = 45, seed = 7, mul = 31,
    tags = {small = 0, int = 1, ref = 2, str = 3, num = 4, yes = 5, no = 6},
}

function Data.newFormat()
    local codes = {0, 1, 2, 3, 4, 5, 6}
    shuffle(codes)
    local tags = {}
    for i, kind in ipairs(KINDS) do tags[kind] = codes[i] end
    return {
        base = math.random(30, 45), -- the alphabet has room for 2 * 45 digits
        seed = math.random(1, 1048575),
        mul = math.random(11, 9973), -- keeps hash * mul + value below 2^53
        tags = tags,
        shuffled = true,
    }
end

local rebuildTemplate = [=[
local rebuild = function(packed, count, root, seal)
    local data, strings, numbers, alphabet = packed[1], packed[2], packed[3], packed[4]
    local nativeType, nativeByte, nativeFloor = type, string.byte, math.floor
    local digits = {}
    for i = 1, #alphabet do digits[nativeByte(alphabet, i)] = i - 1 end
    -- Turn the digit string into numbers once (one loop, no calls per digit).
    local raw, size, value, scale = {}, 0, 0, 1
    for i = 1, #data do
        local digit = digits[nativeByte(data, i)]
        if digit < __BASE__ then
            size = size + 1
            raw[size] = value + digit * scale
            value, scale = 0, 1
        else
            value = value + (digit - __BASE__) * scale
            scale = scale * __BASE__
        end
    end
    local hash = __SEED__
    local function mix(value)
        local kind = nativeType(value)
        __MIX__
    end
    -- Hash every stored value in order, keeping the typed values for the build.
    local values, tags, position = {}, {}, 1
    while position <= size do
        local id = raw[position] - 536870912
        local entries = raw[position + 1]
        mix(id)
        mix(entries)
        values[position] = id
        position = position + 2
        for _ = 1, entries + entries do
            local stored = raw[position]
            local tag = stored % 7
            local payload = nativeFloor((stored - tag) / 7)
            local item
            __TYPED__
            mix(item)
            values[position], tags[position] = item, tag
            position = position + 1
        end
    end
    local key = (seal + hash) % 1073741824
    local small = key % 8192
    local function open(value, tag)
        __OPEN__
        return value
    end
    local tables = {}
    for i = 1, count do tables[i] = {} end
    position = 1
    while position <= size do
        local target = tables[open(values[position], __T_INT__)]
        local entries = raw[position + 1]
        position = position + 2
        for _ = 1, entries do
            local field = open(values[position], tags[position])
            local tag = tags[position + 1]
            local value = open(values[position + 1], tag)
            if tag == __T_REF__ then value = tables[value] end
            target[field] = value
            position = position + 2
        end
    end
    packed[1], packed[2], packed[3], packed[4] = nil, nil, nil, nil
    return tables[root]
end
]=]

-- Joins {condition, body} pairs into one if/elseif chain, in random order when
-- the format is a per-build one.
local function chain(branches, format)
    if format.shuffled then shuffle(branches) end
    local parts = {}
    for i, branch in ipairs(branches) do
        parts[i] = (i == 1 and 'if ' or 'elseif ') .. branch[1] .. ' then ' .. branch[2]
    end
    return table.concat(parts, '\n') .. '\nend'
end

function Data.rebuildSource(format)
    format = format or Data.DEFAULT_FORMAT
    local t, mul = format.tags, tostring(format.mul)
    local mix = chain({
        {'kind == "number"', 'if value == value and value >= -536870912 and value < 536870912 and value % 1 == 0 then\n'
            .. 'hash = (hash * ' .. mul .. ' + nativeFloor(value % 2147483647)) % 2147483647\n'
            .. 'else\nhash = (hash * ' .. mul .. ' + 3) % 2147483647\nend'},
        {'kind == "string"', 'hash = (hash * ' .. mul .. ' + #value) % 2147483647\n'
            .. 'for i = 1, #value do\nhash = (hash * ' .. mul .. ' + nativeByte(value, i)) % 2147483647\nend'},
        {'kind == "boolean"', 'hash = (hash * ' .. mul .. ' + (value and 2 or 1)) % 2147483647'},
    }, format)
    local typed = chain({
        {'tag == ' .. t.small, 'item = payload - 4096'},
        {'tag == ' .. t.int .. ' or tag == ' .. t.ref, 'item = payload - 536870912'},
        {'tag == ' .. t.str, 'item = strings[payload]'},
        {'tag == ' .. t.num, 'item = numbers[payload]'},
        {'tag == ' .. t.yes, 'item = true'},
        {'tag == ' .. t.no, 'item = false'},
    }, format)
    local open = chain({
        {'tag == ' .. t.small, 'return (value + 4096 - small) % 8192 - 4096'},
        {'tag == ' .. t.int .. ' or tag == ' .. t.ref, 'return (value + 536870912 - key) % 1073741824 - 536870912'},
    }, format)
    local values = {
        __BASE__ = tostring(format.base), __SEED__ = tostring(format.seed),
        __T_INT__ = tostring(t.int), __T_REF__ = tostring(t.ref),
        __MIX__ = mix, __TYPED__ = typed, __OPEN__ = open,
    }
    return (rebuildTemplate:gsub('__[%u_]+__', function(name) return assert(values[name], name) end))
end

-- The fixed-format decoder, for tests and callers without a format.
Data.rebuild = Data.rebuildSource()

-- Host-side mirror of the decoding in rebuild(): the stored values, numbers
-- still locked. Returns a list of tables, each
-- {id = stored id, entries = {{key, keyTag, value, valueTag}, ...}}.
function Data.decode(packed, format)
    format = format or Data.DEFAULT_FORMAT
    local base = format.base
    local kindOf = {}
    for kind, code in pairs(format.tags) do kindOf[code] = CANONICAL[kind] end
    local data, strings, numbers, alphabet = packed[1], packed[2], packed[3], packed[4]
    local digits = {}
    for i = 1, #alphabet do digits[alphabet:byte(i)] = i - 1 end
    local position = 1
    local function read()
        local value, scale = 0, 1
        while true do
            local digit = assert(digits[data:byte(position)], 'bad digit in VM data')
            position = position + 1
            if digit < base then return value + digit * scale end
            value = value + (digit - base) * scale
            scale = scale * base
        end
    end
    local function typed()
        local raw = read()
        local code = raw % TAGS
        local tag = kindOf[code]
        local payload = math.floor((raw - code) / TAGS)
        if tag == 0 then return payload - SMALL_HALF, tag end
        if tag == 1 or tag == 2 then return payload - LOCK_HALF, tag end
        if tag == 3 then return strings[payload], tag end
        if tag == 4 then return numbers[payload], tag end
        return tag == 5, tag
    end
    local result = {}
    while position <= #data do
        local entry = {id = read() - LOCK_HALF, entries = {}}
        for i = 1, read() do
            local key, keyTag = typed()
            local value, valueTag = typed()
            entry.entries[i] = {key, keyTag, value, valueTag}
        end
        result[#result + 1] = entry
    end
    return result
end

local function hashTables(decoded, format)
    local hash, mul = format.seed, format.mul
    for _, item in ipairs(decoded) do
        hash = hashValue(hash, item.id, mul)
        hash = hashValue(hash, #item.entries, mul)
        for _, entry in ipairs(item.entries) do
            hash = hashValue(hash, entry[1], mul)
            hash = hashValue(hash, entry[3], mul)
        end
    end
    return hash
end

-- Host-side mirror of the unlock in rebuild(), for tests and debugging:
-- records {table id, key, value, isReference} with every number unlocked.
function Data.unlock(packed, seal, format)
    format = format or Data.DEFAULT_FORMAT
    local decoded = Data.decode(packed, format)
    local key = (seal + hashTables(decoded, format)) % LOCK_RANGE
    local small = key % SMALL_RANGE
    local function open(value, tag)
        if tag == 0 then return (value + SMALL_HALF - small) % SMALL_RANGE - SMALL_HALF end
        if tag == 1 or tag == 2 then return (value + LOCK_HALF - key) % LOCK_RANGE - LOCK_HALF end
        return value
    end
    local records = {}
    for _, item in ipairs(decoded) do
        local id = open(item.id, 1)
        for _, entry in ipairs(item.entries) do
            records[#records + 1] = {id, open(entry[1], entry[2]), open(entry[3], entry[4]), entry[4] == 2}
        end
    end
    return records
end

-- Printable characters that need no escaping in a quoted Lua string.
local alphabetChars = {}
for byte = 33, 126 do
    if byte ~= 34 and byte ~= 39 and byte ~= 92 then alphabetChars[#alphabetChars + 1] = string.char(byte) end
end

function Data.encode(proto, layout, format)
    format = format or Data.DEFAULT_FORMAT
    local BASE, MUL, TAG = format.base, format.mul, format.tags
    local function prototype(value)
        local result, code, children = {}, {}, {}
        local mask = layout:functionMask()
        for i, instruction in ipairs(value.code) do
            Progress.tick()
            code[i] = layout:encode(instruction, i, mask)
        end
        if mask then
            result[layout.fields.maskMul] = mask.mul
            result[layout.fields.maskAdd] = mask.add
        end
        for i, child in ipairs(value.children) do children[i] = prototype(child) end
        result[layout.fields.code] = code
        result[layout.fields.children] = children
        for _, name in ipairs({'constants', 'captures', 'params', 'vararg', 'maxRegister'}) do
            result[layout.fields[name]] = value[name]
        end
        return result
    end
    local root = {prototype(proto)}
    local tables, indices, keys = {}, {}, {}
    local function collect(value)
        if indices[value] then return end
        Progress.tick()
        tables[#tables + 1] = value
        indices[value] = #tables
        local sorted = {}
        for key in pairs(value) do sorted[#sorted + 1] = key end
        table.sort(sorted)
        keys[value] = sorted
        for _, key in ipairs(sorted) do
            if type(value[key]) == 'table' then collect(value[key]) end
        end
    end
    collect(root)
    local ids = {}
    for i = 1, #tables do ids[i] = i end
    shuffle(ids)
    local unparser = Unparser:new({LuaVersion = Enums.LuaVersion.Lua51})
    local lockKey = math.random(0, LOCK_RANGE - 1)
    local smallKey = lockKey % SMALL_RANGE
    local function literal(value)
        return unparser:unparseExpression(Ast.ConstantNode(value), 0)
    end

    local alphabet = table.concat(shuffle({unpack(alphabetChars)}), '', 1, 2 * BASE)
    local strings, stringIndex, numbers = {}, {}, {}
    local out = {}
    local hash = format.seed
    local function digits(value)
        assert(value >= 0 and value % 1 == 0, 'VM data digits must be whole numbers')
        while true do
            local digit = value % BASE
            value = (value - digit) / BASE
            if value == 0 then
                out[#out + 1] = alphabet:sub(digit + 1, digit + 1)
                return
            end
            out[#out + 1] = alphabet:sub(BASE + digit + 1, BASE + digit + 1)
        end
    end
    local function lockBig(value)
        return (value + LOCK_HALF + lockKey) % LOCK_RANGE - LOCK_HALF
    end
    -- Write one key or value; hash what rebuild() will read back.
    local function typed(value, reference)
        local tag, payload, stored
        if reference then
            stored = lockBig(value)
            tag, payload = TAG.ref, stored + LOCK_HALF
        elseif type(value) == 'number' and lockable(value) and value >= -SMALL_HALF and value < SMALL_HALF then
            stored = (value + SMALL_HALF + smallKey) % SMALL_RANGE - SMALL_HALF
            tag, payload = TAG.small, stored + SMALL_HALF
        elseif type(value) == 'number' and lockable(value) then
            stored = lockBig(value)
            tag, payload = TAG.int, stored + LOCK_HALF
        elseif type(value) == 'string' then
            if not stringIndex[value] then
                strings[#strings + 1] = value
                stringIndex[value] = #strings
            end
            stored, tag, payload = value, TAG.str, stringIndex[value]
        elseif type(value) == 'number' then
            numbers[#numbers + 1] = value
            stored, tag, payload = value, TAG.num, #numbers
        elseif type(value) == 'boolean' then
            stored, tag, payload = value, value and TAG.yes or TAG.no, 0
        else
            error('Unsupported VM data value: ' .. type(value))
        end
        digits(payload * TAGS + tag)
        hash = hashValue(hash, stored, MUL)
    end
    local order = {}
    for i = 1, #tables do order[i] = i end
    shuffle(order)
    for position, index in ipairs(order) do
        Progress.tick(position, #order)
        local value = tables[index]
        local id = lockBig(ids[index])
        digits(id + LOCK_HALF)
        hash = hashValue(hash, id, MUL)
        -- Copy with a loop: unpack() stops at about 8000 items on Lua 5.1,
        -- and a big function's code table has one key per VM instruction.
        local fields = {}
        for i, key in ipairs(keys[value]) do fields[i] = key end
        shuffle(fields)
        digits(#fields)
        hash = hashValue(hash, #fields, MUL)
        for _, key in ipairs(fields) do
            local entry = value[key]
            assert(type(key) ~= 'table', 'VM data keys cannot be tables')
            typed(key, false)
            if type(entry) == 'table' then
                typed(ids[indices[entry]], true)
            else
                typed(entry, false)
            end
        end
    end
    local seal = (lockKey - hash) % LOCK_RANGE
    local stringLiterals, numberLiterals = {}, {}
    for i, value in ipairs(strings) do stringLiterals[i] = literal(value) end
    for i, value in ipairs(numbers) do numberLiterals[i] = literal(value) end
    local packed = '{' .. literal(table.concat(out)) .. ',{' .. table.concat(stringLiterals, ',')
        .. '},{' .. table.concat(numberLiterals, ',') .. '},' .. literal(alphabet) .. '}'
    -- A whole-number float in the script (like 2^3 = 8.0) makes the hash a float
    -- on a Lua 5.3+ host; hand back integers so the output doesn't say 123.0.
    local whole = math.tointeger or function(value) return value end
    return packed, #tables, whole(ids[indices[root]]), whole(seal)
end

return Data
