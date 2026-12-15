-- This Script is Part of the Prometheus Obfuscator by levno-710
--
-- compound.lua
--
-- This Script contains the statement handler for the Compound statements (compound add, sub, mul, etc.)
--
-- `x op= e` reads the old x like Luau does: a local of this function is read
-- when the operation runs (after e), while fields, globals, upvalues and any
-- target of ..= are read before e. So `x += x` doubles x, and in
-- `t.v += f()` a change f makes to t.v is overwritten.

local Ast = require("prometheus.ast");
local AstKind = Ast.AstKind;

local compoundConstructors = {
    [AstKind.CompoundAddStatement] = Ast.CompoundAddStatement,
    [AstKind.CompoundSubStatement] = Ast.CompoundSubStatement,
    [AstKind.CompoundMulStatement] = Ast.CompoundMulStatement,
    [AstKind.CompoundDivStatement] = Ast.CompoundDivStatement,
    [AstKind.CompoundModStatement] = Ast.CompoundModStatement,
    [AstKind.CompoundFloorDivStatement] = Ast.CompoundFloorDivStatement,
    [AstKind.CompoundPowStatement] = Ast.CompoundPowStatement,
    [AstKind.CompoundConcatStatement] = Ast.CompoundConcatStatement,
};

local binaryConstructors = {
    [AstKind.CompoundAddStatement] = Ast.AddExpression,
    [AstKind.CompoundSubStatement] = Ast.SubExpression,
    [AstKind.CompoundMulStatement] = Ast.MulExpression,
    [AstKind.CompoundDivStatement] = Ast.DivExpression,
    [AstKind.CompoundModStatement] = Ast.ModExpression,
    [AstKind.CompoundFloorDivStatement] = Ast.FloorDivExpression,
    [AstKind.CompoundPowStatement] = Ast.PowExpression,
    [AstKind.CompoundConcatStatement] = Ast.StrCatExpression,
};

-- Writes valueReg into a variable target. With a compound constructor the
-- write is `target op= value`, otherwise `target = value`.
local function writeVariable(self, target, funcDepth, valueReg, constructor)
    if target.kind == AstKind.AssignmentGlobalVariable then
        local tmpReg = self:allocRegister(false);
        self:addStatement(self:setRegister(tmpReg, Ast.StringExpression(target.name)), {tmpReg}, {}, false);
        local assignTarget = Ast.AssignmentIndexing(self:env(), self:register(tmpReg));
        local statement = constructor and constructor(assignTarget, self:register(valueReg))
            or Ast.AssignmentStatement({assignTarget}, {self:register(valueReg)});
        self:addStatement(statement, {}, {tmpReg, valueReg}, true);
        self:freeRegister(tmpReg, false);
    elseif self.scopeFunctionDepths[target.scope] == funcDepth then
        local reg = self:getVarRegister(target.scope, target.id, funcDepth);
        if self:isUpvalue(target.scope, target.id) then
            self:addStatement(self:setUpvalueMember(self:register(reg), self:register(valueReg), constructor), {}, {reg, valueReg}, true);
        else
            self:addStatement(self:setRegister(reg, self:register(valueReg), constructor), {reg}, {reg, valueReg}, false);
        end
    else
        local upvalId = self:getUpvalueId(target.scope, target.id);
        self:addStatement(self:setUpvalueMember(Ast.IndexExpression(Ast.VariableExpression(self.currentUpvaluesVar), Ast.NumberExpression(upvalId)), self:register(valueReg), constructor), {}, {valueReg}, true);
    end
end

return function(self, statement, funcDepth)
    local target = statement.lhs;
    local isIndexing = target.kind == AstKind.AssignmentIndexing;
    local ownLocal = not isIndexing and target.kind ~= AstKind.AssignmentGlobalVariable
        and self.scopeFunctionDepths[target.scope] == funcDepth;

    if ownLocal and statement.kind ~= AstKind.CompoundConcatStatement then
        local valueReg = self:compileExpression(statement.rhs, funcDepth, 1)[1];
        writeVariable(self, target, funcDepth, valueReg, compoundConstructors[statement.kind]);
        self:freeRegister(valueReg, false);
        return;
    end

    -- Read the old value first, then the right side, then write old op value
    local baseReg, indexReg;
    local oldReg = self:allocRegister(false);
    if isIndexing then
        if self:readsLate(target.base, funcDepth) then
            indexReg = self:compileExpression(target.index, funcDepth, 1)[1];
            baseReg = self:compileExpression(target.base, funcDepth, 1)[1];
        else
            baseReg = self:compileExpression(target.base, funcDepth, 1)[1];
            indexReg = self:compileExpression(target.index, funcDepth, 1)[1];
        end
        self:addStatement(self:setRegister(oldReg, Ast.IndexExpression(self:register(baseReg), self:register(indexReg))), {oldReg}, {baseReg, indexReg}, true);
    else
        -- the same variable as an expression (keeps its symbol, scope and id)
        local read = {};
        for key, value in pairs(target) do read[key] = value end
        read.kind = target.kind == AstKind.AssignmentGlobalVariable and AstKind.GlobalVariableExpression
            or AstKind.VariableExpression;
        local readReg = self:compileExpression(read, funcDepth, 1)[1];
        self:addStatement(self:setRegister(oldReg, self:register(readReg)), {oldReg}, {readReg}, false);
        self:freeRegister(readReg, false);
    end

    local valueReg = self:compileExpression(statement.rhs, funcDepth, 1)[1];
    local resultReg = self:allocRegister(false);
    local operation = binaryConstructors[statement.kind](self:register(oldReg), self:register(valueReg));
    self:addStatement(self:setRegister(resultReg, operation), {resultReg}, {oldReg, valueReg}, true);
    self:freeRegister(oldReg, false);
    self:freeRegister(valueReg, false);

    if isIndexing then
        -- the store uses locals of this function as they are now: in
        -- t[k] //= f() where f changes t or k, the new t[k] is written
        if self:readsLate(target.base, funcDepth) then
            self:freeRegister(baseReg, false);
            baseReg = self:compileExpression(target.base, funcDepth, 1)[1];
        end
        if self:readsLate(target.index, funcDepth) then
            self:freeRegister(indexReg, false);
            indexReg = self:compileExpression(target.index, funcDepth, 1)[1];
        end
        self:addStatement(Ast.AssignmentStatement({Ast.AssignmentIndexing(self:register(baseReg), self:register(indexReg))}, {self:register(resultReg)}), {}, {baseReg, indexReg, resultReg}, true);
        self:freeRegister(baseReg, false);
        self:freeRegister(indexReg, false);
    else
        writeVariable(self, target, funcDepth, resultReg, nil);
    end
    self:freeRegister(resultReg, false);
end;
