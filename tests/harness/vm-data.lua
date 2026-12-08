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
local signatures = {}
for _, seed in ipairs({1, 4, 17, 99}) do
    math.randomseed(seed)
    local layout = Layout.new()
    -- seed 1 uses the fixed format, the others a per-build one
    local format = seed ~= 1 and Data.newFormat() or nil
    local encoded, count, rootId, seal = Data.encode(proto, layout, format)
    signatures[encoded] = true
    math.randomseed(seed)
    local repeatedLayout = Layout.new()
    local repeated = Data.encode(proto, repeatedLayout, seed ~= 1 and Data.newFormat() or nil)
    assert(encoded == repeated, 'same seed must reproduce the packed data')
    -- Numbers in the data are tamper locked: check the structure after unlocking
    local packed = assert(loadstring('return ' .. encoded))()
    assert(type(packed[1]) == 'string' and type(packed[2]) == 'table' and type(packed[3]) == 'table'
        and type(packed[4]) == 'string' and #packed[4] == 2 * (format or Data.DEFAULT_FORMAT).base,
        'packed data must be {data, strings, numbers, alphabet}')
    assert(not packed[1]:find('["\'\\]'), 'packed data must not need escaping')
    local records = Data.unlock(packed, seal, format)
    local seen, ids = {}, {}
    for _, record in ipairs(records) do
        local destination, key = record[1], record[2]
        assert(destination >= 1 and destination <= count and type(key) == 'number')
        seen[destination] = seen[destination] or {}
        assert(not seen[destination][key], 'table entries must be unique')
        seen[destination][key] = true
        if ids[#ids] ~= destination then ids[#ids + 1] = destination end
    end
    local sorted = true
    for i = 2, #ids do if ids[i] < ids[i - 1] then sorted = false end end
    assert(not sorted, 'tables must be stored in random order')
    local rebuild = assert(loadstring(Data.rebuildSource(format) .. 'return rebuild'))()
    -- Any edit to the data must break reconstruction. Every case really
    -- changes something (the checks below fail loudly instead of skipping).
    assert(#packed[1] > 40 and #packed[2] > 0, 'test data must have digits and strings to tamper with')
    local tamperCases = 0
    for _, change in ipairs({
        function(t) -- one digit swapped for a different digit
            local old = t[1]:sub(11, 11)
            local new = t[4]:sub(1, 1) == old and t[4]:sub(2, 2) or t[4]:sub(1, 1)
            t[1] = t[1]:sub(1, 10) .. new .. t[1]:sub(12)
        end,
        function(t) t[1] = t[1]:sub(1, 20) .. t[1]:sub(28) end, -- digits cut out
        function(t) t[2][1] = t[2][1] .. 'x' end, -- a string edited
    }) do
        local tampered = assert(loadstring('return ' .. encoded))()
        change(tampered)
        assert(tampered[1] ~= packed[1] or tampered[2][1] ~= packed[2][1], 'tamper case changed nothing')
        assert(not pcall(rebuild, tampered, count, rootId, seal), 'tampered data must not rebuild')
        tamperCases = tamperCases + 1
    end
    assert(tamperCases == 3, 'every tamper case must run')
    local root = rebuild(packed, count, rootId, seal)
    assert(next(packed) == nil, 'reconstruction must release the packed data')
    local function check(actual, original)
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
    check(root[1], proto)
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
local instrumented, replacements = emitted:gsub('local rebuild = function%(packed, count, root, seal%)',
    'local reconstructionCount = 0\nlocal rebuild = function(packed, count, root, seal)\nreconstructionCount = reconstructionCount + 1')
assert(replacements == 1)
instrumented = instrumented:gsub('return tables%[root%]',
    'assert(reconstructionCount == 1); return tables[root]')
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
