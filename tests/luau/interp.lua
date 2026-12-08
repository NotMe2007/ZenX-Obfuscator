-- Luau backtick strings
local name = "bob"
local items = { "a", "b", "c" }
print(`hi {name}, 1+1 = {1 + 1}`)
print(`no expressions here`)
print(`percent 100% and {name}%s`)
print(`escaped \` backtick and \{ brace`)
print(`table len {#{ 1, 2, 3 }} and {#items}`)
print(`nested {`inner {name:upper()}`} done`)
print(`{1}{2}{3}`)
print(`bool {true} nil {nil} float {0.5}`)
local function f(x)
	return x * 2, "extra"
end
print(`call {f(21)}`)
local obj = { n = 5 }
function obj:get()
	return self.n
end
print(`method {obj:get()} and {if obj.n > 3 then "big" else "small"}`)
local t = {}
for i = 1, 3 do
	t[#t + 1] = `item{i}`
end
print(table.concat(t, ","))
local s = `line1\nline2\t{name}`
print(s, #s)
print(`unicode \u{48}\x49 {"\65"}`)
local mt = setmetatable({}, { __tostring = function() return "custom" end })
print(`tostring {mt}`)
