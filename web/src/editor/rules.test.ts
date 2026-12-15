import { describe, expect, it } from "vitest"

import { analyzeBlocks } from "./blocks"
import { cardFor, hasCard, parserProblem } from "./explain"
import { lineAndColumn } from "./problems"
import { runRules } from "./rules"

function codes(source: string, executor: "any" | "volt" | "potassium" = "any") {
  return runRules(source, { executor }).map((problem) => problem.code)
}

function applyFix(source: string, code: string): string {
  const problem = runRules(source).find((item) => item.code === code)
  if (!problem?.fix) throw new Error(`no fix for ${code}`)
  let result = source
  for (const change of [...problem.fix.changes].sort((a, b) => b.from - a.from)) {
    result = result.slice(0, change.from) + change.insert + result.slice(change.to)
  }
  return result
}

const CLEAN_HUB = `
-- a normal hub script: no problems expected
if getgenv().HubLoaded then
	return
end
getgenv().HubLoaded = true

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer
local Settings = { AutoFarm = false, Speed = 16, Name = "zenx" }
local Connections = {}

local function getRoot(character: Model?): BasePart?
	if not character then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local Library = loadstring(game:HttpGet("https://example.com/lib.lua"))()
local value = if Settings.AutoFarm then 1 else 0
local count = 10 // 3
count += 1

for index, item in ipairs({ 1, 2, 3 }) do
	if index == 2 and item ~= 3 then
		continue
	elseif index > 2 then
		break
	else
		print(\`item {item}\`)
	end
end

repeat
	task.wait(0.1)
until Settings.AutoFarm == false

table.insert(Connections, UserInputService.InputBegan:Connect(function(input, typing)
	if typing then
		return
	end
	if input.KeyCode == Enum.KeyCode.E then
		Settings.AutoFarm = not Settings.AutoFarm
	end
end))

RunService.Heartbeat:Connect(function()
	local root = getRoot(LocalPlayer.Character)
	if root and (root.Position - Vector3.zero).Magnitude > 5 then
		root.CFrame = CFrame.new(0, 5, 0)
	end
end)

local text = "a" .. tostring(value) .. [[long
text]]
print(text, Library, count)
`

describe("runRules on a clean script", () => {
  it("finds nothing in a normal hub", () => {
    expect(runRules(CLEAN_HUB)).toEqual([])
  })

  it("finds nothing with either executor picked", () => {
    expect(runRules(CLEAN_HUB, { executor: "volt" })).toEqual([])
    expect(runRules(CLEAN_HUB, { executor: "potassium" })).toEqual([])
  })
})

describe("missing and extra end", () => {
  it("points at the block the indentation says is open", () => {
    const source = "local function a()\n\tif x then\n\t\tprint(1)\nend\n\nlocal function b()\nend\n"
    const report = analyzeBlocks(source)
    expect(report.unclosed.map((opener) => [opener.kind, opener.line])).toEqual([["if", 2]])
    const problem = runRules(source).find((item) => item.code === "missing-end")
    expect(problem?.message).toBe("This if on line 2 has no end")
  })

  it("adds the end after the indented body", () => {
    const fixed = applyFix("local function a()\n\tif x then\n\t\tprint(1)\nend\n", "missing-end")
    expect(fixed).toBe("local function a()\n\tif x then\n\t\tprint(1)\n\tend\nend\n")
    expect(codes(fixed)).toEqual([])
  })

  it("reports an extra end", () => {
    expect(codes("if a then\nend\nend\n")).toEqual(["extra-end"])
  })

  it("does not count if-expressions as blocks", () => {
    expect(codes("local x = if a then 1 else 2\nprint(x)\n")).toEqual([])
  })

  it("has no Fix for repeat without until", () => {
    const problem = runRules("repeat\n\ttask.wait()\n").find((item) => item.code === "missing-end")
    expect(problem?.data?.closer).toBe("until")
    expect(problem?.fix).toBeUndefined()
  })
})

describe("habits from other languages", () => {
  it.each([
    ["if a != b then end", "not-equal", "if a ~= b then end"],
    ["if a && b then end", "logic-operator", "if a and b then end"],
    ["if a || b then end", "logic-operator", "if a or b then end"],
    ["if !a then end", "not-operator", "if not a then end"],
    ["x++", "increment", "x += 1"],
    ["// hello", "slash-comment", "-- hello"],
    ["if a = 1 then end", "assign-in-condition", "if a == 1 then end"],
    ['print("a" + b)', "string-plus", 'print("a" .. b)'],
    ["local x = null", "nil-word", "local x = nil"],
    ["this.x = 1", "this-self", "self.x = 1"],
    ["let x = 1", "declare-word", "local x = 1"],
    ["console.log(1)", "console-log", "print(1)"],
  ])("%s -> %s", (source, code, fixed) => {
    expect(codes(source)).toContain(code)
    expect(applyFix(source, code)).toBe(fixed)
  })

  it("leaves floor division alone", () => {
    expect(codes("local x = a // b")).toEqual([])
  })

  it("leaves = inside a function in a condition alone", () => {
    expect(codes("if pcall(function() local a = 1 end) then end")).toEqual([])
  })

  it("leaves a local named null alone", () => {
    expect(codes("local null = nil\nprint(null)")).toEqual([])
  })

  it("only mentions else if when an end is missing", () => {
    expect(codes("if a then\nelse if b then\nend\nend")).toEqual([])
    expect(codes("if a then\nelse if b then\nend")).toContain("else-if")
  })
})

describe("brackets and text", () => {
  it("finds an unclosed bracket", () => {
    expect(codes("print(1\n")).toEqual(["unclosed-bracket"])
  })

  it("finds a wrong closing bracket", () => {
    expect(applyFix("print(1]", "wrong-bracket")).toBe("print(1)")
  })

  it("finds an unclosed string and closes it", () => {
    expect(codes('print("hi)\n')).toContain("unterminated-string")
    expect(applyFix('local s = "hi\n', "unterminated-string")).toBe('local s = "hi"\n')
  })
})

describe("obfuscator limits", () => {
  it("warns about setfenv on a running function", () => {
    expect(codes("setfenv(1, {})")).toEqual(["setfenv-running"])
    expect(codes("setfenv(f, {})")).toEqual([])
  })

  it("warns about module()", () => {
    expect(codes('module("x", package.seeall)')).toEqual(["module-call"])
  })

  it("tips that code inside loadstring text isn't obfuscated", () => {
    expect(codes('loadstring("print(1)")()')).toEqual(["runtime-code"])
    expect(codes('loadstring(game:HttpGet("u"))()')).toEqual([])
  })
})

describe("old Roblox functions and typos", () => {
  it("suggests task.wait", () => {
    expect(applyFix("wait(1)", "deprecated-global")).toBe("task.wait(1)")
    expect(codes("task.wait(1)")).toEqual([])
    expect(codes("local function wait() end\nwait()")).toEqual([])
  })

  it("catches pirnt", () => {
    expect(applyFix("pirnt(1)", "typo")).toBe("print(1)")
  })

  it("leaves real globals and declared names alone", () => {
    expect(codes("Vector2.new(1, 2)\nUDim.new(0, 1)\nGame:GetService('Players')")).toEqual([])
    expect(codes("local function prnt() end\nprnt()")).toEqual([])
  })
})

describe("executor support", () => {
  it("is quiet with Any", () => {
    expect(codes("isrbxactive()\niswindowactive()", "any")).toEqual([])
  })

  it("offers the other executor's name", () => {
    const problems = runRules("print(isrbxactive())", { executor: "volt" })
    expect(problems.map((problem) => problem.code)).toEqual(["executor-missing"])
    expect(problems[0].fix?.changes[0].insert).toBe("iswindowactive")
  })

  it("flags Potassium-only names on Volt without a Fix", () => {
    const problems = runRules("local r = debug.getregistry()", { executor: "volt" })
    expect(problems[0]?.code).toBe("executor-missing")
    expect(problems[0]?.fix).toBeUndefined()
    expect(cardFor(problems[0]).fix).toMatch(/Any/)
  })

  it("flags Volt-only names on Potassium", () => {
    expect(codes("hookproto(a, b)", "potassium")).toEqual(["executor-missing"])
    expect(codes("hookproto(a, b)", "volt")).toEqual([])
  })
})

describe("explain cards", () => {
  it("has a card for every code the rules use", () => {
    const sources = [
      "if a then", "end", "print(1", "print(1]", 'x = "a', "--[[ open", "a != b", "a && b", "!a", "x++", "// c",
      "if a = b then end", '"a" + b', "null", "this.x", "let x", "console.log()", "setfenv(1, {})", "module()",
      'loadstring("x")', "debug.getinfo(1)", "wait()", "pirnt()", "if a then\nelse if b then\nend",
    ]
    for (const source of sources) {
      for (const problem of runRules(source, { executor: "volt" })) {
        expect(hasCard(problem.code), problem.code).toBe(true)
        expect(cardFor(problem).title).not.toMatch(/\{\w+\}/)
      }
    }
  })

  it("fills in the card's blanks", () => {
    const problem = runRules("local function f()\n\tprint(1)\n")[0]
    expect(cardFor(problem).meaning).toBe("The function that starts on line 1 is never closed.")
  })
})

describe("parser messages", () => {
  it("points a missing then at the condition", () => {
    const problem = parserProblem("while true\n  print(1)\nend\n", 'Parsing Error at Position 1:7, unexpected token <Identifier> "print", expected <Keyword> "do"')
    expect(problem?.code).toBe("missing-keyword")
    expect(problem?.fix?.changes[0]).toEqual({ from: 10, to: 10, insert: " do" })
  })

  it("moves to the unexpected token", () => {
    const source = "if x = 1 then\nend\n"
    const problem = parserProblem(source, 'Parsing Error at Position 1:4, unexpected token <Symbol> "=", expected <Keyword> "then"')
    expect(problem?.from).toBe(5)
  })

  it("maps lexer errors", () => {
    expect(parserProblem('print("hi)', "Lexing Error at Position 1:11, Unterminated String")?.code).toBe("unterminated-string")
    expect(parserProblem("x = 1e", "Lexing Error at Position 1:7, Expected a Valid Exponent!")?.code).toBe("bad-number")
  })

  it("maps an extra end", () => {
    const source = "if a then\nprint(1)\nend\nend\n"
    const problem = parserProblem(source, 'Parsing Error at Position 3:1, unexpected token <Keyword> "end", expected <Eof>')
    expect(problem?.code).toBe("extra-end")
    expect(lineAndColumn(source, problem?.from ?? 0).line).toBe(4)
  })

  it("returns null for a message without a position", () => {
    expect(parserProblem("x", "something broke")).toBeNull()
  })
})
