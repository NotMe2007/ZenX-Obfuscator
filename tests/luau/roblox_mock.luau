-- Small stand-ins for the Roblox API, so Roblox-style test scripts run in the luau CLI.
-- The test runner puts this in front of a script (and of its obfuscated version).
local __tasks = {}
local Signal = {}
Signal.__index = Signal
function Signal.new()
	return setmetatable({ handlers = {} }, Signal)
end
function Signal:Connect(fn)
	local handler = { fn = fn, Connected = true }
	table.insert(self.handlers, handler)
	return {
		Disconnect = function()
			handler.Connected = false
		end,
	}
end
function Signal:Fire(...)
	for _, handler in ipairs(self.handlers) do
		if handler.Connected then
			handler.fn(...)
		end
	end
end

local Vector3 = {}
Vector3.__index = Vector3
function Vector3.new(x, y, z)
	local v = setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, Vector3)
	v.Magnitude = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	return v
end
Vector3.__add = function(a, b) return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
Vector3.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
Vector3.__mul = function(a, b)
	if type(b) == "number" then return Vector3.new(a.X * b, a.Y * b, a.Z * b) end
	return Vector3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
Vector3.__idiv = function(a, b) return Vector3.new(a.X // b, a.Y // b, a.Z // b) end
Vector3.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
Vector3.__tostring = function(v) return string.format("%g, %g, %g", v.X, v.Y, v.Z) end

local Instance = {}
local InstanceMeta = {}
InstanceMeta.__index = function(self, key)
	local method = Instance[key]
	if method then return method end
	local props = rawget(self, "__props")
	if props[key] ~= nil then return props[key] end
	for _, child in ipairs(rawget(self, "__children")) do
		if child.Name == key then return child end
	end
	return nil
end
InstanceMeta.__newindex = function(self, key, value)
	local props = rawget(self, "__props")
	if key == "Parent" then
		local old = props.Parent
		if old then
			local list = rawget(old, "__children")
			local at = table.find(list, self)
			if at then table.remove(list, at) end
		end
		if value then table.insert(rawget(value, "__children"), self) end
	end
	props[key] = value
	local changed = rawget(self, "__changed")[key]
	if changed then changed:Fire(value) end
end
InstanceMeta.__tostring = function(self) return self.Name end
function Instance.new(className, parent)
	local obj = setmetatable({ __props = { ClassName = className, Name = className }, __children = {}, __changed = {} }, InstanceMeta)
	if className:find("Button") then
		rawget(obj, "__props").MouseButton1Click = Signal.new()
	end
	if parent then obj.Parent = parent end
	return obj
end
function Instance:FindFirstChild(name)
	for _, child in ipairs(rawget(self, "__children")) do
		if child.Name == name then return child end
	end
	return nil
end
function Instance:WaitForChild(name)
	return self:FindFirstChild(name) or Instance.new("Folder", self)
end
function Instance:GetChildren()
	return table.clone(rawget(self, "__children"))
end
function Instance:IsA(className)
	return self.ClassName == className
end
function Instance:Destroy()
	self.Parent = nil
end
function Instance:GetPropertyChangedSignal(prop)
	local signals = rawget(self, "__changed")
	signals[prop] = signals[prop] or Signal.new()
	return signals[prop]
end

local services = {}
local function service(name)
	local s = Instance.new(name)
	s.Name = name
	services[name] = s
	return s
end
local Players = service("Players")
local player = Instance.new("Player", Players)
player.Name = "TestPlayer"
player.UserId = 4242
player.Character = Instance.new("Model", player)
Instance.new("Humanoid", player.Character).Health = 100
Players.LocalPlayer = player
local RunService = service("RunService")
RunService.Heartbeat = Signal.new()
RunService.IsClient = function() return true end
local UserInputService = service("UserInputService")
UserInputService.InputBegan = Signal.new()
local HttpService = service("HttpService")
HttpService.JSONEncode = function(_, value)
	if type(value) == "table" then
		local keys = {}
		for k in pairs(value) do table.insert(keys, tostring(k)) end
		table.sort(keys)
		local parts = {}
		for _, k in ipairs(keys) do table.insert(parts, string.format("%q:%s", k, tostring(value[k]))) end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	return tostring(value)
end
service("ReplicatedStorage")
local TweenService = service("TweenService")
TweenService.Create = function(_, obj, info, goal)
	return {
		Play = function()
			for k, v in pairs(goal) do obj[k] = v end
		end,
	}
end
local Workspace = service("Workspace")

game = Instance.new("DataModel")
game.PlaceId = 9876543
game.JobId = "1b2c3d4e-0000-4000-8000-123456789abc"
function game.GetService(_, name)
	return services[name] or service(name)
end
workspace = Workspace
script = Instance.new("LocalScript", player)
Enum = { KeyCode = { E = "KeyCode.E", Q = "KeyCode.Q" }, EasingStyle = { Quad = "Quad" } }
TweenInfo = { new = function(t, style) return { Time = t, Style = style } end }
getfenv().Vector3 = Vector3
getfenv().Instance = Instance
task = {
	spawn = function(fn, ...)
		local co = coroutine.create(fn)
		coroutine.resume(co, ...)
		return co
	end,
	defer = function(fn, ...)
		table.insert(__tasks, { fn, table.pack(...) })
	end,
	delay = function(_, fn, ...)
		table.insert(__tasks, { fn, table.pack(...) })
	end,
	wait = function(t)
		return t or 0.03
	end,
}
function __flushTasks()
	while #__tasks > 0 do
		local job = table.remove(__tasks, 1)
		job[1](table.unpack(job[2], 1, job[2].n))
	end
end
function __fireHeartbeats(n)
	for i = 1, n do RunService.Heartbeat:Fire(1 / 60) end
end
function __pressKey(key)
	UserInputService.InputBegan:Fire({ KeyCode = key }, false)
end
do end
