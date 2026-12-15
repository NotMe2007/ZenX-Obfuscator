// Snippets offered by the editor's autocomplete. Type the label and press
// Enter or Tab: the body is inserted and the cursor jumps to the first blank.
// Tab moves to the next blank.
//
// Body syntax (CodeMirror snippets): `${1:URL}` is a blank with the text
// "URL", numbered in Tab order. The same number twice is the same blank,
// typed once. `${0}` is where the cursor ends. A tab at the start of a line
// is one indent level. Never write `#{` or a backslash before a brace in a
// body: CodeMirror reads those as markup.

export type SnippetGroup =
  | "Loading"
  | "Services"
  | "Player"
  | "Finding"
  | "Threads"
  | "Lua basics"
  | "Events"
  | "Remotes"
  | "UI"
  | "Movement"
  | "Files and HTTP"
  | "Teleport"
  | "Hub"
  | "Executor"

/** Where the inserted code runs: any Lua, Roblox scripts, or only in an executor. */
export type WorksIn = "any" | "roblox" | "executor"

export interface SnippetDef {
  label: string
  body: string
  detail: string
  group: SnippetGroup
  worksIn: WorksIn
}

export const SNIPPETS: SnippetDef[] = [
  // Loading
  {
    label: "loadstring",
    body: 'loadstring(game:HttpGet("${1:URL}"))()${0}',
    detail: "Load and run a script from a URL",
    group: "Loading",
    worksIn: "executor",
  },
  {
    label: "loadlib",
    body: 'local ${1:Library} = loadstring(game:HttpGet("${2:URL}"))()${0}',
    detail: "Load a library from a URL into a variable",
    group: "Loading",
    worksIn: "executor",
  },
  {
    label: "httpget",
    body: 'local ${1:body} = game:HttpGet("${2:URL}")${0}',
    detail: "Download text from a URL",
    group: "Loading",
    worksIn: "executor",
  },
  {
    label: "require",
    body: "local ${1:Module} = require(${2:path})${0}",
    detail: "Load a ModuleScript",
    group: "Loading",
    worksIn: "roblox",
  },
  {
    label: "jsondecode",
    body: 'local ${1:data} = game:GetService("HttpService"):JSONDecode(${2:text})${0}',
    detail: "Turn JSON text into a table",
    group: "Loading",
    worksIn: "roblox",
  },
  {
    label: "jsonencode",
    body: 'local ${1:text} = game:GetService("HttpService"):JSONEncode(${2:data})${0}',
    detail: "Turn a table into JSON text",
    group: "Loading",
    worksIn: "roblox",
  },

  // Services
  {
    label: "services",
    body: [
      'local Players = game:GetService("Players")',
      'local ReplicatedStorage = game:GetService("ReplicatedStorage")',
      'local RunService = game:GetService("RunService")',
      'local UserInputService = game:GetService("UserInputService")',
      'local TweenService = game:GetService("TweenService")',
      'local HttpService = game:GetService("HttpService")',
      'local Workspace = game:GetService("Workspace")',
      "${0}",
    ].join("\n"),
    detail: "The 7 most used services at once",
    group: "Services",
    worksIn: "roblox",
  },

  // Player and character
  {
    label: "lp",
    body: 'local LocalPlayer = game:GetService("Players").LocalPlayer${0}',
    detail: "Your own player",
    group: "Player",
    worksIn: "roblox",
  },
  {
    label: "char",
    body: "local Character = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()${0}",
    detail: "Your character, waiting for it to spawn",
    group: "Player",
    worksIn: "roblox",
  },
  {
    label: "hum",
    body: 'local Humanoid = Character:WaitForChild("Humanoid")${0}',
    detail: "Your character's Humanoid",
    group: "Player",
    worksIn: "roblox",
  },
  {
    label: "hrp",
    body: 'local HumanoidRootPart = Character:WaitForChild("HumanoidRootPart")${0}',
    detail: "Your character's root part",
    group: "Player",
    worksIn: "roblox",
  },
  {
    label: "charadded",
    body: "LocalPlayer.CharacterAdded:Connect(function(character)\n\t${0}\nend)",
    detail: "Run code every time you respawn",
    group: "Player",
    worksIn: "roblox",
  },
  {
    label: "camera",
    body: "local Camera = workspace.CurrentCamera${0}",
    detail: "The current camera",
    group: "Player",
    worksIn: "roblox",
  },
  {
    label: "mouse",
    body: "local Mouse = LocalPlayer:GetMouse()${0}",
    detail: "Your mouse",
    group: "Player",
    worksIn: "roblox",
  },

  // Finding things
  {
    label: "wfc",
    body: '${1:parent}:WaitForChild("${2:Name}")${0}',
    detail: "Wait until a child exists",
    group: "Finding",
    worksIn: "roblox",
  },
  {
    label: "wfct",
    body: '${1:parent}:WaitForChild("${2:Name}", ${3:5})${0}',
    detail: "Wait for a child, give up after 5 seconds",
    group: "Finding",
    worksIn: "roblox",
  },
  {
    label: "ffc",
    body: '${1:parent}:FindFirstChild("${2:Name}")${0}',
    detail: "Find a child or get nil",
    group: "Finding",
    worksIn: "roblox",
  },
  {
    label: "ffcd",
    body: '${1:parent}:FindFirstChild("${2:Name}", true)${0}',
    detail: "Search all descendants by name",
    group: "Finding",
    worksIn: "roblox",
  },
  {
    label: "ffcc",
    body: '${1:parent}:FindFirstChildOfClass("${2:Humanoid}")${0}',
    detail: "Find a child by class",
    group: "Finding",
    worksIn: "roblox",
  },
  {
    label: "children",
    body: "for _, ${1:child} in ipairs(${2:parent}:GetChildren()) do\n\t${0}\nend",
    detail: "Loop over children",
    group: "Finding",
    worksIn: "roblox",
  },
  {
    label: "descendants",
    body: 'for _, ${1:obj} in ipairs(${2:parent}:GetDescendants()) do\n\tif ${1:obj}:IsA("${3:BasePart}") then\n\t\t${0}\n\tend\nend',
    detail: "Loop over every descendant of one class",
    group: "Finding",
    worksIn: "roblox",
  },

  // Loops and threads
  {
    label: "tspawn",
    body: "task.spawn(function()\n\t${0}\nend)",
    detail: "Run code in a new thread",
    group: "Threads",
    worksIn: "roblox",
  },
  {
    label: "tdelay",
    body: "task.delay(${1:1}, function()\n\t${0}\nend)",
    detail: "Run code after a delay",
    group: "Threads",
    worksIn: "roblox",
  },
  {
    label: "twait",
    body: "task.wait(${1:1})${0}",
    detail: "Wait some seconds",
    group: "Threads",
    worksIn: "roblox",
  },
  {
    label: "toggleloop",
    body: "task.spawn(function()\n\twhile ${1:getgenv().AutoFarm} do\n\t\t${0}\n\t\ttask.wait(${2:0.1})\n\tend\nend)",
    detail: "A loop with an on/off switch",
    group: "Threads",
    worksIn: "executor",
  },
  {
    label: "heartbeat",
    body: 'game:GetService("RunService").Heartbeat:Connect(function(dt)\n\t${0}\nend)',
    detail: "Run code every frame (after physics)",
    group: "Threads",
    worksIn: "roblox",
  },
  {
    label: "renderstepped",
    body: 'game:GetService("RunService").RenderStepped:Connect(function(dt)\n\t${0}\nend)',
    detail: "Run code every frame (before rendering)",
    group: "Threads",
    worksIn: "roblox",
  },

  // Lua basics
  {
    label: "fori",
    body: "for ${1:i} = ${2:1}, ${3:10} do\n\t${0}\nend",
    detail: "Counting loop",
    group: "Lua basics",
    worksIn: "any",
  },
  {
    label: "forp",
    body: "for ${1:key}, ${2:value} in pairs(${3:tbl}) do\n\t${0}\nend",
    detail: "Loop over a table",
    group: "Lua basics",
    worksIn: "any",
  },
  {
    label: "forip",
    body: "for ${1:i}, ${2:v} in ipairs(${3:list}) do\n\t${0}\nend",
    detail: "Loop over a list in order",
    group: "Lua basics",
    worksIn: "any",
  },
  {
    label: "while",
    body: "while ${1:condition} do\n\t${0}\nend",
    detail: "While loop",
    group: "Lua basics",
    worksIn: "any",
  },
  {
    label: "repeat",
    body: "repeat\n\t${0}\nuntil ${1:condition}",
    detail: "Repeat until loop",
    group: "Lua basics",
    worksIn: "any",
  },
  {
    label: "if",
    body: "if ${1:condition} then\n\t${0}\nend",
    detail: "If block",
    group: "Lua basics",
    worksIn: "any",
  },
  {
    label: "ife",
    body: "if ${1:condition} then\n\t${2}\nelse\n\t${0}\nend",
    detail: "If / else block",
    group: "Lua basics",
    worksIn: "any",
  },
  {
    label: "func",
    body: "local function ${1:name}(${2:args})\n\t${0}\nend",
    detail: "Local function",
    group: "Lua basics",
    worksIn: "any",
  },
  {
    label: "module",
    body: "local ${1:M} = {}\n\nfunction ${1:M}.${2:name}()\n\t${0}\nend\n\nreturn ${1:M}",
    detail: "Module table",
    group: "Lua basics",
    worksIn: "any",
  },
  {
    label: "class",
    body: [
      "local ${1:Class} = {}",
      "${1:Class}.__index = ${1:Class}",
      "",
      "function ${1:Class}.new(${2:args})",
      "\tlocal self = setmetatable({}, ${1:Class})",
      "\t${0}",
      "\treturn self",
      "end",
      "",
      "function ${1:Class}:${3:method}()",
      "\t",
      "end",
    ].join("\n"),
    detail: "Metatable class with new and one method",
    group: "Lua basics",
    worksIn: "any",
  },
  {
    label: "pcall",
    body: "local ok, err = pcall(function()\n\t${0}\nend)\nif not ok then\n\twarn(err)\nend",
    detail: "Run code and catch errors",
    group: "Lua basics",
    worksIn: "roblox",
  },

  // Events
  {
    label: "connect",
    body: "${1:signal}:Connect(function(${2:...})\n\t${0}\nend)",
    detail: "Listen to an event",
    group: "Events",
    worksIn: "roblox",
  },
  {
    label: "once",
    body: "${1:signal}:Once(function(${2:...})\n\t${0}\nend)",
    detail: "Listen to an event one time",
    group: "Events",
    worksIn: "roblox",
  },
  {
    label: "conn",
    body: "local ${1:conn} = ${2:signal}:Connect(function()\n\t${0}\nend)\n-- later: ${1:conn}:Disconnect()",
    detail: "Keep a connection so you can stop it",
    group: "Events",
    worksIn: "roblox",
  },
  {
    label: "touched",
    body: "${1:part}.Touched:Connect(function(hit)\n\t${0}\nend)",
    detail: "Run code when something touches a part",
    group: "Events",
    worksIn: "roblox",
  },
  {
    label: "debounce",
    body: [
      "local ${1:busy} = false",
      "${2:part}.Touched:Connect(function(hit)",
      "\tif ${1:busy} then",
      "\t\treturn",
      "\tend",
      "\t${1:busy} = true",
      "\t${0}",
      "\ttask.wait(${3:1})",
      "\t${1:busy} = false",
      "end)",
    ].join("\n"),
    detail: "Touched handler that runs once per cooldown",
    group: "Events",
    worksIn: "roblox",
  },
  {
    label: "keybind",
    body: [
      'game:GetService("UserInputService").InputBegan:Connect(function(input, typing)',
      "\tif typing then",
      "\t\treturn",
      "\tend",
      "\tif input.KeyCode == Enum.KeyCode.${1:E} then",
      "\t\t${0}",
      "\tend",
      "end)",
    ].join("\n"),
    detail: "Run code when a key is pressed",
    group: "Events",
    worksIn: "roblox",
  },
  {
    label: "childadded",
    body: "${1:parent}.ChildAdded:Connect(function(child)\n\t${0}\nend)",
    detail: "Run code when a child is added",
    group: "Events",
    worksIn: "roblox",
  },
  {
    label: "propchanged",
    body: '${1:obj}:GetPropertyChangedSignal("${2:Property}"):Connect(function()\n\t${0}\nend)',
    detail: "Run code when a property changes",
    group: "Events",
    worksIn: "roblox",
  },

  // Remotes
  {
    label: "remote",
    body: 'local ${1:Remote} = game:GetService("ReplicatedStorage"):WaitForChild("${2:Remotes}"):WaitForChild("${3:Name}")${0}',
    detail: "Find a remote in ReplicatedStorage",
    group: "Remotes",
    worksIn: "roblox",
  },
  {
    label: "fire",
    body: "${1:remote}:FireServer(${2:args})${0}",
    detail: "Send a RemoteEvent to the server",
    group: "Remotes",
    worksIn: "roblox",
  },
  {
    label: "invoke",
    body: "local ${1:result} = ${2:remote}:InvokeServer(${3:args})${0}",
    detail: "Call a RemoteFunction and get the answer",
    group: "Remotes",
    worksIn: "roblox",
  },
  {
    label: "onclient",
    body: "${1:remote}.OnClientEvent:Connect(function(${2:...})\n\t${0}\nend)",
    detail: "Listen to a RemoteEvent from the server",
    group: "Remotes",
    worksIn: "roblox",
  },

  // UI
  {
    label: "notify",
    body: 'game:GetService("StarterGui"):SetCore("SendNotification", {\n\tTitle = "${1:Title}",\n\tText = "${2:Text}",\n\tDuration = ${3:5},\n})${0}',
    detail: "Show a corner notification",
    group: "UI",
    worksIn: "roblox",
  },
  {
    label: "screengui",
    body: [
      'local ${1:ScreenGui} = Instance.new("ScreenGui")',
      '${1:ScreenGui}.Name = "${2:ZenX}"',
      "${1:ScreenGui}.ResetOnSpawn = false",
      '${1:ScreenGui}.Parent = (gethui and gethui()) or game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")',
      "${0}",
    ].join("\n"),
    detail: "A ScreenGui in gethui() when there is one, else PlayerGui",
    group: "UI",
    worksIn: "executor",
  },
  {
    label: "new",
    body: 'local ${1:part} = Instance.new("${2:Part}")\n${1:part}.Parent = ${3:workspace}${0}',
    detail: "Make a new instance",
    group: "UI",
    worksIn: "roblox",
  },
  {
    label: "button",
    body: [
      'local ${1:Button} = Instance.new("TextButton")',
      "${1:Button}.Size = UDim2.fromOffset(${2:120}, ${3:36})",
      "${1:Button}.Position = UDim2.fromOffset(${4:10}, ${5:10})",
      '${1:Button}.Text = "${6:Click me}"',
      "${1:Button}.Parent = ${7:ScreenGui}",
      "${1:Button}.MouseButton1Click:Connect(function()",
      "\t${0}",
      "end)",
    ].join("\n"),
    detail: "A TextButton with a click handler",
    group: "UI",
    worksIn: "roblox",
  },
  {
    label: "clipboard",
    body: "setclipboard(${1:text})${0}",
    detail: "Copy text to the clipboard",
    group: "UI",
    worksIn: "executor",
  },

  // Movement
  {
    label: "tween",
    body: 'game:GetService("TweenService"):Create(${1:obj}, TweenInfo.new(${2:1}, Enum.EasingStyle.${3:Quad}), { ${4:Position} = ${5:value} }):Play()${0}',
    detail: "Animate a property smoothly",
    group: "Movement",
    worksIn: "roblox",
  },
  {
    label: "cf",
    body: "CFrame.new(${1:0}, ${2:0}, ${3:0})${0}",
    detail: "A position and rotation",
    group: "Movement",
    worksIn: "roblox",
  },
  {
    label: "v3",
    body: "Vector3.new(${1:0}, ${2:0}, ${3:0})${0}",
    detail: "A 3D vector",
    group: "Movement",
    worksIn: "roblox",
  },
  {
    label: "moveto",
    body: "HumanoidRootPart.CFrame = ${1:target}.CFrame * CFrame.new(0, ${2:3}, 0)${0}",
    detail: "Move your own character to a part",
    group: "Movement",
    worksIn: "roblox",
  },

  // Files and HTTP
  {
    label: "makefolder",
    body: 'if not isfolder("${1:ZenX}") then\n\tmakefolder("${1:ZenX}")\nend${0}',
    detail: "Make a folder in the executor's workspace",
    group: "Files and HTTP",
    worksIn: "executor",
  },
  {
    label: "saveconfig",
    body: 'writefile("${1:ZenX/config.json}", game:GetService("HttpService"):JSONEncode(${2:Settings}))${0}',
    detail: "Save a settings table to a file",
    group: "Files and HTTP",
    worksIn: "executor",
  },
  {
    label: "loadconfig",
    body: 'if isfile("${1:ZenX/config.json}") then\n\t${2:Settings} = game:GetService("HttpService"):JSONDecode(readfile("${1:ZenX/config.json}"))\nend${0}',
    detail: "Load a settings table from a file",
    group: "Files and HTTP",
    worksIn: "executor",
  },
  {
    label: "request",
    body: 'local ${1:res} = request({\n\tUrl = "${2:URL}",\n\tMethod = "${3:GET}",\n\tHeaders = { ["Content-Type"] = "application/json" },\n\tBody = ${4:nil},\n})${0}',
    detail: "Send an HTTP request",
    group: "Files and HTTP",
    worksIn: "executor",
  },

  // Teleport
  {
    label: "rejoin",
    body: 'game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, game.JobId, game:GetService("Players").LocalPlayer)${0}',
    detail: "Rejoin this server",
    group: "Teleport",
    worksIn: "roblox",
  },
  {
    label: "teleport",
    body: 'game:GetService("TeleportService"):Teleport(${1:placeId}, game:GetService("Players").LocalPlayer)${0}',
    detail: "Teleport to another place",
    group: "Teleport",
    worksIn: "roblox",
  },
  {
    label: "queuetp",
    body: 'queueonteleport([[loadstring(game:HttpGet("${1:URL}"))()]])${0}',
    detail: "Run the script again after a teleport",
    group: "Teleport",
    worksIn: "executor",
  },

  // Hub
  {
    label: "runonce",
    body: "if getgenv().${1:ZenXLoaded} then\n\treturn\nend\ngetgenv().${1:ZenXLoaded} = true${0}",
    detail: "Stop the script running twice",
    group: "Hub",
    worksIn: "executor",
  },
  {
    label: "gamecheck",
    body: "if game.PlaceId ~= ${1:placeId} then\n\treturn\nend${0}",
    detail: "Only run in one game",
    group: "Hub",
    worksIn: "roblox",
  },
  {
    label: "antiafk",
    body: [
      'local VirtualUser = game:GetService("VirtualUser")',
      'game:GetService("Players").LocalPlayer.Idled:Connect(function()',
      "\tVirtualUser:CaptureController()",
      "\tVirtualUser:ClickButton2(Vector2.new())",
      "end)${0}",
    ].join("\n"),
    detail: "Stop the 20-minute idle kick",
    group: "Hub",
    worksIn: "roblox",
  },
  {
    label: "cleanup",
    body: [
      "local Connections = {}",
      "",
      "local function Destroy()",
      "\tfor _, connection in ipairs(Connections) do",
      "\t\tconnection:Disconnect()",
      "\tend",
      "\ttable.clear(Connections)",
      "\tif ${1:ScreenGui} then",
      "\t\t${1:ScreenGui}:Destroy()",
      "\tend",
      "end${0}",
    ].join("\n"),
    detail: "Disconnect everything and remove the GUI",
    group: "Hub",
    worksIn: "roblox",
  },
  {
    label: "hub",
    body: [
      "-- ${1:My Hub}",
      "if getgenv().${2:HubLoaded} then",
      "\treturn",
      "end",
      "getgenv().${2:HubLoaded} = true",
      "",
      'local Players = game:GetService("Players")',
      'local RunService = game:GetService("RunService")',
      "local LocalPlayer = Players.LocalPlayer",
      "",
      "local Settings = {",
      "\tAutoFarm = false,",
      "}",
      "",
      "local Connections = {}",
      "",
      'local Library = loadstring(game:HttpGet("${3:URL}"))()',
      "",
      "task.spawn(function()",
      "\twhile getgenv().${2:HubLoaded} do",
      "\t\tif Settings.AutoFarm then",
      "\t\t\t${0}",
      "\t\tend",
      "\t\ttask.wait(0.1)",
      "\tend",
      "end)",
      "",
      "local function Cleanup()",
      "\tfor _, connection in ipairs(Connections) do",
      "\t\tconnection:Disconnect()",
      "\tend",
      "\ttable.clear(Connections)",
      "\tgetgenv().${2:HubLoaded} = nil",
      "end",
    ].join("\n"),
    detail: "A full starter file for a hub",
    group: "Hub",
    worksIn: "executor",
  },

  // From the Volt and Potassium docs
  {
    label: "fireprompt",
    body: "fireproximityprompt(${1:prompt})${0}",
    detail: "Trigger a ProximityPrompt",
    group: "Executor",
    worksIn: "executor",
  },
  {
    label: "clickdetector",
    body: "fireclickdetector(${1:detector})${0}",
    detail: "Trigger a ClickDetector",
    group: "Executor",
    worksIn: "executor",
  },
  {
    label: "touchpart",
    body: "firetouchinterest(${1:part}, ${2:otherPart}, 0)\ntask.wait()\nfiretouchinterest(${1:part}, ${2:otherPart}, 1)${0}",
    detail: "Make two parts touch",
    group: "Executor",
    worksIn: "executor",
  },
  {
    label: "identify",
    body: "local executorName, executorVersion = identifyexecutor()${0}",
    detail: "Which executor is running this",
    group: "Executor",
    worksIn: "executor",
  },
  {
    label: "ws",
    body: 'local ws = WebSocket.connect("${1:ws://localhost:8080}")\nws.OnMessage:Connect(function(message)\n\t${0}\nend)',
    detail: "Open a WebSocket and listen for messages",
    group: "Executor",
    worksIn: "executor",
  },
  {
    label: "customasset",
    body: 'local ${1:image} = getcustomasset("${2:ZenX/logo.png}")${0}',
    detail: "Use a local file as an image",
    group: "Executor",
    worksIn: "executor",
  },
  {
    label: "fpscap",
    body: "setfpscap(${1:60})${0}",
    detail: "Set the FPS cap",
    group: "Executor",
    worksIn: "executor",
  },
]

/** The services the `services` snippet and the service shortcut rank first. */
export const COMMON_SERVICES = [
  "Players",
  "ReplicatedStorage",
  "RunService",
  "UserInputService",
  "TweenService",
  "HttpService",
  "Workspace",
  "TeleportService",
  "StarterGui",
  "Lighting",
  "CoreGui",
  "VirtualUser",
  "VirtualInputManager",
  "ContextActionService",
  "CollectionService",
  "Debris",
  "SoundService",
  "MarketplaceService",
  "PathfindingService",
  "ProximityPromptService",
  "TextChatService",
  "GuiService",
  "Teams",
  "ReplicatedFirst",
  "StarterPlayer",
  "StarterPack",
]

export function serviceSnippetBody(service: string): string {
  return `local ${service} = game:GetService("${service}")\${0}`
}
