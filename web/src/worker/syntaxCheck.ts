// Checks a script's syntax with the same Prometheus parser the obfuscator
// uses, so "no errors here" means "Obfuscate will parse it". One Lua engine
// stays alive between checks: making a new one costs more than parsing.
import glueWasmUrl from "wasmoon/dist/glue.wasm?url"

import type { LuaVersion } from "@/lib/prometheusTypes"
import { bootstrapLua, getLuaFactoryConstructor, resolveWasmUri } from "./prometheusRunner"

export interface SyntaxResult {
  /** The parser's error message, or "" when the script parses. */
  error: string
  /** Parser warnings, such as "assigning 2 values to 1 variable". */
  warnings: string[]
}

export interface SyntaxCheckResult {
  target: SyntaxResult
  /** Only when the target is Lua51 and it failed: does the script parse as Luau? */
  luau?: SyntaxResult
}

const SETUP_LUA = `
_G.arg = _G.arg or {}
${bootstrapLua}

if not math.log10 then
  math.log10 = function(value)
    return math.log(value, 10)
  end
end

local logger = require("logger")
local warnings = {}
logger.logLevel = logger.LogLevel.Warn
logger.logCallback = function() end
logger.debugCallback = function() end
logger.warnCallback = function(...)
  local parts = {}
  for i = 1, select("#", ...) do
    parts[#parts + 1] = tostring(select(i, ...))
  end
  warnings[#warnings + 1] = table.concat(parts, " ")
end
logger.errorCallback = function(...)
  local parts = {}
  for i = 1, select("#", ...) do
    parts[#parts + 1] = tostring(select(i, ...))
  end
  error(table.concat(parts, " "), 0)
end

local Parser = require("prometheus.parser")

-- Returns one string: the error (or ""), then each warning, split by the
-- ASCII record separator (char 30), not NUL: wasmoon cuts strings at NUL.
-- A plain string crosses into JavaScript more cheaply than a table.
function __zenxCheck(code, version)
  warnings = {}
  local parser = Parser:new({ luaVersion = version })
  local ok, err = pcall(parser.parse, parser, code, "script.lua")
  local parts = { ok and "" or tostring(err) }
  for i = 1, #warnings do
    parts[#parts + 1] = warnings[i]
  end
  return table.concat(parts, string.char(30))
end
`

type Engine = Awaited<ReturnType<InstanceType<Awaited<ReturnType<typeof getLuaFactoryConstructor>>>["createEngine"]>>

let enginePromise: Promise<Engine> | null = null

async function createEngine(): Promise<Engine> {
  const LuaFactory = await getLuaFactoryConstructor()
  const engine = await new LuaFactory(resolveWasmUri(glueWasmUrl)).createEngine({ openStandardLibs: true })
  await engine.doString(SETUP_LUA)
  return engine
}

function getEngine(): Promise<Engine> {
  enginePromise ??= createEngine().catch((error) => {
    enginePromise = null
    throw error
  })
  return enginePromise
}

function normalize(result: unknown): SyntaxResult {
  const [error = "", ...warnings] = String(result ?? "").split("\x1e")
  return { error, warnings }
}

// Throw the engine away now and then: one long-lived wasmoon engine has
// crashed ("memory access out of bounds") after a few dozen parses.
const CHECKS_PER_ENGINE = 16
let checksOnEngine = 0

async function parseOnce(source: string, version: LuaVersion, retry = true): Promise<SyntaxResult> {
  if (checksOnEngine >= CHECKS_PER_ENGINE) await closeSyntaxEngine()
  const engine = await getEngine()
  checksOnEngine += 1
  try {
    const global = engine.global as unknown as { set(name: string, value: unknown): void }
    global.set("__zenxSource", source)
    global.set("__zenxVersion", version)
    return normalize(await engine.doString("return __zenxCheck(__zenxSource, __zenxVersion)"))
  } catch (error) {
    // A broken engine: start a fresh one and try once more.
    await closeSyntaxEngine()
    if (retry) return parseOnce(source, version, false)
    throw error
  }
}

export async function checkSyntax(source: string, version: LuaVersion): Promise<SyntaxCheckResult> {
  const target = await parseOnce(source, version)
  if (target.error && version === "Lua51") {
    return { target, luau: await parseOnce(source, "LuaU") }
  }
  return { target }
}

/** Frees the engine (tests call this so the process can exit). */
export async function closeSyntaxEngine(): Promise<void> {
  checksOnEngine = 0
  if (!enginePromise) return
  const pending = enginePromise
  enginePromise = null
  const engine = await pending.catch(() => null)
  try {
    engine?.global.close()
  } catch {
    // Already broken; nothing to free.
  }
}
