import { CompletionContext, type CompletionResult } from "@codemirror/autocomplete"
import { ensureSyntaxTree } from "@codemirror/language"
import { EditorState, type Transaction } from "@codemirror/state"
import type { EditorView } from "@codemirror/view"
import { afterAll, describe, expect, it } from "vitest"

import { checkSyntax, closeSyntaxEngine } from "@/worker/syntaxCheck"

import { luauCompletions } from "./completions"
import { collectProblems } from "./diagnostics"
import { EXECUTOR_FUNCTIONS, type ExecutorChoice } from "./executorApi"
import { executorFacet } from "./facets"
import { insertNewlineAndEnd } from "./keys"
import { luauLanguage } from "./luauLanguage"
import { SNIPPETS } from "./snippets"

afterAll(() => closeSyntaxEngine())

/** The snippet as it reads after insertion with every blank left as its placeholder. */
function expand(body: string): string {
  return body.replace(/\$\{\d+:([^}]*)\}/g, "$1").replace(/\$\{\d*\}/g, "").replace(/\t/g, "    ")
}

describe("snippets", () => {
  it("has 78 snippets with unique names", () => {
    const labels = SNIPPETS.map((snippet) => snippet.label)
    expect(labels).toHaveLength(78)
    expect(new Set(labels).size).toBe(labels.length)
  })

  it("never uses template syntax that CodeMirror reads differently", () => {
    for (const snippet of SNIPPETS) {
      expect(snippet.body, snippet.label).not.toMatch(/#\{|\\/)
      // ${60} is an empty blank number 60, not the text 60: defaults need ${1:60}.
      expect(snippet.body, snippet.label).not.toMatch(/\$\{\d{2,}\}/)
    }
  })

  it.each(SNIPPETS.map((snippet) => [snippet.label, snippet.body]))("%s is valid Luau", async (_label, body) => {
    const code = expand(body)
    let result = await checkSyntax(code, "LuaU")
    if (result.target.error) {
      // Expressions like Vector3.new(...) are fine once assigned.
      result = await checkSyntax(`local _ = ${code}`, "LuaU")
    }
    expect(result.target.error).toBe("")
  }, 30000)

  it("puts the loadstring cursor on URL", () => {
    const loadstring = SNIPPETS.find((snippet) => snippet.label === "loadstring")
    expect(loadstring?.body).toBe('loadstring(game:HttpGet("${1:URL}"))()${0}')
  })
})

async function complete(doc: string, executor: ExecutorChoice = "any", explicit = false): Promise<CompletionResult | null> {
  const state = EditorState.create({ doc, extensions: [luauLanguage, executorFacet.of(executor)] })
  ensureSyntaxTree(state, state.doc.length, 5000)
  return luauCompletions(new CompletionContext(state, state.doc.length, explicit))
}

function labels(result: CompletionResult | null): string[] {
  return result?.options.map((option) => option.label) ?? []
}

describe("completions", () => {
  it("offers the loadstring snippet", async () => {
    const result = await complete("loadst")
    const snippet = result?.options.find((option) => option.label === "loadstring" && option.type === "snippet")
    expect(snippet).toBeDefined()
  })

  it("offers services inside GetService", async () => {
    const result = await complete('local t = game:GetService("Twe')
    expect(labels(result)).toContain("TweenService")
    expect(result?.from).toBe('local t = game:GetService("'.length)
  })

  it("offers creatable classes inside Instance.new", async () => {
    expect(labels(await complete('Instance.new("Par'))).toContain("Part")
  })

  it("offers enums and enum items", async () => {
    expect(labels(await complete("Enum.Key"))).toContain("KeyCode")
    expect(labels(await complete("Enum.KeyCode."))).toContain("LeftShift")
  })

  it("offers library members", async () => {
    expect(labels(await complete("math."))).toContain("clamp")
    expect(labels(await complete("task."))).toContain("wait")
    expect(labels(await complete("crypt."))).toContain("base64encode")
    const debug = labels(await complete("debug."))
    expect(debug).toContain("traceback")
    expect(debug).toContain("getupvalues")
  })

  it("offers methods after a colon", async () => {
    const methods = labels(await complete("workspace:"))
    expect(methods).toContain("FindFirstChild")
    expect(methods).toContain("Connect")
  })

  it("hides the other executor's functions", async () => {
    expect(labels(await complete("isrbx", "any"))).toContain("isrbxactive")
    expect(labels(await complete("isrbx", "volt"))).not.toContain("isrbxactive")
    expect(labels(await complete("iswind", "volt"))).toContain("iswindowactive")
  })

  it("offers the service shortcut at the start of a line", async () => {
    const result = await complete("TweenServ")
    const shortcut = result?.options.find((option) => option.label === "TweenService" && option.detail?.includes("GetService"))
    expect(shortcut).toBeDefined()
    const midLine = await complete("print(TweenServ")
    expect(midLine?.options.find((option) => option.detail?.includes("GetService"))).toBeUndefined()
  })

  it("stays quiet in comments and after a finished keyword", async () => {
    expect(await complete("-- loadst")).toBeNull()
    expect(await complete("if a then\nend")).toBeNull()
    expect(labels(await complete("if"))).toEqual(["if"])
  })

  it("offers names from the script", async () => {
    expect(labels(await complete("local AutoFarmEnabled = true\nAutoF"))).toContain("AutoFarmEnabled")
  })
})

describe("executor list", () => {
  it("has unique names and pairs that point at each other", () => {
    const names = EXECUTOR_FUNCTIONS.map((fn) => fn.name)
    expect(new Set(names).size).toBe(names.length)
    for (const fn of EXECUTOR_FUNCTIONS) {
      if (!fn.other) continue
      const other = EXECUTOR_FUNCTIONS.find((item) => item.name === fn.other)
      expect(other?.other, fn.name).toBe(fn.name)
      expect(other?.on).not.toBe(fn.on)
    }
  })
})

function pressEnter(doc: string, cursor = doc.length): { doc: string; cursor: number } | null {
  let state = EditorState.create({ doc, selection: { anchor: cursor }, extensions: [luauLanguage] })
  const view = {
    get state() {
      return state
    },
    dispatch(tr: Transaction) {
      state = tr.state
    },
  } as unknown as EditorView
  if (!insertNewlineAndEnd(view)) return null
  return { doc: state.doc.toString(), cursor: state.selection.main.head }
}

describe("auto end on Enter", () => {
  it("closes a function", () => {
    const result = pressEnter("local function f()")
    expect(result?.doc).toBe("local function f()\n  \nend")
    expect(result?.cursor).toBe("local function f()\n  ".length)
  })

  it("closes an if and keeps the indent", () => {
    expect(pressEnter("\tif x then")?.doc).toBe("\tif x then\n\t  \n\tend")
  })

  it("puts end before a closing bracket", () => {
    const doc = "task.spawn(function())"
    expect(pressEnter(doc, doc.length - 1)?.doc).toBe("task.spawn(function()\n  \nend)")
  })

  it("closes repeat with until", () => {
    expect(pressEnter("repeat")?.doc).toBe("repeat\n  \nuntil ")
  })

  it("does nothing when the block already has its end", () => {
    expect(pressEnter("if x then\nend", "if x then".length)).toBeNull()
  })

  it("does nothing in the middle of a line or on a plain line", () => {
    expect(pressEnter("if x then print(1)", 3)).toBeNull()
    expect(pressEnter("print(1)")).toBeNull()
  })
})

describe("collectProblems with the parser", () => {
  const check = checkSyntax

  it("returns nothing for a valid script", async () => {
    expect(await collectProblems('print("hi")\n', { executor: "any", version: "LuaU", check })).toEqual([])
  })

  it("marks Luau-only syntax on a Lua 5.1 target", async () => {
    const problems = await collectProblems("local x = 1\nx += 1\n", { executor: "any", version: "Lua51", check })
    expect(problems.map((problem) => problem.code)).toEqual(["luau-only"])
  })

  it("keeps one error for a missing end, not two", async () => {
    const problems = await collectProblems("local function f()\n\tprint(1)\n", { executor: "any", version: "LuaU", check })
    expect(problems.map((problem) => problem.code)).toEqual(["missing-end"])
  })

  it("adds parser warnings", async () => {
    const problems = await collectProblems("local a = 1, 2\n", { executor: "any", version: "LuaU", check })
    expect(problems.map((problem) => problem.code)).toEqual(["value-count"])
  })

  it("adds a parser error the rules can't see", async () => {
    const problems = await collectProblems("local = 5\n", { executor: "any", version: "LuaU", check })
    expect(problems.some((problem) => problem.severity === "error")).toBe(true)
  })
})
