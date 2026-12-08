--!strict
-- Luau type syntax in every place it can appear. Types are dropped by the obfuscator.
type Point = { x: number, y: number }
export type Map<K, V> = { [K]: V }
type Callback = (number, string?) -> ()
type Pair<T = string, U... = ...any> = { first: T, rest: (U...) -> () }
type Shape = | "circle" | "square"
type Both = Point & { z: number }
type Fn = <T>(T) -> T
type Pack = (...number) -> ...string
type Weird = { read name: string, write age: number, [string]: any? }
type MaybeFn = (() -> ())?
type FromValue = typeof(print)

local function add(a: number, b: number): number
	return a + b
end

local function first<T>(list: { T }): T?
	return list[1]
end

local function many(...: number): (number, number)
	local t = { ... }
	return #t, t[1] or 0
end

local function swap<A, B>(a: A, b: B): (B, A)
	return b, a
end

local p: Point = { x = 1, y = 2 }
local q: Point? = nil
local shape: Shape = "circle"
local list: { number } = { 10, 20, 30 }
local m: Map<string, number> = {}
m.a = 1
local n = (p.x :: number) + add(2, 3)
local anyv: any = "hi"
local s = (anyv :: string):upper()
local both: Both = { x = 1, y = 2, z = 3 }
local id: Fn = function<T>(v: T): T return v end
type Array<T> = { T }
local arr: Array<number> = {}

print(n, s, shape, q == nil, first(list), many(4, 5, 6))
print(swap("a", 1))
print(both.z, id(7), #arr)

local seen = {}
for i: number = 1, 3 do
	seen[#seen + 1] = i
end
print(table.concat(seen, " "))
for k: string, v: number in pairs({ only = 1 }) do
	print(k, v)
end

local Account = {}
Account.__index = Account
export type Account = typeof(setmetatable({} :: { balance: number }, Account))

function Account.new(balance: number): Account
	return setmetatable({ balance = balance }, Account)
end

function Account:deposit(amount: number): ()
	self.balance += amount
end

function Account.withdraw<T>(self: Account, amount: number, tag: T): (boolean, T)
	if amount > self.balance then
		return false, tag
	end
	self.balance -= amount
	return true, tag
end

local acc = Account.new(100)
acc:deposit(50)
print(acc.balance, acc:withdraw(30, "ok"), acc.balance)

local cb: Callback = function(a: number, b: string?): ()
	print("cb", a, b or "none")
end
cb(1)
cb(2, "two")

local typeVar = type
print(typeVar(1), type("x"))
local tbl = { type = "field" }
print(tbl.type)

const LIMIT = 3
const function double(v: number): number
	return v * 2
end
print(LIMIT, double(LIMIT))
local const = "a local named const"
print(const)
