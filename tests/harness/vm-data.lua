local loadstring = loadstring or load -- Lua 5.2+ only has load
local Prometheus = require('src.prometheus')
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error
local Ast = require('prometheus.ast')
local Parser = require('prometheus.parser')
local Compiler = require('prometheus.vm.compiler')
local Layout = require('prometheus.vm.layout')
local Data = require('prometheus.vm.data')
local Emit = require('prometheus.vm.emit')
local visitast = require('prometheus.visitast')

local function equal(left, right)
    if type(left) ~= type(right) then return false end
    if type(left) ~= 'table' then return left == right end
    for key, value in pairs(left) do if not equal(value, right[key]) then return false end end
    for key in pairs(right) do if left[key] == nil then return false end end
    return true
end
local values = {}
for i = 1, 40 do values[i] = tostring(i * 11) end
local source = 'local values={' .. table.concat(values, ',') .. [[}
    local names = {"alpha", "beta"}
    local flag = false
    return function(a, ...)
        flag = not flag
        return values[1], values[40], flag, a, names[2], ...
    end
]]
local proto = Compiler:compile(Parser:new({LuaVersion = 'Lua51'}):parse(source))
local LOCK_HALF = 536870912
local signatures = {}
for _, seed in ipairs({1, 4, 17, 99}) do
    math.randomseed(seed)
    local layout = Layout.new()
    -- seed 1 uses the fixed format, the others a per-build one
    local format = seed ~= 1 and Data.newFormat() or nil
    local encoded, seal = Data.encode(proto, layout, format)
    signatures[encoded] = true
    math.randomseed(seed)
    local repeatedLayout = Layout.new()
    local repeated = Data.encode(proto, repeatedLayout, seed ~= 1 and Data.newFormat() or nil)
    assert(encoded == repeated, 'same seed must reproduce the packed data')
    -- {alphabet, shared strings, one chunk function per VM function}
    local packed = assert(loadstring('return ' .. encoded))()
    local base = (format or Data.DEFAULT_FORMAT).base
    assert(type(packed[1]) == 'string' and #packed[1] == 2 * base and type(packed[2]) == 'table',
        'packed data must start with the alphabet and the shared strings')
    assert(#packed == 4 and type(packed[3]) == 'function' and type(packed[4]) == 'function',
        'one chunk per function (main + the returned closure)')
    local main = packed[3]()
    assert(type(main[1]) == 'string' and type(main[2]) == 'table' and type(main[3]) == 'table'
        and type(main[4]) == 'number' and type(main[5]) == 'number',
        'a chunk must be {data, strings, numbers, count, root}')
    assert(not main[1]:find('["\'\\]'), 'packed data must not need escaping')
    local records = Data.unlockChunk(main, packed[1], packed[2], seal, format)
    local seen, ids = {}, {}
    for _, record in ipairs(records) do
        local destination, key = record[1], record[2]
        assert(destination >= 1 and destination <= main[4] and type(key) == 'number')
        seen[destination] = seen[destination] or {}
        assert(not seen[destination][key], 'table entries must be unique')
        seen[destination][key] = true
        if ids[#ids] ~= destination then ids[#ids + 1] = destination end
    end
    local sorted = true
    for i = 2, #ids do if ids[i] < ids[i - 1] then sorted = false end end
    assert(not sorted, 'tables must be stored in random order')
    local rebuild = assert(loadstring(Data.rebuildSource(format) .. 'return rebuild'))()
    -- Any edit to a chunk must break its unpacking. Every case really changes
    -- something (the checks below fail loudly instead of skipping).
    assert(#main[1] > 40 and #main[2] > 0, 'test data must have digits and strings to tamper with')
    local function tamperedWith(index, change)
        local copy = assert(loadstring('return ' .. encoded))()
        local original = copy[index]
        local chunk = original()
        local before = chunk[1] .. table.concat(chunk[2], '\0')
        change(chunk, copy[1])
        assert(chunk[1] .. table.concat(chunk[2], '\0') ~= before, 'tamper case changed nothing')
        copy[index] = function() return chunk end
        return copy
    end
    local changes = {
        function(t, alphabet) -- one digit swapped for a different digit
            local old = t[1]:sub(11, 11)
            local new = alphabet:sub(1, 1) == old and alphabet:sub(2, 2) or alphabet:sub(1, 1)
            t[1] = t[1]:sub(1, 10) .. new .. t[1]:sub(12)
        end,
        function(t) t[1] = t[1]:sub(1, 20) .. t[1]:sub(28) end, -- digits cut out
        function(t) t[2][1] = t[2][1] .. 'x' end, -- a string edited
    }
    local tamperCases = 0
    for _, change in ipairs(changes) do
        assert(not pcall(rebuild, tamperedWith(3, change), seal), 'tampered main chunk must not unpack')
        tamperCases = tamperCases + 1
    end
    -- The closure's chunk: the main chunk still unpacks, the closure's does not.
    local function stubOf(top)
        local stub = top[1][layout.fields.children][1]
        return stub, stub[layout.fields.chunk], stub[layout.fields.seal] + LOCK_HALF
    end
    for i = 1, 2 do
        local top = rebuild(tamperedWith(4, changes[i]), seal)
        local stub, chunk, childSeal = stubOf(top)
        assert(chunk == 2, 'the closure is chunk 2')
        local mainProto = top[1]
        assert(not pcall(top[2], chunk, childSeal, stub), 'tampered closure chunk must not unpack')
        -- The whole VM stops, even if the caller catches the error: every
        -- table unpacked so far is emptied.
        assert(next(top) == nil and next(mainProto) == nil and next(stub) == nil,
            'a damaged chunk must empty the unpacked tables')
        tamperCases = tamperCases + 1
    end
    -- A wrong seal for the closure (as if its stub was edited) breaks it too.
    do
        local top = rebuild(assert(loadstring('return ' .. encoded))(), seal)
        local stub, chunk, childSeal = stubOf(top)
        assert(not pcall(top[2], chunk, childSeal + 1, stub), 'a wrong seal must not unpack')
        tamperCases = tamperCases + 1
    end
    assert(tamperCases == 6, 'every tamper case must run')
    local top = rebuild(packed, seal)
    assert(packed[3] == nil and packed[4] ~= nil, 'only the main chunk unpacks at start')
    local function check(actual, original)
        -- A stub: unpack it like the runtime does on the first call.
        if actual[layout.fields.chunk] then
            top[2](actual[layout.fields.chunk], actual[layout.fields.seal] + LOCK_HALF, actual)
            actual[layout.fields.chunk], actual[layout.fields.seal] = nil, nil
        end
        local fieldCount = 0
        for key in pairs(actual) do
            assert(type(key) == 'number', 'prototype keys must not contain fixed strings')
            fieldCount = fieldCount + 1
        end
        assert(fieldCount == 7)
        for _, name in ipairs({'constants', 'captures', 'params', 'vararg', 'maxRegister'}) do
            assert(equal(actual[layout.fields[name]], original[name]), name .. ' changed during reconstruction')
        end
        local code = actual[layout.fields.code]
        assert(#code == #original.code)
        for i, instruction in ipairs(original.code) do
            assert(equal(code[i], layout:encode(instruction)), 'instruction changed during reconstruction')
        end
        local children = actual[layout.fields.children]
        assert(#children == #original.children)
        for i, child in ipairs(original.children) do check(children[i], child) end
    end
    check(top[1], proto)
    assert(packed[4] == nil, 'an unpacked chunk must be released')
end
local distinct = 0
for _ in pairs(signatures) do distinct = distinct + 1 end
assert(distinct > 1, 'different seeds must change the packed data')

-- The decoder's text changes per build too (base, hash constants, tag codes,
-- branch order), and the fixed format still matches Data.rebuild.
assert(Data.rebuildSource() == Data.rebuild)
local decoders = {}
for seed = 1, 6 do
    math.randomseed(seed)
    decoders[Data.rebuildSource(Data.newFormat())] = true
end
local decoderCount = 0
for source in pairs(decoders) do
    decoderCount = decoderCount + 1
    assert(loadstring(source .. 'return rebuild'), 'decoder must compile')
end
assert(decoderCount == 6, 'every build should get its own decoder text')

local blankAst = Emit.ast(Compiler:compile(Parser:new({LuaVersion = 'Lua51'}):parse('return 42')))
local fixed = {code=true, constants=true, captures=true, params=true, vararg=true,
    maxRegister=true, children=true, n=true}
visitast(blankAst, function(node)
    if node.kind == 'StringExpression' then
        assert(not fixed[node.value], 'fixed VM key remains in generated AST: ' .. node.value)
    end
end)
assert(blankAst.vmData.kind == 'TableConstructorExpression')
local runtimeWrapper = Ast.TopNode(Ast.Block({Ast.ReturnStatement({blankAst.vmRuntime})}))
visitast(runtimeWrapper, function(node)
    if node.kind == 'VariableExpression' then
        assert((node.symbol and node.symbol.name or node.name) ~= 'rebuild', 'reconstruction leaked into runtime')
    end
end)

-- Count helper invocations while repeatedly executing a closure from the chunk.
math.randomseed(87123)
local emitted = Emit.source(proto)
math.randomseed(87123)
assert(emitted == Emit.source(proto), 'same seed must reproduce the VM source')
-- rebuild runs once, and each chunk is unpacked once (the main chunk at
-- start, the closure's on its first call), however often the closure runs.
local instrumented, replacements = emitted:gsub('local rebuild = function%(packed, seal%)',
    'local reconstructionCount, chunkCount = 0, 0\nlocal rebuild = function(packed, seal)\nreconstructionCount = reconstructionCount + 1')
assert(replacements == 1)
instrumented, replacements = instrumented:gsub('return tables%[root%]',
    'chunkCount = chunkCount + 1; assert(reconstructionCount == 1 and chunkCount <= 2); return tables[root]')
assert(replacements == 1)
local closure = assert(loadstring(instrumented))()
local function pack(...) return {n = select('#', ...), ...} end
for i = 1, 5 do
    local result = pack(closure(nil, 7, nil))
    assert(result[1] == 11 and result[2] == 440 and result[3] == (i % 2 == 1))
    assert(result.n == 7 and result[4] == nil and result[5] == 'beta' and result[6] == 7 and result[7] == nil)
end

for _, preset in ipairs({'Vmify', 'Medium', 'Strong'}) do
    local config = require('src.presets')[preset]
    local pipelineConfig = {LuaVersion='Lua51', Seed=17, Steps=config.Steps}
    local first = Prometheus.Pipeline:fromConfig(pipelineConfig):apply(source)
    local fn = assert(loadstring(first))()
    assert(select('#', fn(nil, 7, nil)) == 7, preset .. ' changed trailing nil results')
end
print('VM scattered data, randomized keys, and reconstruction checks passed')
