-- Compile Lua AST into register instructions and a generated Lua interpreter.
local Step = require('prometheus.step')
local Compiler = require('prometheus.vm.compiler')
local Emit = require('prometheus.vm.emit')
local generalIteration = require('prometheus.generaliter')
local Progress = require('prometheus.progress')

local Vmify = Step:extend()
Vmify.Name = 'Vmify'
Vmify.Description = 'Compiles functions into register instructions executed by a generated Lua VM.'
Vmify.SettingsDescriptor = {
    -- Up to this many opcode numbers per instruction type, each with its own
    -- operand order, picked at random per instruction. 1 turns it off.
    Aliases = {type = "number", default = 3, min = 1, max = 4},
    -- Extra handlers that look real but are never used.
    Decoys = {type = "number", default = 12, min = 0, max = 64},
    -- Mix each opcode with its position, so the same instruction is stored
    -- as a different number every time it appears.
    MaskOpcodes = {type = "boolean", default = true},
    -- A new VM every build: each handler written one of several equal ways,
    -- a random dispatch tree, registers renumbered per function and a random
    -- set of fused instructions (two common instructions in one handler).
    Mutate = {type = "boolean", default = true},
    -- Light control flow flattening inside the VM: each function's blocks in
    -- a random order, every block ending in a jump, jumps through a table.
    ShuffleBlocks = {type = "boolean", default = true},
}

function Vmify:init() end

function Vmify:apply(ast, pipeline)
    generalIteration(ast, pipeline)
    Progress.detail('compiling to VM code')
    return Emit.ast(Compiler:compile(ast), {
        aliases = self.Aliases, decoys = self.Decoys, mask = self.MaskOpcodes, mutate = self.Mutate,
        shuffleBlocks = self.ShuffleBlocks,
    })
end

return Vmify
