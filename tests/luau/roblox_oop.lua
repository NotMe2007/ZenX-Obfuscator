-- Classes, inheritance, generics and coroutines the way Roblox modules use them.
export type Animal = {
	name: string,
	sound: string,
	speak: (self: Animal) -> string,
}

local Animal = {}
Animal.__index = Animal

function Animal.new(name: string, sound: string?): Animal
	local self = setmetatable({}, Animal)
	self.name = name
	self.sound = sound or "..."
	return (self :: any) :: Animal
end

function Animal:speak(): string
	return `{self.name} says {self.sound}`
end

local Dog = setmetatable({}, { __index = Animal })
Dog.__index = Dog

function Dog.new(name: string)
	local self = Animal.new(name, "woof")
	return setmetatable(self :: any, Dog)
end

function Dog:fetch(item: string): string
	return `{self.name} fetched the {item}`
end

local rex = Dog.new("Rex")
local cat = Animal.new("Tom", "meow")
print(rex:speak(), rex:fetch("ball"), cat:speak())

type Stack<T> = { items: { T }, push: (Stack<T>, T) -> (), pop: (Stack<T>) -> T? }
local function newStack<T>(): Stack<T>
	local s = { items = {} }
	function s.push(self: Stack<T>, v: T)
		table.insert(self.items, v)
	end
	function s.pop(self: Stack<T>): T?
		return table.remove(self.items)
	end
	return s :: any
end
local st = newStack()
st:push(1)
st:push(2)
st:push(3)
print(st:pop(), st:pop(), #st.items)

local Counter = setmetatable({ count = 0 }, {
	__call = function(self, by: number?)
		self.count += by or 1
		return self.count
	end,
	__len = function(self)
		return self.count
	end,
	__concat = function(a, b)
		return tostring(a) .. "|" .. tostring(b)
	end,
	__tostring = function(self)
		return `Counter({self.count})`
	end,
})
Counter()
Counter(5)
print(#Counter, tostring(Counter), Counter .. "end")

local producer = coroutine.wrap(function(limit: number)
	for i = 1, limit do
		coroutine.yield(i * i)
	end
	return "done"
end)
print(producer(4), producer(), producer(), producer(), producer())

local function varargs(...: any): (number, ...any)
	local packed = table.pack(...)
	return select("#", ...), packed[packed.n]
end
print(varargs(1, nil, 3, nil))

local results = {}
local ok, msg = pcall(error, { code = 42 })
table.insert(results, if ok then "ok" else `err {msg.code}`)
local ok2, msg2 = xpcall(function() error("boom", 0) end, function(e) return `handled {e}` end)
table.insert(results, msg2)
print(table.concat(results, "; "), ok2)

local bits = bit32.band(0xF0, 0x3C) + bit32.lshift(1, 4)
local utf = utf8.char(72, 105)
print(bits, utf, utf8.len("héllo"), string.format("%5.2f|%-4s|%03d", 3.14159, "ab", 7))
