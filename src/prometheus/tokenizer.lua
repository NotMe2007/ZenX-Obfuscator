-- This Script is Part of the Prometheus Obfuscator by levno-710
--
-- tokenizer.lua
-- Overview:
-- This Script provides a class for lexical Analysis of lua code.
-- This Tokenizer is Capable of tokenizing LuaU and Lua5.1
local Enums = require("prometheus.enums");
local util = require("prometheus.util");
local logger = require("logger");
local Progress = require("prometheus.progress");
local config = require("config");

local LuaVersion = Enums.LuaVersion;
local lookupify = util.lookupify;
local unlookupify = util.unlookupify;
local escape = util.escape;
local chararray = util.chararray;
local keys = util.keys;

-- Anchored patterns for a run of characters that a quoted string copies as is
-- (anything but its own quote, a backslash or a line break)
local PLAIN_STRING_RUN = {
	['"'] = '^[^"\\\n]+',
	["'"] = "^[^'\\\n]+",
};

local Tokenizer = {};

Tokenizer.EOF_CHAR = "<EOF>";
Tokenizer.WHITESPACE_CHARS = lookupify{
	" ", "\t", "\n", "\r",
}

Tokenizer.ANNOTATION_CHARS = lookupify(chararray("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"))
Tokenizer.ANNOTATION_START_CHARS = lookupify(chararray("!@"))

Tokenizer.Conventions = Enums.Conventions;

Tokenizer.TokenKind = {
	Eof = "Eof",
	Keyword = "Keyword",
	Symbol = "Symbol",
	Ident = "Identifier",
	Number = "Number",
	String = "String",
	InterpString = "InterpString",
}

Tokenizer.EOF_TOKEN = {
	kind = Tokenizer.TokenKind.Eof,
	value = "<EOF>",
	startPos = -1,
	endPos = -1,
	source = "<EOF>",
}

local function token(self, startPos, kind, value)
	local line, linePos = self:getPosition(startPos);
	local endLine, endLinePos = self:getPosition(self.index);
	local annotations = self.annotations
	self.annotations = {};
	return {
		kind = kind,
		value = value,
		startPos = startPos,
		endPos = self.index,
		source = self.source:sub(startPos + 1, self.index),
		line = line,
		linePos = linePos,
		endLine = endLine,
		endLinePos = endLinePos,
		annotations = annotations,
	}
end

local function generateError(self, message)
	local line, linePos = self:getPosition(self.index);
	return "Lexing Error at Position " .. tostring(line) .. ":" .. tostring(linePos) .. ", " .. message;
end

local function generateWarning(token, message)
	return "Warning at Position " .. tostring(token.line) .. ":" .. tostring(token.linePos) .. ", " .. message;
end

function Tokenizer:getPosition(i)
	if not self.positionLines[i] then i = self.length end
	return self.positionLines[i] or 1, self.positionColumns[i] or 1
end

--// Prepare byte-coordinate positions for every offset from 0 through length.
function Tokenizer:prepareGetPosition()
	-- Dense numeric arrays avoid allocating a separate table for every byte.
	local positionLines, positionColumns = {[0] = 1}, {[0] = 1}
	local line, column = 1, 1
	local previousNewline

	for offset = 1, self.length do
		local character = self.source:sub(offset, offset)
		if character == "\r" or character == "\n" then
			local paired = util.isNewlinePair(previousNewline, character)
			if not paired then line = line + 1 end
			column = 1
			-- Consume CRLF/LFCR as a pair; its second byte cannot also
			-- start a pair with the following newline.
			previousNewline = not paired and character or nil
		else
			column = column + 1
			previousNewline = nil
		end
		positionLines[offset], positionColumns[offset] = line, column
	end

	self.positionLines, self.positionColumns = positionLines, positionColumns
end

-- Constructor for Tokenizer
function Tokenizer:new(settings)
	local luaVersion = (settings and (settings.luaVersion or settings.LuaVersion)) or LuaVersion.LuaU;
	local conventions = Tokenizer.Conventions[luaVersion];

	if(conventions == nil) then
		logger:error("The Lua Version \"" .. luaVersion .. "\" is not recognized by the Tokenizer! Please use one of the following: \"" .. table.concat(keys(Tokenizer.Conventions), "\",\"") .. "\"");
	end

	local tokenizer = {
		index = 0, -- Index where the current char is read
		length = 0,
		source = "", -- Source to Tokenize
		luaVersion = luaVersion, -- LuaVersion to be used while Tokenizing
		allowInternalIdentifiers = settings and settings.AllowInternalIdentifiers == true,
		conventions = conventions;

		NumberChars = conventions.NumberChars,
		NumberCharsLookup = lookupify(conventions.NumberChars),
		Keywords = conventions.Keywords,
		KeywordsLookup = lookupify(conventions.Keywords),
		ContextualKeywordsLookup = lookupify(conventions.ContextualKeywords or {}),
		BinaryNumberChars = conventions.BinaryNumberChars,
		BinaryNumberCharsLookup = lookupify(conventions.BinaryNumberChars);
		BinaryNums = conventions.BinaryNums,
		HexadecimalNums = conventions.HexadecimalNums,
		HexNumberChars = conventions.HexNumberChars,
		HexNumberCharsLookup = lookupify(conventions.HexNumberChars),
		DecimalExponent = conventions.DecimalExponent,
		DecimalSeperators = conventions.DecimalSeperators,
		IdentChars = conventions.IdentChars,
		IdentCharsLookup = lookupify(conventions.IdentChars),

		EscapeSequences = conventions.EscapeSequences,
		NumericalEscapes = conventions.NumericalEscapes,
		EscapeZIgnoreNextWhitespace = conventions.EscapeZIgnoreNextWhitespace,
		HexEscapes = conventions.HexEscapes,
		UnicodeEscapes = conventions.UnicodeEscapes,

		SymbolChars = conventions.SymbolChars,
		SymbolCharsLookup = lookupify(conventions.SymbolChars),
		MaxSymbolLength = conventions.MaxSymbolLength,
		Symbols = conventions.Symbols,
		SymbolsLookup = lookupify(conventions.Symbols),

		StringStartLookup = lookupify({"\"", "\'"}),
		annotations = {},
		positionLines = {[0] = 1},
		positionColumns = {[0] = 1},
	};

	setmetatable(tokenizer, self);
	self.__index = self;

	return tokenizer;
end

-- Reset State of Tokenizer to Tokenize another File
function Tokenizer:reset()
	self.index = 0;
	self.length = 0;
	self.source = "";
	self.annotations = {};
	self.positionLines = {[0] = 1};
	self.positionColumns = {[0] = 1};
end

-- Append String to this Tokenizer
function Tokenizer:append(code)
	self.source = self.source .. code
	self.length = self.length + code:len();
	self:prepareGetPosition();
end

-- Function to peek the n'th char in the source of the tokenizer
local function peek(self, n)
	n = n or 0;
	local i = self.index + n + 1;
	if i > self.length then
		return Tokenizer.EOF_CHAR
	end
	return self.source:sub(i, i);
end

-- Function to get the next char in the source
local function get(self)
	local i = self.index + 1;
	if i > self.length then
		logger:error(generateError(self, "Unexpected end of Input"));
	end
	self.index = self.index + 1;
	return self.source:sub(i, i);
end

-- The same as get except it throws an Error if the char is not contained in charOrLookup
local function expect(self, charOrLookup)
	if(type(charOrLookup) == "string") then
		charOrLookup = {[charOrLookup] = true};
	end

	local char = peek(self);
	if charOrLookup[char] ~= true then
		local etb = unlookupify(charOrLookup);
		for i, v in ipairs(etb) do
			etb[i] = escape(v);
		end
		local errorMessage = "Unexpected char \"" .. escape(char) .. "\"! Expected one of \"" .. table.concat(etb, "\",\"") .. "\"";
		logger:error(generateError(self, errorMessage));
	end

	self.index = self.index + 1;
	return char;
end

-- Returns wether the n'th char is in the lookup
local function is(self, charOrLookup, n)
	local char = peek(self, n);
	if(type(charOrLookup) == "string") then
		return char == charOrLookup;
	end
	return charOrLookup[char];
end

function Tokenizer:parseAnnotation()
	if is(self, Tokenizer.ANNOTATION_START_CHARS) then
		self.index = self.index + 1;
		local source, length = {}, 0;
		while(is(self, Tokenizer.ANNOTATION_CHARS)) do
			source[length + 1] = get(self)
			length = #source
		end
		if length > 0 then
			self.annotations[string.lower(table.concat(source))] = true;
		end
		return nil;
	end
	return get(self);
end

-- skip one or 0 Comments and return wether one was found
function Tokenizer:skipComment()
	if(is(self, "-", 0) and is(self, "-", 1)) then
		self.index = self.index + 2;
		if(is(self, "[")) then
			self.index = self.index + 1;
			local eqCount = 0;
			while(is(self, "=")) do
				self.index = self.index + 1;
				eqCount = eqCount + 1;
			end
			if(is(self, "[")) then
				-- Multiline Comment
				-- Get all Chars to Closing bracket but also consider that the count of equal signs must be the same
				while true do
					if(self:parseAnnotation() == ']') then
						local eqCount2 = 0;
						while(is(self, "=")) do
							self.index = self.index + 1;
							eqCount2 = eqCount2 + 1;
						end
						if(is(self, "]")) then
							if(eqCount2 == eqCount) then
								self.index = self.index + 1;
								return true
							end
						end
					end
				end
			end
		end
		-- Single Line Comment
		-- Get all Chars to next Newline
		while(self.index < self.length and self:parseAnnotation() ~= "\n") do end
		return true;
	end
	return false;
end

-- skip All Whitespace and Comments to next Token
function Tokenizer:skipWhitespaceAndComments()
	while self:skipComment() do end
	while is(self, Tokenizer.WHITESPACE_CHARS) do
		self.index = self.index + 1;
		while self:skipComment() do end
	end
end

local function int(self, chars, seperators)
	local buffer = {};
	while true do
		if (is(self, chars)) then
			buffer[#buffer + 1] = get(self)
		elseif (is(self, seperators)) then
			self.index = self.index + 1;
		else
			break
		end
	end
	return table.concat(buffer);
end

-- The value of a 0x / 0b literal like Luau reads it: the exact number rounded
-- once to a double, and 2^64 for anything that does not fit in 64 bits.
-- tonumber(s, 16) wraps around past 2^63 on Lua 5.3+ and can round twice.
local HEX_BITS = {}
for i = 0, 15 do
	local bits = ""
	for b = 3, 0, -1 do bits = bits .. (math.floor(i / 2 ^ b) % 2 == 1 and "1" or "0") end
	HEX_BITS[string.format("%x", i)] = bits
end
local function radixValue(digits, base)
	local bits = base == 2 and digits or (digits:lower():gsub(".", HEX_BITS))
	bits = bits:gsub("^0+", "")
	if #bits <= 53 then
		return tonumber(digits, base) or 0
	end
	if #bits > 64 then
		return 2 ^ 64
	end
	-- round to nearest, ties to even, on the 53 bits a double keeps
	local mantissa = tonumber(bits:sub(1, 53), 2)
	local guard = bits:sub(54, 54) == "1"
	local sticky = bits:find("1", 55, true) ~= nil
	if guard and (sticky or mantissa % 2 == 1) then
		mantissa = mantissa + 1
	end
	return mantissa * 2.0 ^ (#bits - 53)
end

-- Lex the next token as a Number
function Tokenizer:number()
	local startPos = self.index;
	local source = expect(self, setmetatable({["."] = true}, {__index = self.NumberCharsLookup}));

	if source == "0" then
		-- Luau also allows "_" before the radix letter: 0_x_FF, 0_b_10
		local separators = lookupify(self.DecimalSeperators or {});
		local radixAt = self.index;
		while separators[peek(self, radixAt - self.index)] do
			radixAt = radixAt + 1;
		end
		local radixChar = peek(self, radixAt - self.index);
		if self.BinaryNums and lookupify(self.BinaryNums)[radixChar] then
			self.index = radixAt + 1;
			source = int(self, self.BinaryNumberCharsLookup, separators);
			if source == "" then
				logger:error(generateError(self, "Malformed number: no digits after the 0b"));
			end
			return token(self, startPos, Tokenizer.TokenKind.Number, radixValue(source, 2));
		end

		if self.HexadecimalNums and lookupify(self.HexadecimalNums)[radixChar] then
			self.index = radixAt + 1;
			source = int(self, self.HexNumberCharsLookup, separators);
			if source == "" then
				logger:error(generateError(self, "Malformed number: no digits after the 0x"));
			end
			return token(self, startPos, Tokenizer.TokenKind.Number, radixValue(source, 16));
		end
	end

	if source == "." then
		source = source .. int(self, self.NumberCharsLookup, lookupify(self.DecimalSeperators or {}));
	else
		source = source .. int(self, self.NumberCharsLookup, lookupify(self.DecimalSeperators or {}));
		if(is(self, ".")) then
			source = source .. get(self) .. int(self, self.NumberCharsLookup, lookupify(self.DecimalSeperators or {}));
		end
	end

	if(self.DecimalExponent and is(self, lookupify(self.DecimalExponent))) then
		source = source .. get(self);
		if(is(self, lookupify({"+","-"}))) then
			source = source .. get(self);
		end
		local v = int(self, self.NumberCharsLookup, lookupify(self.DecimalSeperators or {}));
		if(v:len() < 1) then
			logger:error(generateError(self, "Expected a Valid Exponent!"));
		end
		source = source .. v;
	end

	local value = tonumber(source);
	return token(self, startPos, Tokenizer.TokenKind.Number, value);
end

-- Lex the Next Token as Identifier or Keyword
function Tokenizer:ident()
	local startPos = self.index;
	local source = expect(self, self.IdentCharsLookup)
	local sourceAddContent = {source}
	while(is(self, self.IdentCharsLookup)) do
		-- source = source .. get(self);
		table.insert(sourceAddContent, get(self))
	end
	source = table.concat(sourceAddContent)
	if(self.KeywordsLookup[source] and not self.ContextualKeywordsLookup[source]) then
		return token(self, startPos, Tokenizer.TokenKind.Keyword, source);
	end

	local tk = token(self, startPos, Tokenizer.TokenKind.Ident, source);

	if(not self.allowInternalIdentifiers
		and string.sub(source, 1, string.len(config.IdentPrefix)) == config.IdentPrefix) then
		logger:warn(generateWarning(tk, string.format("identifiers should not start with \"%s\" as this may break the program", config.IdentPrefix)));
	end

	return tk;
end

-- Read the escape sequence after a backslash (already consumed) and return its value
local function readEscape(self, extraEscapes)
	local char = get(self);

	local escape = self.EscapeSequences[char] or (extraEscapes and extraEscapes[char]);
	if(type(escape) == "string") then
		return escape;

	elseif(self.NumericalEscapes and self.NumberCharsLookup[char]) then
		local numstr = char;

		if(is(self, self.NumberCharsLookup)) then
			numstr = numstr .. get(self);
		end

		if(is(self, self.NumberCharsLookup)) then
			numstr = numstr .. get(self);
		end

		return string.char(tonumber(numstr));

	elseif(self.UnicodeEscapes and char == "u") then
		expect(self, "{");
		local num = "";
		while (is(self, self.HexNumberCharsLookup)) do
			num = num .. get(self);
		end
		expect(self, "}");
		return util.utf8char(tonumber(num, 16));
	elseif(self.HexEscapes and char == "x") then
		local hex = expect(self, self.HexNumberCharsLookup) .. expect(self, self.HexNumberCharsLookup);
		return string.char(tonumber(hex, 16));
	elseif(self.EscapeZIgnoreNextWhitespace and char == "z") then
		while(is(self, Tokenizer.WHITESPACE_CHARS)) do
			self.index = self.index + 1;
		end
		return "";
	end

	return char;
end

function Tokenizer:singleLineString()
	local startPos = self.index;
	local startChar = expect(self, self.StringStartLookup);
	local buffer = {};
	local plainRun = PLAIN_STRING_RUN[startChar];

	while (not is(self, startChar)) do
		-- Copy a run of plain characters at once: char by char, the packed VM
		-- data string of a big script takes seconds
		local run = plainRun and self.source:match(plainRun, self.index + 1);
		if run then
			buffer[#buffer + 1] = run;
			self.index = self.index + #run;
			if is(self, startChar) then
				break;
			end
		end

		local char = get(self);

		-- Single Line String may not contain Linebreaks except when they are escaped by \
		if(char == '\n') then
			self.index = self.index - 1;
			logger:error(generateError(self, "Unterminated String"));
		end

		if(char == "\\") then
			char = readEscape(self);
		end

		--// since table.insert is slower in lua51
		buffer[#buffer + 1] = char
	end

	expect(self, startChar);

	return token(self, startPos, Tokenizer.TokenKind.String, table.concat(buffer))
end

local INTERP_ESCAPES = {["`"] = "`", ["{"] = "{"};

-- LuaU interpolated string: `text {expr} text`
-- The token value is {strings = {...}, expressions = {{token, ...}, ...}} where
-- #strings == #expressions + 1. Every expression is a list of tokens ending with Eof.
function Tokenizer:interpolatedString()
	local startPos = self.index;
	expect(self, "`");
	local strings, expressions = {}, {};
	local buffer = {};

	while true do
		local char = get(self);
		if(char == "`") then
			break;
		elseif(char == "\n") then
			self.index = self.index - 1;
			logger:error(generateError(self, "Unterminated interpolated string"));
		elseif(char == "\\") then
			buffer[#buffer + 1] = readEscape(self, INTERP_ESCAPES);
		elseif(char == "{") then
			strings[#strings + 1] = table.concat(buffer);
			buffer = {};
			local tokens, depth = {}, 0;
			while true do
				local tk = self:next();
				if(tk.kind == Tokenizer.TokenKind.Eof) then
					logger:error(generateError(self, "Unterminated interpolated string expression"));
				end
				if(tk.kind == Tokenizer.TokenKind.Symbol) then
					if(tk.value == "{") then
						depth = depth + 1;
					elseif(tk.value == "}") then
						if(depth == 0) then break end
						depth = depth - 1;
					end
				end
				tokens[#tokens + 1] = tk;
			end
			if(#tokens == 0) then
				logger:error(generateError(self, "Empty expression in interpolated string"));
			end
			local eof = token(self, self.index, Tokenizer.TokenKind.Eof);
			eof.value, eof.source = "<EOF>", "}";
			tokens[#tokens + 1] = eof;
			expressions[#expressions + 1] = tokens;
		else
			buffer[#buffer + 1] = char;
		end
	end
	strings[#strings + 1] = table.concat(buffer);

	return token(self, startPos, Tokenizer.TokenKind.InterpString, {strings = strings, expressions = expressions});
end

-- LuaU function attributes like @native, @checked or @[deprecated{...}] are skipped.
-- They only change type checking and native code generation, never behaviour.
function Tokenizer:skipAttribute()
	expect(self, "@");
	if(is(self, "[")) then
		local depth = 0;
		repeat
			local char = get(self);
			if(char == "[") then
				depth = depth + 1;
			elseif(char == "]") then
				depth = depth - 1;
			elseif(char == "\"" or char == "'") then
				self.index = self.index - 1;
				self:singleLineString();
			end
		until depth == 0;
		return;
	end
	if(not is(self, self.IdentCharsLookup)) then
		logger:error(generateError(self, "Expected an attribute name after \"@\""));
	end
	while(is(self, self.IdentCharsLookup)) do
		self.index = self.index + 1;
	end
end

function Tokenizer:multiLineString()
	local startPos = self.index;
	if(is(self, "[")) then
		self.index = self.index + 1;
		local eqCount = 0;
		while(is(self, "=")) do
			self.index = self.index + 1;
			eqCount = eqCount + 1;
		end
		if(is(self, "[")) then
			-- Multiline String
			-- Parse String to Closing bracket but also consider that the count of equal signs must be the same

			-- Lua normalizes CR, LF, CRLF, and LFCR line breaks to LF in long strings.
			local function normalizedNewline(char)
				local nextChar = peek(self)
				if (char == "\r" and nextChar == "\n") or (char == "\n" and nextChar == "\r") then
					self.index = self.index + 1
				end
				return "\n"
			end

			-- Skip one leading newline sequence, if present.
			self.index = self.index + 1;
			if(is(self, "\n") or is(self, "\r")) then
				normalizedNewline(get(self))
			end

			local value = "";
			while true do
				local char = get(self);
				if char == "\n" or char == "\r" then
					char = normalizedNewline(char)
				end
				if(char == ']') then
					local eqCount2 = 0;
					while(is(self, "=")) do
						char = char .. get(self);
						eqCount2 = eqCount2 + 1;
					end
					if(is(self, "]")) then
						if(eqCount2 == eqCount) then
							self.index = self.index + 1;
							return token(self, startPos, Tokenizer.TokenKind.String, value), true
						end
					end
				end
				value = value .. char;
			end
		end
	end
	self.index = startPos;
	return nil, false -- There was not an actual multiline string at the given Position
end

function Tokenizer:symbol()
	local startPos = self.index;
	local maxLength = math.min(self.MaxSymbolLength, self.length - self.index)
	for len = maxLength, 1, -1 do
		local str = self.source:sub(self.index + 1, self.index + len);
		if self.SymbolsLookup[str] then
			self.index = self.index + len;
			return token(self, startPos, Tokenizer.TokenKind.Symbol, str);
		end
	end
	logger:error(generateError(self, "Unknown Symbol"));
end


-- get the Next token
function Tokenizer:next()
	Progress.tick();
	-- Skip All Whitespace before the token
	self:skipWhitespaceAndComments();

	local startPos = self.index;
	if startPos >= self.length then
		return token(self, startPos, Tokenizer.TokenKind.Eof);
	end

	-- Numbers
	if(is(self, self.NumberCharsLookup)) then
		return self:number();
	end

	-- Identifiers and Keywords
	if(is(self, self.IdentCharsLookup)) then
		return self:ident();
	end

	-- Singleline String Literals
	if(is(self, self.StringStartLookup)) then
		return self:singleLineString();
	end

	if(self.luaVersion == LuaVersion.LuaU) then
		-- Interpolated String Literals
		if(is(self, "`")) then
			return self:interpolatedString();
		end

		-- Attributes (@native, @checked, ...) are dropped
		if(is(self, "@")) then
			self:skipAttribute();
			return self:next();
		end
	end

	-- Multiline String Literals
	if(is(self, "[", 0)) then
		-- The isString variable is due to the fact that "[" could also be a symbol for indexing
		local value, isString = self:multiLineString();
		if isString then
			return value;
		end
	end

	-- Number starting with dot
	if(is(self, ".") and is(self, self.NumberCharsLookup, 1)) then
		return self:number();
	end

	-- Symbols
	if(is(self, self.SymbolCharsLookup)) then
		return self:symbol();
	end


	logger:error(generateError(self, "Unexpected char \"" .. escape(peek(self)) .. "\"!"));
end

function Tokenizer:scanAll()
	local tb = {};
	repeat
		local token = self:next();
		table.insert(tb, token);
	until token.kind == Tokenizer.TokenKind.Eof
	return tb
end

return Tokenizer
