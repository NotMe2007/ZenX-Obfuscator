-- Emit scattered data, startup reconstruction, and a generated interpreter.
local Parser = require('prometheus.parser')
local Enums = require('prometheus.enums')
local Runtime = require('prometheus.vm.runtime')
local Layout = require('prometheus.vm.layout')
local Data = require('prometheus.vm.data')
local Mutate = require('prometheus.vm.mutate')
local Source = require('prometheus.source')
local opcodes = require('prometheus.vm.opcodes')
local Ast = require('prometheus.ast')
local visitAst = require('prometheus.visitast')
local Progress = require('prometheus.progress')
local Emit = {}

-- Collect optional opcodes (such as LuaU floor division) used anywhere in the prototype tree.
local function usedOptional(proto, found)
    found = found or {}
    for _, instruction in ipairs(proto.code) do
        if instruction[1] == opcodes.IDIV then found.IDIV = true end
    end
    for _, child in ipairs(proto.children) do usedOptional(child, found) end
    return found
end

function Emit.source(proto, layout, options)
    -- A mutating build renumbers registers and fuses instruction pairs first,
    -- so the layout knows which fused instructions need a handler.
    local fused
    if not layout and options then
        if options.mutate then Mutate.shuffleRegisters(proto) end
        if options.shuffleBlocks then Mutate.shuffleBlocks(proto) end
        if options.mutate then fused = Mutate.fuse(proto) end
        -- Last: jump operands become states of the function's jump table.
        if options.shuffleBlocks then Mutate.hideJumps(proto) end
    end
    layout = layout or Layout.new(usedOptional(proto), options, fused)
    -- The data format (digit base, hash constants, tag codes) changes per build.
    local format = Data.newFormat()
    local data, seal = Data.encode(proto, layout, format)
    local initializer = string.format('rebuild(%s,%d)', data, seal)
    local source, count = Runtime.build(layout):gsub('__PROTOTYPES__', function() return initializer end)
    assert(count == 1, 'Runtime template must contain one prototype marker')
    return Data.rebuildSource(format) .. source
end

-- options: VM layout options (see vm/layout.lua), from the Vmify step settings.
function Emit.ast(proto, options)
    Progress.detail('packing VM data')
    local source = Emit.source(proto, nil, options)
    -- The runtime is plain Lua 5.1 unless the script used LuaU floor division.
    local version = usedOptional(proto).IDIV and Enums.LuaVersion.LuaU or Enums.LuaVersion.Lua51
    Progress.detail('loading the VM')
    local ast = Parser:new({LuaVersion = version}):parse(source, Source.internal('VM', source))
    -- The runtime only loops over real iterator functions
    visitAst(ast, function(node)
        if node.kind == Ast.AstKind.ForInStatement then node.nativeIteration = true end
    end)
    -- local rebuild = function(...) ... end: the startup data decoder
    ast.vmRebuild = ast.body.statements[1].expressions[1]
    assert(ast.vmRebuild and ast.vmRebuild.kind == Ast.AstKind.FunctionLiteralExpression, 'VM source must start with rebuild')
    local invocation = ast.body.statements[#ast.body.statements].args[1]
    ast.vmRuntime = invocation.base
    -- Only the large shard literal stays native. Cff protects the reconstruction call/helper.
    ast.vmData = invocation.args[1].args[1]
    -- {alphabet, shared, chunk1, ...}: mark each chunk's digit string so
    -- string steps leave it alone. The string lists are already locked with
    -- their chunk's key (data.lua), so EncryptStrings and SplitStrings skip
    -- them too (zenxVmString); ConstantArray may still move them.
    local function markStrings(list)
        assert(list.kind == Ast.AstKind.TableConstructorExpression, 'VM string list must be a table')
        for _, entry in ipairs(list.entries) do entry.value.zenxVmString = true end
    end
    markStrings(ast.vmData.entries[2].value)
    for i = 3, #ast.vmData.entries do
        local chunk = ast.vmData.entries[i].value
        assert(chunk.kind == Ast.AstKind.FunctionLiteralExpression, 'VM chunk must be a function')
        local result = chunk.body.statements[1].args[1]
        result.entries[1].value.zenxPacked = true
        markStrings(result.entries[2].value)
    end
    return ast
end

return Emit
