-- This Script is Part of the Prometheus Obfuscator by levno-710
--
-- binary.lua
--
-- This Script contains the expression handler for the Binary operations (Add, Sub, Mul, Div, etc.).

local Ast = require("prometheus.ast");

return function(self, expression, funcDepth, numReturns)
    local regs = {};
    for i = 1, numReturns do
        regs[i] = self:allocRegister();
        if i == 1 then
            -- .. copies its operands first, so only other operators read late
            local lhsReg, rhsReg;
            if expression.kind ~= Ast.AstKind.StrCatExpression and self:readsLate(expression.lhs, funcDepth) then
                rhsReg = self:compileExpression(expression.rhs, funcDepth, 1)[1];
                lhsReg = self:compileExpression(expression.lhs, funcDepth, 1)[1];
            else
                lhsReg = self:compileExpression(expression.lhs, funcDepth, 1)[1];
                rhsReg = self:compileExpression(expression.rhs, funcDepth, 1)[1];
            end

            local binaryExpr = Ast[expression.kind](self:register(lhsReg), self:register(rhsReg));
            self:addStatement(self:setRegister(regs[i], binaryExpr), {regs[i]}, {lhsReg, rhsReg}, true);
            self:freeRegister(rhsReg, false);
            self:freeRegister(lhsReg, false);
        else
            self:addStatement(self:setRegister(regs[i], Ast.NilExpression()), {regs[i]}, {}, false);
        end
    end
    return regs;
end;
