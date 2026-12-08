-- This Script is Part of the Prometheus Obfuscator by levno-710
--
-- NumbersToExpressions.lua
--
-- This Script provides an Obfuscation Step, that converts Number Literals to expressions.
-- This step can now also convert numbers to different representations!
-- Supported representations: hex, binary, scientific, normal. Please note that binary is only supported in Lua 5.2 and above.

local unpack = unpack or table.unpack

local Step = require("prometheus.step")
local Ast = require("prometheus.ast")
local visitast = require("prometheus.visitast")
local util = require("prometheus.util")
local logger = require("logger")
local Source = require("prometheus.source")
local AstKind = Ast.AstKind

local NumbersToExpressions = Step:extend()

local log10 = math.log10 or function(x) return math.log(x, 10) end
NumbersToExpressions.Description = "This Step Converts number Literals to Expressions"
NumbersToExpressions.Name = "Numbers To Expressions"

NumbersToExpressions.SettingsDescriptor = {
	-- Leave the numbers in the VM's data table alone (ZenX). They are already
	-- scrambled by the tamper lock, and rewriting them as math about doubles
	-- the file size for almost no extra protection.
	SkipVmData = {
		type = "boolean",
		default = false,
	},

	Threshold = {
		type = "number",
		default = 1,
		min = 0,
		max = 1,
	},

	InternalThreshold = {
		type = "number",
		default = 0.2,
		min = 0,
		max = 0.8,
	},

	NumberRepresentationMutation = {
		type = "boolean",
		default = false,
		aliases = { "NumberRepresentationMutaton" },
	},

	AllowedNumberRepresentations = {
		type = "table",
		default = {"hex", "scientific", "normal"},
		values = {"hex", "binary", "scientific", "normal"},
	},
}

local function generateModuloExpression(n)
	local rhs = n + math.random(1, 2^24)
	local multiplier = math.random(1, 2^8)
	local lhs = n + (multiplier * rhs)
	return lhs, rhs
end

-- Scripts run with double precision numbers. A Lua 5.3+ host does exact 64-bit
-- integer math and prints every digit, so the checks below would accept numbers
-- the script cannot represent or that print differently than on Lua 5.1 (this
-- broke output made in the web page, which runs Lua 5.4). Stay below 14 digits.
local MAX_EXACT = 70368744177664 -- 2^46
local function exact(...)
	for i = 1, select("#", ...) do
		local value = select(i, ...)
		if value ~= value or value >= MAX_EXACT or value <= -MAX_EXACT then
			return false
		end
	end
	return true
end

local function contains(table, value)
	for _, v in ipairs(table) do
		if v == value then
			return true
		end
	end
	return false
end

-- Every literal is written with enough digits to read back exactly (see the
-- unparser), so each check below runs the same double math the script will
-- run, and must give back exactly val. (Comparing 14-digit tostring() text
-- hid errors in the last digits of decimals.)
function NumbersToExpressions:init(_)
	self.ExpressionGenerators = {
		function(val, depth) -- Addition
			local val2 = math.random(-2 ^ 20, 2 ^ 20)
			local diff = val - val2
			if not exact(val, diff) or val2 + diff ~= val then
				return false
			end
			return Ast.AddExpression(
				self:CreateNumberExpression(val2, depth),
				self:CreateNumberExpression(diff, depth),
				false
			)
		end,

		function(val, depth) -- Subtraction
			local val2 = math.random(-2 ^ 20, 2 ^ 20)
			local diff = val + val2
			if not exact(val, diff) or diff - val2 ~= val then
				return false
			end
			return Ast.SubExpression(
				self:CreateNumberExpression(diff, depth),
				self:CreateNumberExpression(val2, depth),
				false
			)
		end,

		function(val, depth) -- Modulo
			-- Whole numbers only: % on decimals rounds differently on Lua 5.1,
			-- Lua 5.4 and Luau.
			if val ~= math.floor(val) then
				return false
			end
			local lhs, rhs = generateModuloExpression(val)
			-- rhs is 0 when val is minus the random offset: x % 0 errors on Lua 5.3+.
			if rhs == 0 or not exact(val, lhs, rhs) or lhs % rhs ~= val then
				return false
			end
			return Ast.ModExpression(
				self:CreateNumberExpression(lhs, depth),
				self:CreateNumberExpression(rhs, depth),
				false
			)
		end,
	}
end

function NumbersToExpressions:CreateNumberExpression(val, depth)
	-- Non-finite values have no safe integer or scientific representation.
	if val ~= val or val == math.huge or val == -math.huge then
		return Ast.NumberExpression(val)
	end

	if depth > 0 and math.random() >= self.InternalThreshold or depth > 15 then
		local format = self.AllowedNumberRepresentations[math.random(1, #self.AllowedNumberRepresentations)]
		if not self.NumberRepresentationMutation then
			return Ast.NumberExpression(val)
		end

		if format == "hex" then
			if val ~= math.floor(val) or val < 0 then
				return Ast.NumberExpression(val)
			end
			local ok, hexStr = pcall(string.format, "0x%X", val)
			-- Integer formatting can overflow or reject values outside its range.
			if not ok or tonumber(hexStr) ~= val then
				return Ast.NumberExpression(val)
			end
			local result = ""
			for i = 1, #hexStr do
				local c = hexStr:sub(i, i)
				if math.random() > 0.5 then
					result = result .. c:upper()
				else
					result = result .. c:lower()
				end
			end
			return Ast.NumberExpression(result)
		end

		if format == "binary" then
			if val ~= math.floor(val) or val < 0 then
				return Ast.NumberExpression(val)
			end
			local binary = ""
			local n = val
			if n == 0 then
				binary = "0"
			else
				while n > 0 do
					binary = (n % 2) .. binary
					n = math.floor(n / 2)
				end
			end
			return Ast.NumberExpression("0b" .. binary)
		end

		if format == "scientific" then
			-- 3e0 is a float on Lua 5.3+, so a whole number would print as 3.0
			-- there. Only write decimals this way.
			if val == 0 or val == math.floor(val) then
				return Ast.NumberExpression(val)
			end

			-- math.log10 is gone in Lua 5.3+ (like the web page's Lua 5.4).
			-- A slightly-off log is fine: the readback check below catches it.
			local exp = math.floor(log10(math.abs(val)))
			local mantissa = val / (10 ^ exp)
			local scientific = string.format("%.15ge%d", mantissa, exp)
			-- The mantissa division can round, only use it when it reads back exactly
			if tonumber(scientific) ~= val then
				return Ast.NumberExpression(val)
			end
			return Ast.NumberExpression(scientific)
		end

		if format == "normal" then
			return Ast.NumberExpression(val)
		end
	end

	local generators = util.shuffle({ unpack(self.ExpressionGenerators) })
	for _, generator in ipairs(generators) do
		local node = generator(val, depth + 1)
		if node then
			return node
		end
	end
	return Ast.NumberExpression(val)
end

function NumbersToExpressions:apply(ast)
	if contains(self.AllowedNumberRepresentations, "binary") then
		logger:warn("Warning: Binary representation is only supported in Lua 5.2 and above!")
	end

	local skip = self.SkipVmData and ast.vmData
	visitast(ast, skip and function(node)
		if node == skip then return node, true end
	end or nil, function(node, _)
		-- Zero stays a literal: math that gives 0 always gives +0, which would
		-- turn -0 into +0 (1/-0 is -inf, 1/0 is inf).
		if node.kind == AstKind.NumberExpression and node.value ~= 0 then
			if math.random() <= self.Threshold then
				return Source.inherit(self:CreateNumberExpression(node.value, 0), node)
			end
		end
	end)
end

return NumbersToExpressions
