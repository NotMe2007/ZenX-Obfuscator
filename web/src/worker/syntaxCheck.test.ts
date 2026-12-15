import { afterAll, describe, expect, it } from "vitest"

import { checkSyntax, closeSyntaxEngine } from "./syntaxCheck"

afterAll(() => closeSyntaxEngine())

describe("checkSyntax", () => {
  it("accepts a valid script", async () => {
    const result = await checkSyntax('local x = 1\nprint(x)\n', "LuaU")
    expect(result.target.error).toBe("")
  }, 30000)

  it("reports a missing end with a position", async () => {
    const result = await checkSyntax("local function f()\n  print(1)\n", "LuaU")
    expect(result.target.error).toMatch(/Parsing Error at Position \d+:\d+/)
  }, 30000)

  it("reports an unterminated string", async () => {
    const result = await checkSyntax('print("hi)\n', "LuaU")
    expect(result.target.error).toMatch(/Lexing Error at Position 1:\d+, Unterminated String/)
  }, 30000)

  it("tells Luau-only syntax apart on a Lua 5.1 target", async () => {
    const result = await checkSyntax("local x = 1\nx += 1\n", "Lua51")
    expect(result.target.error).not.toBe("")
    expect(result.luau?.error).toBe("")
  }, 30000)

  it("collects parser warnings", async () => {
    const result = await checkSyntax("local a = 1, 2\n", "LuaU")
    expect(result.target.error).toBe("")
    expect(result.target.warnings.join("\n")).toMatch(/assigning 2 values to 1 variable/)
  }, 30000)
})
