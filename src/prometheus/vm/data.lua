-- Scatter the emitted table graph; rebuild ordinary tables once before VM startup.
local unpack = unpack or table.unpack
local Ast = require('prometheus.ast')
local Unparser = require('prometheus.unparser')
local Enums = require('prometheus.enums')
local shuffle = require('prometheus.util').shuffle
local Data = {}

-- Tamper lock: every whole number in the data (table ids, keys, opcodes,
-- operands, number constants) is stored shifted by a secret key. At startup
-- rebuild() hashes all of the data, strings included, and only the untouched
-- data hashes to the value that recovers the key. Cutting out or changing any
-- part of the data scrambles every number, so the script stops working.
local HASH_MOD = 2147483647
local LOCK_RANGE = 1073741824 -- 2^30
local LOCK_HALF = 536870912 -- 2^29

local function lockable(value)
    return type(value) == 'number' and value == value and value >= -LOCK_HALF
        and value < LOCK_HALF and value % 1 == 0
end

local function hashValue(hash, value)
    local kind = type(value)
    if kind == 'number' then
        if lockable(value) then
            return (hash * 31 + value % HASH_MOD) % HASH_MOD
        end
        return (hash * 31 + 3) % HASH_MOD
    elseif kind == 'string' then
        hash = (hash * 31 + #value) % HASH_MOD
        for i = 1, #value do
            hash = (hash * 31 + string.byte(value, i)) % HASH_MOD
        end
        return hash
    elseif kind == 'boolean' then
        return (hash * 31 + (value and 2 or 1)) % HASH_MOD
    end
    return hash
end

-- Packed data (ZenX): the tables are written as one string of base-45 digits
-- (about a quarter of the old size), next to a list of the strings, a list of
-- the other numbers and the digit alphabet, which is shuffled per build:
--   rebuild({data, strings, numbers, alphabet}, count, root, seal)
-- The data is, per table (tables in random order): its locked id, its entry
-- count, then each entry (in random order) as key and value. A key or value is
-- one number whose remainder mod 7 says what it is: 0 small whole number
-- locked mod 2^13, 1 whole number locked mod 2^30, 2 locked table id, 3 index
-- into strings, 4 index into numbers, 5 true, 6 false. Digits are
-- little-endian; the second half of the alphabet marks "more digits follow".
-- Every stored value goes into the tamper hash, in the order it is read.
local BASE = 45
local TAGS = 7
local SMALL_RANGE = 8192 -- 2^13
local SMALL_HALF = 4096

Data.rebuild = [=[
local function rebuild(packed, count, root, seal)
    local data, strings, numbers, alphabet = packed[1], packed[2], packed[3], packed[4]
    local nativeType, nativeByte, nativeFloor = type, string.byte, math.floor
    local digits = {}
    for i = 1, #alphabet do digits[nativeByte(alphabet, i)] = i - 1 end
    local position, length = 1, #data
    local function read()
        local value, scale = 0, 1
        while true do
            local digit = digits[nativeByte(data, position)]
            position = position + 1
            if digit < 45 then return value + digit * scale end
            value = value + (digit - 45) * scale
            scale = scale * 45
        end
    end
    local function typed()
        local raw = read()
        local tag = raw % 7
        local payload = nativeFloor((raw - tag) / 7)
        if tag == 0 then return payload - 4096, tag end
        if tag == 1 or tag == 2 then return payload - 536870912, tag end
        if tag == 3 then return strings[payload], tag end
        if tag == 4 then return numbers[payload], tag end
        return tag == 5, tag
    end
    local hash = 7
    local function mix(value)
        local kind = nativeType(value)
        if kind == "number" then
            if value == value and value >= -536870912 and value < 536870912 and value % 1 == 0 then
                hash = (hash * 31 + value % 2147483647) % 2147483647
            else
                hash = (hash * 31 + 3) % 2147483647
            end
        elseif kind == "string" then
            hash = (hash * 31 + #value) % 2147483647
            for i = 1, #value do
                hash = (hash * 31 + nativeByte(value, i)) % 2147483647
            end
        elseif kind == "boolean" then
            hash = (hash * 31 + (value and 2 or 1)) % 2147483647
        end
    end
    while position <= length do
        mix(read() - 536870912)
        local entries = read()
        mix(entries)
        for _ = 1, entries do
            mix((typed()))
            mix((typed()))
        end
    end
    local key = (seal + hash) % 1073741824
    local small = key % 8192
    local function open(value, tag)
        if tag == 0 then return (value + 4096 - small) % 8192 - 4096 end
        if tag == 1 or tag == 2 then return (value + 536870912 - key) % 1073741824 - 536870912 end
        return value
    end
    local tables = {}
    for i = 1, count do tables[i] = {} end
    position = 1
    while position <= length do
        local target = tables[open(read() - 536870912, 1)]
        for _ = 1, read() do
            local field = open(typed())
            local value, tag = typed()
            value = open(value, tag)
            if tag == 2 then value = tables[value] end
            target[field] = value
        end
    end
    packed[1], packed[2], packed[3], packed[4] = nil, nil, nil, nil
    return tables[root]
end
]=]

-- Host-side mirror of the decoding in rebuild(): the stored values, numbers
-- still locked. Returns a list of tables, each
-- {id = stored id, entries = {{key, keyTag, value, valueTag}, ...}}.
function Data.decode(packed)
    local data, strings, numbers, alphabet = packed[1], packed[2], packed[3], packed[4]
    local digits = {}
    for i = 1, #alphabet do digits[alphabet:byte(i)] = i - 1 end
    local position = 1
    local function read()
        local value, scale = 0, 1
        while true do
            local digit = assert(digits[data:byte(position)], 'bad digit in VM data')
            position = position + 1
            if digit < BASE then return value + digit * scale end
            value = value + (digit - BASE) * scale
            scale = scale * BASE
        end
    end
    local function typed()
        local raw = read()
        local tag = raw % TAGS
        local payload = math.floor((raw - tag) / TAGS)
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

local function hashTables(decoded)
    local hash = 7
    for _, item in ipairs(decoded) do
        hash = hashValue(hash, item.id)
        hash = hashValue(hash, #item.entries)
        for _, entry in ipairs(item.entries) do
            hash = hashValue(hash, entry[1])
            hash = hashValue(hash, entry[3])
        end
    end
    return hash
end

-- Host-side mirror of the unlock in rebuild(), for tests and debugging:
-- records {table id, key, value, isReference} with every number unlocked.
function Data.unlock(packed, seal)
    local decoded = Data.decode(packed)
    local key = (seal + hashTables(decoded)) % LOCK_RANGE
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

function Data.encode(proto, layout)
    local function prototype(value)
        local result, code, children = {}, {}, {}
        for i, instruction in ipairs(value.code) do
            code[i] = layout:encode(instruction, i)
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
    local hash = 7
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
            tag, payload = 2, stored + LOCK_HALF
        elseif type(value) == 'number' and lockable(value) and value >= -SMALL_HALF and value < SMALL_HALF then
            stored = (value + SMALL_HALF + smallKey) % SMALL_RANGE - SMALL_HALF
            tag, payload = 0, stored + SMALL_HALF
        elseif type(value) == 'number' and lockable(value) then
            stored = lockBig(value)
            tag, payload = 1, stored + LOCK_HALF
        elseif type(value) == 'string' then
            if not stringIndex[value] then
                strings[#strings + 1] = value
                stringIndex[value] = #strings
            end
            stored, tag, payload = value, 3, stringIndex[value]
        elseif type(value) == 'number' then
            numbers[#numbers + 1] = value
            stored, tag, payload = value, 4, #numbers
        elseif type(value) == 'boolean' then
            stored, tag, payload = value, value and 5 or 6, 0
        else
            error('Unsupported VM data value: ' .. type(value))
        end
        digits(payload * TAGS + tag)
        hash = hashValue(hash, stored)
    end
    local order = {}
    for i = 1, #tables do order[i] = i end
    shuffle(order)
    for _, index in ipairs(order) do
        local value = tables[index]
        local id = lockBig(ids[index])
        digits(id + LOCK_HALF)
        hash = hashValue(hash, id)
        local fields = shuffle({unpack(keys[value])})
        digits(#fields)
        hash = hashValue(hash, #fields)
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
    return packed, #tables, ids[indices[root]], seal
end

return Data
