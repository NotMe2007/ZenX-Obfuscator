// Puts the fast rule checks and the parser check together into one list.
import type { LuaVersion } from "@/lib/prometheusTypes"
import type { SyntaxCheckResult } from "@/worker/syntaxCheck"

import type { ExecutorChoice } from "./executorApi"
import { parserProblem } from "./explain"
import { lineAndColumn, offsetAt, type Problem } from "./problems"
import { runRules } from "./rules"

export type SyntaxChecker = (source: string, version: LuaVersion) => Promise<SyntaxCheckResult>

export interface CollectOptions {
  executor: ExecutorChoice
  version: LuaVersion
  /** The parser check; leave out to run only the fast rules. */
  check?: SyntaxChecker
}

// Parser errors that usually follow from a problem the rules already marked
// more precisely (a missing end or bracket shows up at the end of the script).
const CONSEQUENCES = new Set(["expected-end", "unexpected-eof", "extra-end", "not-a-statement", "parse-error"])

// Above this size the parser check takes too long to run while typing.
export const MAX_LIVE_PARSE = 600_000

function warningProblems(source: string, warnings: string[]): Problem[] {
  const problems: Problem[] = []
  for (const warning of warnings) {
    const match = /Warning at Position (\d+):(\d+), ([\s\S]*)$/.exec(warning)
    if (!match) continue
    const from = offsetAt(source, Number(match[1]), Number(match[2]))
    const lineEnd = source.indexOf("\n", from)
    problems.push({
      from,
      to: lineEnd === -1 ? source.length : lineEnd,
      severity: "warning",
      code: "value-count",
      message: match[3].trim().replace(/^./, (c) => c.toUpperCase()),
    })
  }
  return problems
}

export function mergeParserResult(source: string, version: LuaVersion, rules: Problem[], result: SyntaxCheckResult): Problem[] {
  const problems = [...rules]
  problems.push(...warningProblems(source, result.target.warnings))
  if (!result.target.error) return sortProblems(problems)

  const parsed = parserProblem(source, result.target.error)
  if (!parsed) {
    problems.push({ from: 0, to: Math.min(1, source.length), severity: "error", code: "parse-error", message: result.target.error.split("\n")[0] })
    return sortProblems(problems)
  }

  if (version === "Lua51" && result.luau && result.luau.error === "") {
    problems.push({ ...parsed, code: "luau-only", message: "Luau-only syntax, but the target is Lua 5.1", fix: undefined, data: {} })
    return sortProblems(problems)
  }

  const ruleErrors = rules.filter((problem) => problem.severity === "error")
  if (ruleErrors.length > 0) {
    const parsedLine = lineAndColumn(source, parsed.from).line
    const sameLine = ruleErrors.some((problem) => lineAndColumn(source, problem.from).line === parsedLine)
    const atStart = /Position 0:0/.test(result.target.error)
    if (sameLine || atStart || CONSEQUENCES.has(parsed.code)) return sortProblems(problems)
  }
  problems.push(parsed)
  return sortProblems(problems)
}

function sortProblems(problems: Problem[]): Problem[] {
  return problems.sort((a, b) => a.from - b.from || a.to - b.to)
}

/** Every problem in the script: rules first, then the parser if given. */
export async function collectProblems(source: string, options: CollectOptions): Promise<Problem[]> {
  const rules = runRules(source, { executor: options.executor })
  if (!options.check || source.length > MAX_LIVE_PARSE) return rules
  let result: SyntaxCheckResult
  try {
    result = await options.check(source, options.version)
  } catch {
    // The checker failed to start (old browser, blocked Wasm): keep the rule results.
    return rules
  }
  return mergeParserResult(source, options.version, rules, result)
}
