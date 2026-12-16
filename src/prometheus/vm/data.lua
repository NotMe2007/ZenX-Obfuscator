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

-- Packed data (ZenX): every function is its own chunk, unpacked the first
-- time the function is called (staged unpacking), so a memory dump only finds
-- the functions that already ran, and big scripts start faster:
--   rebuild({alphabet, shared, chunk1, chunk2, ...}, seal)
-- alphabet is the digit alphabet, shuffled per build. shared lists the strings
-- two or more functions use. Each chunk is a function (its strings are only
-- decrypted when it runs) returning {data, strings, numbers, count, root}.
-- Chunk 1 is the main function. A function's closures point at a stub that
-- holds its captures, its chunk number and its chunk's seal; the runtime
-- unpacks the chunk into the stub on the first call.
-- A chunk's data is, per table (tables in random order): its locked id, its
-- entry count, then each entry (in random order) as key and value. A key or
-- value is one number whose remainder mod 7 says what it is: a small whole
-- number locked mod 2^13, a whole number locked mod 2^30, a locked table id,
-- an index into strings (past the chunk's own strings: into shared), an index
-- into numbers, true or false. Digits are little-endian; the second half of
-- the alphabet marks "more digits follow". Every stored value goes into the
-- chunk's tamper hash, in the order it is read. A chunk's key comes from its
-- hash and its seal, and the seal of a function's chunk is locked inside the
-- chunk of the function that makes its closures, so the lock is a chain.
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

-- String lock (ZenX): the VM's strings are stored encrypted with the key of
-- their chunk (shared strings with the main chunk's key), so they can only be
-- read after the chunk's data is parsed, hashed and its seal followed down the
-- chain. The cipher is a per-build stream: state = (state * mul + add) mod 2^24,
-- its top byte and the previous plain or stored byte shift each byte.
local CIPHER_MOD = 16777216 -- 2^24
local SHARED_SALT = 32768

Data.DEFAULT_FORMAT = {
    base = 45, seed = 7, mul = 31,
    tags = {small = 0, int = 1, ref = 2, str = 3, num = 4, yes = 5, no = 6},
    cipher = {mul = 1103517, add = 12345, salt = 40503, prev = 77, subtract = true, chainStored = false},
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
        cipher = {
            mul = 4 * math.random(1, 262143) + 1, -- 1 mod 4 and odd add: full period
            add = 2 * math.random(0, 4194303) + 1,
            salt = math.random(1, 65535),
            prev = math.random(0, 255),
            subtract = math.random(0, 1) == 1,
            chainStored = math.random(0, 1) == 1,
        },
    }
end

-- Host side of the string lock; reveal() in rebuild() undoes it.
local function cipherStart(key, salt, cipher)
    return (key + salt * cipher.salt) % CIPHER_MOD
end

local function conceal(text, key, salt, cipher)
    local state, prev, out = cipherStart(key, salt, cipher), cipher.prev, {}
    for i = 1, #text do
        state = (state * cipher.mul + cipher.add) % CIPHER_MOD
        local shift = math.floor(state / 65536) + prev
        local plain = text:byte(i)
        local stored
        if cipher.subtract then stored = (plain + shift) % 256 else stored = (plain - shift) % 256 end
        out[i] = string.char(stored)
        prev = cipher.chainStored and stored or plain
    end
    return table.concat(out)
end

local function reveal(text, key, salt, cipher)
    local state, prev, out = cipherStart(key, salt, cipher), cipher.prev, {}
    for i = 1, #text do
        state = (state * cipher.mul + cipher.add) % CIPHER_MOD
        local shift = math.floor(state / 65536) + prev
        local stored = text:byte(i)
        local plain
        if cipher.subtract then plain = (stored - shift) % 256 else plain = (stored + shift) % 256 end
        out[i] = string.char(plain)
        prev = cipher.chainStored and stored or plain
    end
    return table.concat(out)
end
Data.conceal, Data.reveal = conceal, reveal

local rebuildTemplate = [=[
local rebuild = function(packed, seal)
    local alphabet, shared = packed[1], packed[2]
    local nativeType, nativeByte, nativeFloor = type, string.byte, math.floor
    local nativeChar, nativeConcat, nativeUnpack = string.char, table.concat, unpack or table.unpack
    local nativePcall, nativeError = pcall, error
    local digits = {}
    for i = 1, #alphabet do digits[nativeByte(alphabet, i)] = i - 1 end
    -- Every table rebuild made: a damaged chunk empties them all, so the
    -- whole VM stops, not only the function (whose error a pcall could catch).
    local built = {}
    -- A VM string, decrypted with its chunk's key (see the string lock).
    local function reveal(text, key, salt)
        local state, prev, out, size = (key + salt * __C_SALT__) % 16777216, __C_PREV__, {}, #text
        for i = 1, size do
            state = (state * __C_MUL__ + __C_ADD__) % 16777216
            local stored = nativeByte(text, i)
            local plain = __C_PLAIN__
            out[i] = plain
            prev = __C_CHAIN__
        end
        if size <= 4000 then return nativeChar(nativeUnpack(out, 1, size)) end
        local parts = {}
        for first = 1, size, 4000 do
            local last = first + 3999
            if last > size then last = size end
            parts[#parts + 1] = nativeChar(nativeUnpack(out, first, last))
        end
        return nativeConcat(parts)
    end
    -- Shared strings use the main chunk's key, which comes first.
    local sharedPlain = {}
    local load, unpackChunk
    -- Unpack chunk number index (into target, the function's stub, if given).
    -- Any failure (a damaged chunk can also fail while it is read) empties
    -- every table rebuild made.
    load = function(index, seal, target)
        local ok, result = nativePcall(unpackChunk, index, seal, target)
        if ok and result then return result end
        for i = 1, #built do
            local made = built[i]
            for field in next, made do made[field] = nil end
        end
        nativeError("VM data damaged", 0)
    end
    unpackChunk = function(index, seal, target)
        local chunk = packed[index + 2]()
        packed[index + 2] = nil
        local data, strings, numbers, count, root = chunk[1], chunk[2], chunk[3], chunk[4], chunk[5]
        local own = #strings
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
                -- Strings are read back by index, decrypted once the key is known.
                if tag == __T_STR__ then item = payload end
                values[position], tags[position] = item, tag
                position = position + 1
            end
        end
        local key = (seal + hash) % 1073741824
        local small = key % 8192
        if index == 1 then
            for i = 1, #shared do sharedPlain[i] = reveal(shared[i], key, i + 32768) end
        end
        local plain = {}
        for i = 1, own do plain[i] = reveal(strings[i], key, i) end
        local function open(value, tag)
            __OPEN__
            return value
        end
        local tables = {}
        for i = 1, count do
            local made = {}
            tables[i] = made
            built[#built + 1] = made
        end
        if target then tables[root] = target end
        position = 1
        while position <= size do
            local target = tables[open(values[position], __T_INT__)]
            -- With a wrong key (any change to the chunk or its seal) the ids
            -- come out as random numbers, nearly never a real table.
            if not target then return nil end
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
        return tables[root]
    end
    local top = load(1, seal)
    top[2] = load
    return top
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
        {'tag == ' .. t.str, 'if payload > own then item = shared[payload - own] else item = strings[payload] end'},
        {'tag == ' .. t.num, 'item = numbers[payload]'},
        {'tag == ' .. t.yes, 'item = true'},
        {'tag == ' .. t.no, 'item = false'},
    }, format)
    local open = chain({
        {'tag == ' .. t.small, 'return (value + 4096 - small) % 8192 - 4096'},
        {'tag == ' .. t.int .. ' or tag == ' .. t.ref, 'return (value + 536870912 - key) % 1073741824 - 536870912'},
        {'tag == ' .. t.str, 'if value > own then return sharedPlain[value - own] end\nreturn plain[value]'},
    }, format)
    local c = format.cipher
    local shift = '(nativeFloor(state / 65536) + prev)'
    local values = {
        __BASE__ = tostring(format.base), __SEED__ = tostring(format.seed),
        __T_INT__ = tostring(t.int), __T_REF__ = tostring(t.ref), __T_STR__ = tostring(t.str),
        __MIX__ = mix, __TYPED__ = typed, __OPEN__ = open,
        __C_SALT__ = tostring(c.salt), __C_PREV__ = tostring(c.prev),
        __C_MUL__ = tostring(c.mul), __C_ADD__ = tostring(c.add),
        __C_PLAIN__ = c.subtract and '(stored - ' .. shift .. ') % 256' or '(stored + ' .. shift .. ') % 256',
        __C_CHAIN__ = c.chainStored and 'stored' or 'plain',
    }
    return (rebuildTemplate:gsub('__[%u_]+__', function(name) return assert(values[name], name) end))
end

-- The fixed-format decoder, for tests and callers without a format.
Data.rebuild = Data.rebuildSource()

-- Host-side mirror of the decoding of one chunk in rebuild(): the stored
-- values, numbers still locked. chunk is what a chunk function returns,
-- {data, strings, numbers, count, root}; alphabet and shared come from the
-- packed table. Returns a list of tables, each
-- {id = stored id, entries = {{key, keyTag, value, valueTag}, ...}}.
function Data.decodeChunk(chunk, alphabet, shared, format)
    format = format or Data.DEFAULT_FORMAT
    local base = format.base
    local kindOf = {}
    for kind, code in pairs(format.tags) do kindOf[code] = CANONICAL[kind] end
    local data, strings, numbers = chunk[1], chunk[2], chunk[3]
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
        if tag == 3 then
            if payload > #strings then return shared[payload - #strings], tag end
            return strings[payload], tag
        end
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

-- Host-side mirror of the unlock of one chunk, for tests and debugging:
-- records {table id, key, value, isReference} with every number unlocked and
-- every string decrypted (shared strings with this chunk's key, which is right
-- for the main chunk).
function Data.unlockChunk(chunk, alphabet, shared, seal, format)
    format = format or Data.DEFAULT_FORMAT
    local decoded = Data.decodeChunk(chunk, alphabet, shared, format)
    local key = (seal + hashTables(decoded, format)) % LOCK_RANGE
    local small = key % SMALL_RANGE
    local plain = {}
    for i, text in ipairs(chunk[2]) do plain[text] = reveal(text, key, i, format.cipher) end
    for i, text in ipairs(shared) do plain[text] = plain[text] or reveal(text, key, i + SHARED_SALT, format.cipher) end
    local function open(value, tag)
        if tag == 0 then return (value + SMALL_HALF - small) % SMALL_RANGE - SMALL_HALF end
        if tag == 1 or tag == 2 then return (value + LOCK_HALF - key) % LOCK_RANGE - LOCK_HALF end
        if tag == 3 then return plain[value] end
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

-- Returns the packed data as Lua source and the main chunk's seal.
function Data.encode(proto, layout, format)
    format = format or Data.DEFAULT_FORMAT
    local BASE, MUL, TAG = format.base, format.mul, format.tags
    local fields = layout.fields
    -- 1. The prototype tables, and every function in post-order (a function's
    -- children before it: their seals go into its stubs).
    local functions = {}
    local function prototype(value)
        local result, code = {}, {}
        local mask = layout:functionMask()
        for i, instruction in ipairs(value.code) do
            Progress.tick()
            code[i] = layout:encode(instruction, i, mask)
        end
        if mask then
            result[fields.maskMul] = mask.mul
            result[fields.maskAdd] = mask.add
        end
        result[fields.code] = code
        for _, name in ipairs({'constants', 'captures', 'params', 'vararg', 'maxRegister', 'jumps'}) do
            result[fields[name]] = value[name]
        end
        local info = {result = result, children = {}}
        for i, child in ipairs(value.children) do info.children[i] = prototype(child) end
        functions[#functions + 1] = info
        return info
    end
    local main = prototype(proto)
    -- 2. Chunk numbers: the main function is 1, the others in random order.
    local numbersLeft = {}
    for i = 2, #functions do numbersLeft[#numbersLeft + 1] = i end
    shuffle(numbersLeft)
    main.chunk = 1
    for _, info in ipairs(functions) do
        if info ~= main then info.chunk = table.remove(numbersLeft) end
    end
    -- 3. Strings that two or more functions use go to the shared list,
    -- decrypted at start. The rest are only decrypted with their function.
    local used = {}
    for _, info in ipairs(functions) do
        local seen = {}
        for _, value in pairs(info.result[fields.constants] or {}) do
            if type(value) == 'string' and not seen[value] then
                seen[value] = true
                used[value] = (used[value] or 0) + 1
            end
        end
    end
    local shared, sharedIndex = {}, {}
    for value, count in pairs(used) do
        if count > 1 then shared[#shared + 1] = value end
    end
    table.sort(shared)
    shuffle(shared)
    for i, value in ipairs(shared) do sharedIndex[value] = i end

    local unparser = Unparser:new({LuaVersion = Enums.LuaVersion.Lua51})
    local function literal(value)
        return unparser:unparseExpression(Ast.ConstantNode(value), 0)
    end
    local alphabet = table.concat(shuffle({unpack(alphabetChars)}), '', 1, 2 * BASE)
    -- A whole-number float in the script (like 2^3 = 8.0) makes a hash a float
    -- on a Lua 5.3+ host; hand back integers so the output doesn't say 123.0.
    local integer = math.tointeger or function(value) return value end

    -- One chunk: the tables reachable from top, packed with their own lock key.
    -- Returns the chunk function's source and the chunk's seal.
    -- Every chunk's lock key is picked first: shared strings are encrypted
    -- with the main chunk's key, and every chunk hashes them encrypted.
    local cipher = format.cipher
    for _, info in ipairs(functions) do info.lockKey = math.random(0, LOCK_RANGE - 1) end
    local sharedStored = {}
    for i, value in ipairs(shared) do sharedStored[i] = conceal(value, main.lockKey, i + SHARED_SALT, cipher) end

    local function encodeChunk(top, lockKey)
        local tables, indices, keys = {}, {}, {}
        local strings, stringIndex, numbers = {}, {}, {}
        local function collect(value)
            if indices[value] then return end
            Progress.tick()
            tables[#tables + 1] = value
            indices[value] = #tables
            local sorted = {}
            for key in pairs(value) do sorted[#sorted + 1] = key end
            table.sort(sorted)
            keys[value] = sorted
            local function note(item)
                if type(item) == 'string' and not sharedIndex[item] and not stringIndex[item] then
                    strings[#strings + 1] = item
                    stringIndex[item] = #strings
                end
            end
            for _, key in ipairs(sorted) do
                local entry = value[key]
                note(key)
                if type(entry) == 'table' then collect(entry) else note(entry) end
            end
        end
        collect(top)
        local ownStored = {}
        for i, value in ipairs(strings) do ownStored[i] = conceal(value, lockKey, i, cipher) end
        local ids = {}
        for i = 1, #tables do ids[i] = i end
        shuffle(ids)
        local smallKey = lockKey % SMALL_RANGE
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
                tag = TAG.str
                if stringIndex[value] then
                    payload = stringIndex[value]
                    stored = ownStored[payload]
                else
                    local index = assert(sharedIndex[value], 'VM string missing')
                    payload, stored = #strings + index, sharedStored[index]
                end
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
            local entries = {}
            for i, key in ipairs(keys[value]) do entries[i] = key end
            shuffle(entries)
            digits(#entries)
            hash = hashValue(hash, #entries, MUL)
            for _, key in ipairs(entries) do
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
        for i, value in ipairs(ownStored) do stringLiterals[i] = literal(value) end
        for i, value in ipairs(numbers) do numberLiterals[i] = literal(value) end
        local source = 'function() return {' .. literal(table.concat(out)) .. ',{' .. table.concat(stringLiterals, ',')
            .. '},{' .. table.concat(numberLiterals, ',') .. '},' .. tostring(integer(#tables)) .. ','
            .. tostring(integer(ids[indices[top]])) .. '} end'
        return source, integer(seal)
    end

    -- 4. Chunks, children first. A child's closures point at its stub: its
    -- captures (needed to make the closure), its chunk number and its seal
    -- (stored shifted, so it is locked like other whole numbers).
    local chunks = {}
    for _, info in ipairs(functions) do
        local body = {}
        for key, value in pairs(info.result) do body[key] = value end
        if info ~= main then body[fields.captures] = nil end
        local stubs = {}
        for i, child in ipairs(info.children) do
            stubs[i] = {
                [fields.captures] = child.result[fields.captures],
                [fields.chunk] = child.chunk,
                [fields.seal] = child.seal - LOCK_HALF,
            }
        end
        body[fields.children] = stubs
        -- The main chunk's top table holds the main function at [1]; rebuild
        -- puts the chunk loader at [2].
        local top = info == main and {body} or body
        chunks[info.chunk], info.seal = encodeChunk(top, info.lockKey)
    end
    local sharedLiterals = {}
    for i, value in ipairs(sharedStored) do sharedLiterals[i] = literal(value) end
    local packed = '{' .. literal(alphabet) .. ',{' .. table.concat(sharedLiterals, ',') .. '},'
        .. table.concat(chunks, ',') .. '}'
    return packed, main.seal
end

return Data
