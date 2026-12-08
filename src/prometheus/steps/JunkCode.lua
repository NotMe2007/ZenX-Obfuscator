-- JunkCode step added in ZenX Obfuscator (not part of the original Prometheus)
--
-- JunkCode.lua
--
-- Adds fake code paths to every function: branches behind conditions that look
-- like they depend on a changing number but never (or always) hold, and small
-- updates of that number. The real code runs exactly as before. Run it before
-- Vmify or Cff, so the junk becomes extra VM instructions and dispatcher blocks
-- that have to be told apart from the real ones.
--
-- Safety: every inserted name is a fresh local (one per function), loop bodies
-- are skipped so hot loops stay fast, nothing is inserted after return, break
-- or continue, and functions close to the 200 local limit (counting locals in
-- nested blocks too) are left alone.

local Step = require("prometheus.step")
local Ast = require("prometheus.ast")
local Parser = require("prometheus.parser")
local Enums = require("prometheus.enums")
local Source = require("prometheus.source")
local visitast = require("prometheus.visitast")

local AstKind = Ast.AstKind

local JunkCode = Step:extend()
JunkCode.Description = "Adds fake branches and dead code paths so the real code is harder to find."
JunkCode.Name = "Junk Code"

JunkCode.SettingsDescriptor = {
	Density = {
		name = "Density",
		description = "Chance (0 to 1) of junk before each statement",
		type = "number",
		default = 0.2,
		min = 0,
		max = 1,
	},
	MaxPerBlock = {
		name = "MaxPerBlock",
		description = "Most junk pieces added to one block",
		type = "number",
		default = 2,
		min = 0,
		max = 16,
	},
}

function JunkCode:init(_) end

local MOD = 65521 -- the junk number stays a whole number in [0, MOD)
local MARK = "__zenx_junk__"

local function rand(low, high) return math.random(low, high) end

local function word()
	local letters = {}
	for i = 1, rand(4, 9) do letters[i] = string.char(rand(97, 122)) end
	return table.concat(letters)
end

-- An expression for the junk number, sometimes offset, still a whole number.
local function value()
	if rand(1, 3) == 1 then return "(" .. MARK .. " + " .. rand(1, 997) .. ")" end
	return MARK
end

-- Conditions that never hold for a whole number n (true = the negation, which
-- always holds). n*(n+1) is even; squares mod 3 are 0 or 1; squares mod 4 are
-- 0 or 1; squares mod 8 are 0, 1 or 4; n(n+1)(n+2) is a multiple of 6.
local predicates = {
	function(n) return "(" .. n .. " * " .. n .. " + " .. n .. ") % 2", "==", "1" end,
	function(n) return "(" .. n .. " * " .. n .. " + 1) % 3", "==", "0" end,
	function(n) return "(" .. n .. " * " .. n .. ") % 4", "==", tostring(rand(2, 3)) end,
	function(n)
		local never = {2, 3, 5, 6, 7}
		return "(" .. n .. " * " .. n .. ") % 8", "==", tostring(never[rand(1, #never)])
	end,
	function(n) return "(" .. n .. " * (" .. n .. " + 1) * (" .. n .. " + 2)) % 6", "~=", "0" end,
}

local function condition(holds)
	local left, op, right = predicates[rand(1, #predicates)](value())
	if holds then op = op == "==" and "~=" or "==" end
	return left .. " " .. op .. " " .. right
end

local function update()
	if rand(1, 2) == 1 then
		return MARK .. " = (" .. MARK .. " * " .. rand(2, MOD - 1) .. " + " .. rand(0, MOD - 1) .. ") % " .. MOD
	end
	return MARK .. " = (" .. MARK .. " + " .. rand(1, MOD - 1) .. ") % " .. MOD
end

-- Code that never runs. It can look like anything.
local fakes = {
	function() return MARK .. " = " .. MARK .. " .. \"" .. word() .. "\"" end,
	function() return MARK .. " = #\"" .. word() .. "\" * " .. rand(2, 99) end,
	function() return "for _ = 1, " .. rand(2, 40) .. " do " .. update() .. " end" end,
	function() return "while " .. MARK .. " > " .. rand(100, 999) .. " do " .. MARK .. " = " .. MARK .. " - " .. rand(1, 99) .. " end" end,
	function() return MARK .. " = { " .. MARK .. ", \"" .. word() .. "\", " .. rand(0, 9999) .. " }" end,
	function() return MARK .. " = not " .. MARK end,
	update,
}

local function fake()
	local lines = {}
	for i = 1, rand(1, 3) do lines[i] = fakes[rand(1, #fakes)]() end
	return table.concat(lines, "\n")
end

local function junk()
	local kind = rand(1, 4)
	if kind == 1 then
		return update()
	elseif kind == 2 then
		return "if " .. condition(true) .. " then\n" .. update() .. "\nelse\n" .. fake() .. "\nend"
	elseif kind == 3 then
		return "if " .. condition(false) .. " then\n" .. fake() .. "\nelseif " .. condition(false)
			.. " then\n" .. fake() .. "\nend"
	end
	return "if " .. condition(false) .. " then\n" .. fake() .. "\nend"
end

local parser = Parser:new({LuaVersion = Enums.LuaVersion.Lua51})
local span = Source.generated("JunkCode")

-- Parse a junk snippet and point its MARK references at the function's local.
local function statements(code, symbol)
	local ast = parser:parse(code, Source.internal("JunkCode", code))
	visitast(ast, nil, function(node)
		if node.kind == AstKind.GlobalVariableExpression and node.name == MARK then
			return Source.inherit(Ast.VariableExpression(symbol), node)
		elseif node.kind == AstKind.AssignmentGlobalVariable and node.name == MARK then
			return Source.inherit(Ast.AssignmentVariable(symbol), node)
		end
	end)
	return ast.body.statements
end

local terminal = {
	[AstKind.ReturnStatement] = true,
	[AstKind.BreakStatement] = true,
	[AstKind.ContinueStatement] = true,
}

-- Lua 5.1 keeps one constant per value in a function, and 0 == -0, so a junk
-- 0 in the same function would turn the script's own -0 into +0.
local function hasNegativeZero(body)
	local found = false
	visitast(Ast.TopNode(body), function(node)
		if node.kind == AstKind.NumberExpression and node.value == 0 and 1 / node.value < 0 then
			found = true
		end
	end)
	return found
end

-- Lua 5.1, 5.4 and Luau allow 200 live locals in one function. Junk adds at
-- most JUNK_LOCALS more where it lands: the junk number, plus a fake numeric
-- for loop (index, limit, step and the loop variable).
local LOCAL_LIMIT = 200
local JUNK_LOCALS = 5
local MARGIN = 5 -- room for the vararg "arg" local and expression temporaries

-- The most locals live at the same time anywhere in a function body,
-- counting nested if/do/while/repeat/for blocks (not nested functions) and the
-- hidden locals of for loops.
local function peakLocals(block, live)
	local peak = live
	local function nested(body, extra)
		local inner = peakLocals(body, live + extra)
		if inner > peak then peak = inner end
	end
	for _, statement in ipairs(block.statements) do
		local kind = statement.kind
		if kind == AstKind.LocalVariableDeclaration then
			live = live + #statement.symbols
		elseif kind == AstKind.LocalFunctionDeclaration then
			live = live + 1
		end
		if live > peak then peak = live end
		if kind == AstKind.IfStatement then
			nested(statement.body, 0)
			for _, branch in ipairs(statement.elseifs) do nested(branch.body, 0) end
			if statement.elsebody then nested(statement.elsebody, 0) end
		elseif kind == AstKind.DoStatement or kind == AstKind.WhileStatement or kind == AstKind.RepeatStatement then
			nested(statement.body, 0)
		elseif kind == AstKind.ForStatement then
			nested(statement.body, 4)
		elseif kind == AstKind.ForInStatement then
			nested(statement.body, 4 + #statement.symbols)
		end
	end
	return peak
end

local function tooManyLocals(body, args)
	return peakLocals(body, args and #args or 0) + JUNK_LOCALS + MARGIN > LOCAL_LIMIT
end

function JunkCode:apply(ast)
	if self.Density <= 0 or self.MaxPerBlock <= 0 then return ast end
	local density, maxPerBlock = self.Density, self.MaxPerBlock

	-- Add junk to one block of a function and to its if/do blocks. Loops and
	-- nested functions are skipped here (functions get their own pass).
	local total = 0
	local function fill(block, symbol)
		local added = 0
		local result = {}
		local original = block.statements
		for i, statement in ipairs(original) do
			if added < maxPerBlock and math.random() < density then
				for _, item in ipairs(statements(junk(), symbol)) do
					result[#result + 1] = Source.fill(item, span)
				end
				added = added + 1
			end
			result[#result + 1] = statement
			if statement.kind == AstKind.IfStatement then
				fill(statement.body, symbol)
				for _, branch in ipairs(statement.elseifs) do fill(branch.body, symbol) end
				if statement.elsebody then fill(statement.elsebody, symbol) end
			elseif statement.kind == AstKind.DoStatement then
				fill(statement.body, symbol)
			end
		end
		local last = original[#original]
		if #original == 0 or not terminal[last.kind] then
			if added < maxPerBlock and math.random() < density then
				for _, item in ipairs(statements(junk(), symbol)) do
					result[#result + 1] = Source.fill(item, span)
				end
				added = added + 1
			end
		end
		block.statements = result
		total = total + added
	end

	local function process(body, args)
		if not body or body.kind ~= AstKind.Block then return end
		if tooManyLocals(body, args) or hasNegativeZero(body) then return end
		local symbol = Ast.LocalSymbol("zenx_junk")
		total = 0
		fill(body, symbol)
		if total > 0 then
			table.insert(body.statements, 1, Source.fill(Ast.LocalVariableDeclaration({symbol},
				{Ast.NumberExpression(rand(0, MOD - 1))}), span))
		end
	end

	-- Collect the function bodies first, then change them.
	local bodies = {{ast.body, nil}}
	visitast(ast, function(node)
		local kind = node.kind
		if kind == AstKind.FunctionDeclaration or kind == AstKind.LocalFunctionDeclaration
			or kind == AstKind.FunctionLiteralExpression then
			bodies[#bodies + 1] = {node.body, node.args}
		end
	end)
	for _, entry in ipairs(bodies) do process(entry[1], entry[2]) end
	return ast
end

return JunkCode
