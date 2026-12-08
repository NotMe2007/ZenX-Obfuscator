-- Scatter the emitted table graph; rebuild ordinary tables once before VM startup.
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

Data.rebuild = [=[
local function rebuild(shards, count, root, seal)
    local nativeType, nativeByte = type, string.byte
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
    for i = 1, #shards do
        local shard = shards[i]
        for j = 1, #shard do
            local record = shard[j]
            mix(record[1])
            mix(record[2])
            mix(record[3])
        end
    end
    local key = (seal + hash) % 1073741824
    local function open(value)
        if nativeType(value) == "number" and value >= -536870912 and value < 536870912 and value % 1 == 0 then
            return (value + 536870912 - key) % 1073741824 - 536870912
        end
        return value
    end
    local tables = {}
    for i = 1, count do tables[i] = {} end
    for i = 1, #shards do
        local shard = shards[i]
        for j = 1, #shard do
            local record = shard[j]
            local value = open(record[3])
            if record[4] then value = tables[value] end
            tables[open(record[1])][open(record[2])] = value
        end
        shards[i] = nil
    end
    return tables[root]
end
]=]

-- Host-side mirror of the unlock in rebuild(), for tests and debugging:
-- returns a copy of the shards with every locked number restored.
function Data.unlock(shards, seal)
    local hash = 7
    for _, shard in ipairs(shards) do
        for _, record in ipairs(shard) do
            hash = hashValue(hash, record[1])
            hash = hashValue(hash, record[2])
            hash = hashValue(hash, record[3])
        end
    end
    local key = (seal + hash) % LOCK_RANGE
    local function open(value)
        if lockable(value) then
            return (value + LOCK_HALF - key) % LOCK_RANGE - LOCK_HALF
        end
        return value
    end
    local result = {}
    for i, shard in ipairs(shards) do
        result[i] = {}
        for j, record in ipairs(shard) do
            result[i][j] = {open(record[1]), open(record[2]), open(record[3]), record[4]}
        end
    end
    return result
end

function Data.encode(proto, layout)
    local function prototype(value)
        local result, code, children = {}, {}, {}
        for i, instruction in ipairs(value.code) do
            code[i] = layout:encode(instruction)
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
    local function lock(value)
        if lockable(value) then
            return (value + LOCK_HALF + lockKey) % LOCK_RANGE - LOCK_HALF
        end
        return value
    end
    local function literal(value)
        return unparser:unparseExpression(Ast.ConstantNode(value), 0)
    end
    local records = {}
    for i, value in ipairs(tables) do
        for _, key in ipairs(keys[value]) do
            local entry, reference = value[key], false
            if type(entry) == 'table' then
                entry, reference = ids[indices[entry]], true
            end
            records[#records + 1] = {lock(ids[i]), lock(key), lock(entry), reference}
        end
    end
    shuffle(records)
    local shards = {}
    local count = math.random(3, 5)
    for i = 1, count do shards[i] = {} end
    for i, record in ipairs(records) do
        local shard = shards[(i - 1) % count + 1]
        shard[#shard + 1] = record
    end
    -- Hash the stored data in the same order rebuild() reads it
    local hash = 7
    for _, shard in ipairs(shards) do
        for _, record in ipairs(shard) do
            hash = hashValue(hash, record[1])
            hash = hashValue(hash, record[2])
            hash = hashValue(hash, record[3])
        end
    end
    local seal = (lockKey - hash) % LOCK_RANGE
    for i, shard in ipairs(shards) do
        for j, record in ipairs(shard) do
            shard[j] = '{' .. literal(record[1]) .. ',' .. literal(record[2]) .. ',' .. literal(record[3])
                .. (record[4] and ',1' or '') .. '}'
        end
        shards[i] = '{' .. table.concat(shard, ',') .. '}'
    end
    return '{' .. table.concat(shards, ',') .. '}', #tables, ids[indices[root]], seal
end

return Data
