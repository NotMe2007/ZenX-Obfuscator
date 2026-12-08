-- This Script is Part of the ZenX Obfuscator (based on Prometheus by Elias Oelschner)
--
-- generaliter.lua
--
-- LuaU "generalized iteration" lets scripts write `for k, v in someTable do`.
-- Luau handles that natively, but the Vmify and Cff steps turn for-in loops into
-- explicit iterator calls, which would call the table and crash. This pass wraps
-- the loop values in a small helper that does what Luau does (__iter metamethod,
-- __call metamethod, plain tables) before those steps compile the loops.

local Ast = require("prometheus.ast");
local Parser = require("prometheus.parser");
local Enums = require("prometheus.enums");
local Source = require("prometheus.source");
local visitAst = require("prometheus.visitast");
local analyzeBindings = require("prometheus.bindinganalysis");

local AstKind = Ast.AstKind;

local HELPER = [[
local function iterate(f, s, c)
	if type(f) == "function" then
		return f, s, c
	end
	local mt = getmetatable(f)
	if type(mt) == "table" then
		local iter = rawget(mt, "__iter")
		if iter ~= nil then
			return iter(f)
		end
		if rawget(mt, "__call") ~= nil then
			return f, s, c
		end
	end
	if type(f) == "table" then
		return next, f, nil
	end
	return f, s, c
end
]];

-- Loops that already start with a real iterator function need no help
local ITERATOR_FACTORIES = {pairs = true, ipairs = true};

local function needsHelper(node)
	if node.nativeIteration or node.generalIterationWrapped then
		return false;
	end
	local first = node.expressions[1];
	if not first then
		return false;
	end
	if first.kind == AstKind.FunctionLiteralExpression then
		return false;
	end
	if first.kind == AstKind.GlobalVariableExpression and first.name == "next" then
		return false;
	end
	if first.kind == AstKind.FunctionCallExpression and first.base.kind == AstKind.GlobalVariableExpression
		and ITERATOR_FACTORIES[first.base.name] and not first.isParenthesizedExpression then
		return false;
	end
	return true;
end

return function(ast, pipeline)
	if not pipeline or pipeline.LuaVersion ~= Enums.LuaVersion.LuaU then
		return;
	end

	local loops = {};
	visitAst(ast, function(node)
		if node.kind == AstKind.ForInStatement and needsHelper(node) then
			loops[#loops + 1] = node;
		end
	end);
	if #loops == 0 then
		return;
	end

	local helperAst = Parser:new({LuaVersion = Enums.LuaVersion.LuaU}):parse(HELPER, Source.internal("GeneralizedIteration", HELPER));
	local declaration = helperAst.body.statements[1];
	table.insert(ast.body.statements, 1, declaration);

	for _, loop in ipairs(loops) do
		local call = Ast.FunctionCallExpression(Ast.VariableExpression(declaration.symbol), loop.expressions);
		call.sourceSpan = loop.expressions[1].sourceSpan;
		loop.expressions = {call};
		loop.generalIterationWrapped = true;
	end

	Source.fill(ast, Source.generated("GeneralizedIteration"));
	analyzeBindings(ast);
end
