--!strict
-- A typical Roblox UI script: services, typed config, signals, toggles, tweens.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")

type Toggle = {
	name: string,
	enabled: boolean,
	callback: (boolean) -> (),
}

type Config = {
	title: string,
	keybind: string,
	speed: number,
	toggles: { Toggle },
}

local player = Players.LocalPlayer
local character = player.Character
local humanoid = character:FindFirstChild("Humanoid")

local config: Config = {
	title = "ZenX Test Hub",
	keybind = Enum.KeyCode.E,
	speed = 16,
	toggles = {},
}

local gui = Instance.new("ScreenGui")
gui.Name = "Hub"
gui.Parent = script.Parent
local frame = Instance.new("Frame", gui)
frame.Name = "Main"
frame.Visible = true

local log: { string } = {}
local function say(msg: string)
	table.insert(log, msg)
	print(`[{config.title}] {msg}`)
end

local function addToggle(name: string, default: boolean, callback: (boolean) -> ()): Toggle
	local toggle: Toggle = { name = name, enabled = default, callback = callback }
	local button = Instance.new("TextButton", frame)
	button.Name = name
	button.Text = `{name}: {if default then "ON" else "OFF"}`
	button.MouseButton1Click:Connect(function()
		toggle.enabled = not toggle.enabled
		button.Text = `{name}: {if toggle.enabled then "ON" else "OFF"}`
		toggle.callback(toggle.enabled)
	end)
	table.insert(config.toggles, toggle)
	return toggle
end

local heartbeats = 0
local hbConn
addToggle("Counter", false, function(on: boolean)
	if on then
		hbConn = RunService.Heartbeat:Connect(function(dt: number)
			heartbeats += 1
		end)
	elseif hbConn then
		hbConn:Disconnect()
		hbConn = nil
	end
	say(`Counter is now {on}`)
end)

addToggle("Speed", false, function(on)
	humanoid.WalkSpeed = if on then config.speed * 2 else config.speed
	say(`WalkSpeed {humanoid.WalkSpeed}`)
end)

humanoid:GetPropertyChangedSignal("Health"):Connect(function()
	say(`Health changed to {humanoid.Health}`)
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.KeyCode == config.keybind then
		frame.Visible = not frame.Visible
		say(`Menu visible: {frame.Visible}`)
	end
end)

-- Click every button twice
for _, child in frame:GetChildren() do
	if not child:IsA("TextButton") then
		continue
	end
	child.MouseButton1Click:Fire()
	say(child.Text)
end
__fireHeartbeats(5)
for _, child in ipairs(frame:GetChildren()) do
	child.MouseButton1Click:Fire()
end
__fireHeartbeats(5)
say(`Heartbeats counted: {heartbeats}`)

__pressKey(Enum.KeyCode.Q)
__pressKey(Enum.KeyCode.E)
__pressKey(Enum.KeyCode.E)

local tween = TweenService:Create(humanoid, TweenInfo.new(0.5, Enum.EasingStyle.Quad), { Health = 50 })
tween:Play()

task.spawn(function(who: string)
	say(`spawned for {who}`)
	local waited = task.wait(0.1)
	say(`waited {waited}`)
end, player.Name)
task.defer(function()
	say("deferred ran")
end)
task.delay(1, function(a, b)
	say(`delayed {a} {b}`)
end, "x", nil)
__flushTasks()

local pos = Vector3.new(10, 5, 2)
local moved = pos + Vector3.new(1, 1, 1) * 2
say(`pos {pos} moved {moved} mag {math.floor(moved.Magnitude * 100) / 100}`)
say(`idiv {moved // 4}`)

local settings = { speed = config.speed, title = config.title, n = #config.toggles }
say(HttpService:JSONEncode(settings))

local ok, err = pcall(function()
	local missing = frame:FindFirstChild("Nope")
	return missing.Name
end)
say(`pcall ok={ok} hasError={err ~= nil}`)

local words = string.split("alpha,beta,gamma", ",")
say(`{#words} words, last={words[#words]}, find={table.find(words, "beta")}`)
say(`clamp {math.clamp(150, 0, 100)} round {math.round(2.5)} sign {math.sign(-3)}`)
local t = table.create(3, "z")
say(table.concat(t, ""))
table.clear(t)
say(`cleared {#t}`)
say(`log size {#log}`)
