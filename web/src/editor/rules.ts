// Checks that run on every edit, without the parser: missing `end`s, habits
// from other languages, obfuscator limits, executor support, old Roblox
// functions and typos in well-known names. Each returns Problems whose
// `code` has a card in explain.ts.
import { analyzeBlocks, closerFor, closerInsertPosition } from "./blocks"
import { availableOn, EXECUTOR_LABELS, type ExecutorChoice, findExecutorFunction } from "./executorApi"
import { lex, significant, startsLine, type Token } from "./lexer"
import { BASE_FUNCTIONS } from "./luauStd"
import { BUILTIN_NAMES } from "./luauLanguage"
import { lineAndColumn, type Problem } from "./problems"

export interface RuleOptions {
  executor: ExecutorChoice
}

interface Context {
  source: string
  /** Every token, comments included. */
  all: Token[]
  /** Tokens without comments. */
  tokens: Token[]
  /** Names the script declares itself (locals, functions, parameters, assigned globals). */
  declared: Set<string>
}

function prevToken(tokens: Token[], index: number): Token | undefined {
  return tokens[index - 1]
}

function nextToken(tokens: Token[], index: number): Token | undefined {
  return tokens[index + 1]
}

function isMemberAccess(tokens: Token[], index: number): boolean {
  const prev = prevToken(tokens, index)
  return prev?.kind === "op" && (prev.text === "." || prev.text === ":")
}

function collectDeclared(tokens: Token[]): Set<string> {
  const declared = new Set<string>()
  for (let i = 0; i < tokens.length; i += 1) {
    const token = tokens[i]
    if (token.kind === "keyword" && (token.text === "local" || token.text === "for")) {
      // local a, b = ...  /  local function f  /  for k, v in
      for (let j = i + 1; j < tokens.length; j += 1) {
        const t = tokens[j]
        if (t.kind === "keyword" && t.text === "function") continue
        if (t.kind === "name") declared.add(t.text)
        else if (!(t.kind === "op" && (t.text === "," || t.text === ":" || t.text === "<" || t.text === ">"))) break
        // Skip a type annotation after `:`.
        if (t.kind === "op" && t.text === ":") j += 1
      }
    } else if (token.kind === "keyword" && token.text === "function") {
      let j = i + 1
      const name = tokens[j]
      if (name?.kind === "name") declared.add(name.text)
      while (j < tokens.length && !(tokens[j].kind === "op" && tokens[j].text === "(")) j += 1
      for (j += 1; j < tokens.length; j += 1) {
        const t = tokens[j]
        if (t.kind === "op" && t.text === ")") break
        if (t.kind === "name" && !(tokens[j - 1]?.kind === "op" && tokens[j - 1].text === ":")) declared.add(t.text)
      }
    } else if (token.kind === "name" && !isMemberAccess(tokens, i)) {
      const next = nextToken(tokens, i)
      if (next?.kind === "op" && (next.text === "=" || next.text === ",")) declared.add(token.text)
    }
  }
  return declared
}

function blockProblems(ctx: Context): Problem[] {
  const problems: Problem[] = []
  const { unclosed, extra } = analyzeBlocks(ctx.source, ctx.tokens)
  for (const opener of unclosed) {
    const closer = closerFor(opener.kind)
    const insertAt = closerInsertPosition(ctx.source, opener)
    const lineStart = ctx.source.lastIndexOf("\n", opener.token.from - 1) + 1
    const indent = /^[ \t]*/.exec(ctx.source.slice(lineStart))?.[0] ?? ""
    problems.push({
      from: opener.token.from,
      to: opener.token.to,
      severity: "error",
      code: "missing-end",
      message: `This ${opener.kind} on line ${opener.line} has no ${closer}`,
      data: { kind: opener.kind, line: String(opener.line), closer },
      // `until` needs a condition only the author knows, so no Fix for repeat.
      fix:
        closer === "end"
          ? { label: "Add end", changes: [{ from: insertAt, to: insertAt, insert: `\n${indent}end` }] }
          : undefined,
    })
  }
  for (const token of extra) {
    problems.push({
      from: token.from,
      to: token.to,
      severity: "error",
      code: "extra-end",
      message: `This ${token.text} has nothing to close`,
      data: { closer: token.text, line: String(token.line) },
    })
  }
  return problems
}

function unterminatedProblems(ctx: Context): Problem[] {
  const problems: Problem[] = []
  for (const token of ctx.all) {
    if (!token.unterminated) continue
    if (token.kind === "comment") {
      problems.push({
        from: token.from,
        to: Math.min(token.to, token.from + 4),
        severity: "error",
        code: "unterminated-comment",
        message: "This comment block is never closed",
      })
    } else if (token.kind === "string") {
      const long = token.text.startsWith("[")
      problems.push({
        from: token.from,
        to: long ? token.from + 2 : token.to,
        severity: "error",
        code: long ? "unterminated-long-string" : "unterminated-string",
        message: "This text is missing its closing quote",
        data: { quote: token.text[0] },
        fix: long
          ? undefined
          : { label: `Close with ${token.text[0]}`, changes: [{ from: token.to, to: token.to, insert: token.text[0] }] },
      })
    }
  }
  return problems
}

const PAIRS: Record<string, string> = { "(": ")", "{": "}", "[": "]" }

function bracketProblems(ctx: Context): Problem[] {
  const problems: Problem[] = []
  const stack: Token[] = []
  for (const token of ctx.tokens) {
    if (token.kind !== "op") continue
    if (token.text in PAIRS) {
      stack.push(token)
    } else if (token.text === ")" || token.text === "}" || token.text === "]") {
      const open = stack.pop()
      if (!open) {
        problems.push({
          from: token.from,
          to: token.to,
          severity: "error",
          code: "extra-bracket",
          message: `This ${token.text} has no opening ${Object.keys(PAIRS).find((key) => PAIRS[key] === token.text)}`,
          data: { bracket: token.text },
        })
      } else if (PAIRS[open.text] !== token.text) {
        problems.push({
          from: token.from,
          to: token.to,
          severity: "error",
          code: "wrong-bracket",
          message: `Expected ${PAIRS[open.text]} to close the ${open.text} on line ${open.line}, found ${token.text}`,
          data: { expected: PAIRS[open.text], found: token.text, open: open.text, line: String(open.line) },
          fix: {
            label: `Use ${PAIRS[open.text]}`,
            changes: [{ from: token.from, to: token.to, insert: PAIRS[open.text] }],
          },
        })
      }
    }
  }
  for (const open of stack) {
    problems.push({
      from: open.from,
      to: open.to,
      severity: "error",
      code: "unclosed-bracket",
      message: `This ${open.text} is never closed`,
      data: { open: open.text, close: PAIRS[open.text], line: String(open.line) },
    })
  }
  return problems
}

const NIL_WORDS = new Set(["null", "undefined", "None", "nullptr"])
const DECLARE_WORDS = new Set(["let", "var", "const"])
// `until` is left out: its condition has no `then`/`do` to end it.
const CONDITION_STARTS = new Set(["if", "elseif", "while"])
const OPENING = new Set(["(", "{", "["])
const CLOSING = new Set([")", "}", "]"])

function habitProblems(ctx: Context): Problem[] {
  const problems: Problem[] = []
  const { tokens, source, declared } = ctx
  // Bracket depth where each open `if`/`while` condition started.
  const conditions: number[] = []
  let depth = 0

  for (let i = 0; i < tokens.length; i += 1) {
    const token = tokens[i]
    const prev = prevToken(tokens, i)
    const next = nextToken(tokens, i)

    if (token.kind === "keyword" && CONDITION_STARTS.has(token.text)) {
      // `local x = if a then b else c` is an expression, not a statement; skip it.
      if (!(prev?.kind === "op" && prev.text === "=")) conditions.push(depth)
    } else if (token.kind === "keyword" && (token.text === "then" || token.text === "do")) {
      if (conditions.length > 0 && conditions[conditions.length - 1] === depth) conditions.pop()
    } else if (token.kind === "keyword" && token.text === "function") {
      // A function inside a condition has its own statements.
      conditions.length = 0
    } else if (token.kind === "op" && OPENING.has(token.text)) {
      depth += 1
    } else if (token.kind === "op" && CLOSING.has(token.text)) {
      depth = Math.max(0, depth - 1)
    }

    if (token.kind === "op") {
      switch (token.text) {
        case "!=":
          problems.push({
            from: token.from,
            to: token.to,
            severity: "error",
            code: "not-equal",
            message: "Lua writes not-equal as ~=",
            fix: { label: "Use ~=", changes: [{ from: token.from, to: token.to, insert: "~=" }] },
          })
          break
        case "&&":
        case "||": {
          const word = token.text === "&&" ? "and" : "or"
          problems.push({
            from: token.from,
            to: token.to,
            severity: "error",
            code: "logic-operator",
            message: `Lua writes ${token.text} as ${word}`,
            data: { op: token.text, word },
            fix: { label: `Use ${word}`, changes: [{ from: token.from, to: token.to, insert: word }] },
          })
          break
        }
        case "!": {
          problems.push({
            from: token.from,
            to: token.to,
            severity: "error",
            code: "not-operator",
            message: "Lua writes !x as not x",
            fix: { label: "Use not", changes: [{ from: token.from, to: token.to, insert: "not " }] },
          })
          break
        }
        case "++": {
          const target = prev?.kind === "name" ? prev : next?.kind === "name" ? next : undefined
          problems.push({
            from: token.from,
            to: token.to,
            severity: "error",
            code: "increment",
            message: "Lua has no ++, use += 1",
            data: { name: target?.text ?? "x" },
            fix:
              target && target === prev
                ? { label: "Use += 1", changes: [{ from: token.from, to: token.to, insert: " += 1" }] }
                : undefined,
          })
          break
        }
        case "//": {
          if (startsLine(source, token)) {
            const lineEnd = source.indexOf("\n", token.from)
            problems.push({
              from: token.from,
              to: lineEnd === -1 ? source.length : lineEnd,
              severity: "error",
              code: "slash-comment",
              message: "Lua comments start with --",
              fix: { label: "Use --", changes: [{ from: token.from, to: token.to, insert: "--" }] },
            })
          }
          break
        }
        case "=": {
          const inCondition = conditions.length > 0 && conditions[conditions.length - 1] === depth
          if (inCondition && prev && (prev.kind !== "op" || prev.text === ")" || prev.text === "]")) {
            problems.push({
              from: token.from,
              to: token.to,
              severity: "error",
              code: "assign-in-condition",
              message: "Use == to compare",
              fix: { label: "Use ==", changes: [{ from: token.from, to: token.to, insert: "==" }] },
            })
          }
          break
        }
        case "+": {
          const stringSide =
            (prev?.kind === "string" && !prev.text.startsWith("`")) || (next?.kind === "string" && !next.text.startsWith("`"))
          if (stringSide) {
            problems.push({
              from: token.from,
              to: token.to,
              severity: "warning",
              code: "string-plus",
              message: "Join text with .. not +",
              fix: { label: "Use ..", changes: [{ from: token.from, to: token.to, insert: ".." }] },
            })
          }
          break
        }
      }
      continue
    }

    if (token.kind === "keyword" && token.text === "else" && next?.kind === "keyword" && next.text === "if" && next.line === token.line) {
      problems.push({
        from: token.from,
        to: next.to,
        severity: "info",
        code: "else-if",
        message: "else if opens a new if that needs its own end; elseif doesn't",
        fix: { label: "Use elseif", changes: [{ from: token.from, to: next.to, insert: "elseif" }] },
      })
      continue
    }

    if (token.kind !== "name" || isMemberAccess(tokens, i)) continue

    if (NIL_WORDS.has(token.text) && !declared.has(token.text)) {
      problems.push({
        from: token.from,
        to: token.to,
        severity: "warning",
        code: "nil-word",
        message: `Lua has no ${token.text}, use nil`,
        data: { word: token.text },
        fix: { label: "Use nil", changes: [{ from: token.from, to: token.to, insert: "nil" }] },
      })
    } else if (token.text === "this" && !declared.has("this") && next?.kind === "op" && (next.text === "." || next.text === ":")) {
      problems.push({
        from: token.from,
        to: token.to,
        severity: "warning",
        code: "this-self",
        message: "Lua methods use self, not this",
        fix: { label: "Use self", changes: [{ from: token.from, to: token.to, insert: "self" }] },
      })
    } else if (
      DECLARE_WORDS.has(token.text) &&
      !declared.has(token.text) &&
      startsLine(source, token) &&
      next?.kind === "name" &&
      next.line === token.line
    ) {
      problems.push({
        from: token.from,
        to: token.to,
        severity: "error",
        code: "declare-word",
        message: `Lua declares variables with local, not ${token.text}`,
        data: { word: token.text },
        fix: { label: "Use local", changes: [{ from: token.from, to: token.to, insert: "local" }] },
      })
    } else if (token.text === "console" && !declared.has("console") && next?.text === "." && tokens[i + 2]?.text === "log") {
      const end = tokens[i + 2].to
      problems.push({
        from: token.from,
        to: end,
        severity: "warning",
        code: "console-log",
        message: "Lua prints with print()",
        fix: { label: "Use print", changes: [{ from: token.from, to: end, insert: "print" }] },
      })
    }
  }
  return problems
}

function limitProblems(ctx: Context): Problem[] {
  const problems: Problem[] = []
  const { tokens } = ctx
  for (let i = 0; i < tokens.length; i += 1) {
    const token = tokens[i]
    if (token.kind !== "name" || isMemberAccess(tokens, i)) continue
    const open = nextToken(tokens, i)
    if (open?.text !== "(") continue
    const arg = tokens[i + 2]

    if (token.text === "setfenv" && arg?.kind === "number" && (arg.text === "1" || arg.text === "2")) {
      problems.push({
        from: token.from,
        to: tokens[i + 3]?.to ?? arg.to,
        severity: "warning",
        code: "setfenv-running",
        message: `setfenv(${arg.text}, ...) changes a running function, which the obfuscator doesn't support`,
        data: { level: arg.text },
      })
    } else if (token.text === "module" && !ctx.declared.has("module")) {
      problems.push({
        from: token.from,
        to: token.to,
        severity: "warning",
        code: "module-call",
        message: "module(...) isn't supported by the obfuscator",
      })
    } else if ((token.text === "loadstring" || token.text === "load") && arg?.kind === "string") {
      problems.push({
        from: arg.from,
        to: arg.to,
        severity: "info",
        code: "runtime-code",
        message: "Code inside this text won't be obfuscated",
      })
    }
  }
  // debug.getinfo / getlocal / getupvalue on the script's own functions.
  for (let i = 0; i < tokens.length - 2; i += 1) {
    const token = tokens[i]
    if (token.text !== "debug" || tokens[i + 1].text !== ".") continue
    const member = tokens[i + 2].text
    if (member === "getinfo" || member === "getlocal" || member === "getupvalue" || member === "setupvalue" || member === "sethook") {
      problems.push({
        from: token.from,
        to: tokens[i + 2].to,
        severity: "info",
        code: "debug-introspection",
        message: `debug.${member} sees the obfuscated code, not yours`,
        data: { member },
      })
    }
  }
  return problems
}

const DEPRECATED: Record<string, string> = {
  wait: "task.wait",
  spawn: "task.spawn",
  delay: "task.delay",
  Wait: "task.wait",
  Spawn: "task.spawn",
  Delay: "task.delay",
}

function deprecatedProblems(ctx: Context): Problem[] {
  const problems: Problem[] = []
  const { tokens } = ctx
  for (let i = 0; i < tokens.length; i += 1) {
    const token = tokens[i]
    const replacement = DEPRECATED[token.text]
    if (!replacement || token.kind !== "name" || isMemberAccess(tokens, i) || ctx.declared.has(token.text)) continue
    if (nextToken(tokens, i)?.text !== "(") continue
    problems.push({
      from: token.from,
      to: token.to,
      severity: "info",
      code: "deprecated-global",
      message: `${token.text}() is old, ${replacement}() is better`,
      data: { name: token.text, replacement },
      fix: { label: `Use ${replacement}`, changes: [{ from: token.from, to: token.to, insert: replacement }] },
    })
  }
  return problems
}

function executorProblems(ctx: Context, executor: ExecutorChoice): Problem[] {
  if (executor === "any") return []
  const problems: Problem[] = []
  const { tokens } = ctx
  for (let i = 0; i < tokens.length; i += 1) {
    const token = tokens[i]
    if (token.kind !== "name" || ctx.declared.has(token.text)) continue
    let name = token.text
    let to = token.to
    // Library members like debug.getregistry or raknet.add_receive_hook.
    if (tokens[i + 1]?.text === "." && tokens[i + 2]?.kind === "name") {
      const full = `${name}.${tokens[i + 2].text}`
      if (findExecutorFunction(full)) {
        name = full
        to = tokens[i + 2].to
      }
    }
    if (isMemberAccess(tokens, i)) continue
    const fn = findExecutorFunction(name)
    if (!fn || availableOn(fn, executor)) continue
    const label = EXECUTOR_LABELS[executor]
    problems.push({
      from: token.from,
      to,
      severity: "warning",
      code: "executor-missing",
      message: fn.other ? `${label} calls this ${fn.other}` : `${label} doesn't have ${name}`,
      data: { name, executor: label, other: fn.other ?? "" },
      fix: fn.other ? { label: `Use ${fn.other}`, changes: [{ from: token.from, to, insert: fn.other }] } : undefined,
    })
  }
  return problems
}

// Typos in names everyone uses: pirnt -> print.
const WELL_KNOWN = [
  ...new Set([
    ...BASE_FUNCTIONS.map((entry) => entry.name),
    ...BUILTIN_NAMES,
    "getgenv",
  ]),
].filter((name) => name.length >= 4)

// Real globals that look like typos of the names above.
const ALSO_VALID = ["Game", "Workspace", "Wait", "Spawn", "Delay", "Version", "Stats", "ElapsedTime", "LoadLibrary", "printidentity"]

function editDistance(a: string, b: string, limit: number): number {
  if (Math.abs(a.length - b.length) > limit) return limit + 1
  const row = Array.from({ length: b.length + 1 }, (_, j) => j)
  for (let i = 1; i <= a.length; i += 1) {
    let prevDiag = row[0]
    row[0] = i
    let rowMin = row[0]
    for (let j = 1; j <= b.length; j += 1) {
      const temp = row[j]
      const cost = a[i - 1] === b[j - 1] ? 0 : 1
      row[j] = Math.min(row[j] + 1, row[j - 1] + 1, prevDiag + cost)
      // Swapped neighbours (pirnt) count as one edit.
      if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) {
        row[j] = Math.min(row[j], prevDiag)
      }
      prevDiag = temp
      rowMin = Math.min(rowMin, row[j])
    }
    if (rowMin > limit) return limit + 1
  }
  return row[b.length]
}

function typoProblems(ctx: Context): Problem[] {
  const problems: Problem[] = []
  const { tokens } = ctx
  const known = new Set([...WELL_KNOWN, ...ALSO_VALID])
  for (let i = 0; i < tokens.length; i += 1) {
    const token = tokens[i]
    if (token.kind !== "name" || token.text.length < 4 || known.has(token.text)) continue
    if (isMemberAccess(tokens, i) || ctx.declared.has(token.text) || findExecutorFunction(token.text)) continue
    const next = nextToken(tokens, i)
    if (!(next?.text === "(" || next?.text === "." || next?.text === ":")) continue
    const match = WELL_KNOWN.find((name) => name.toLowerCase() !== token.text.toLowerCase() && editDistance(token.text, name, 1) <= 1)
      ?? WELL_KNOWN.find((name) => name.toLowerCase() === token.text.toLowerCase())
    if (!match) continue
    problems.push({
      from: token.from,
      to: token.to,
      severity: "warning",
      code: "typo",
      message: `Nothing called ${token.text}. Did you mean ${match}?`,
      data: { name: token.text, suggestion: match },
      fix: { label: `Use ${match}`, changes: [{ from: token.from, to: token.to, insert: match }] },
    })
  }
  return problems
}

/** Every check that needs no parser. Fast enough to run on each edit. */
export function runRules(source: string, options: RuleOptions = { executor: "any" }): Problem[] {
  const all = lex(source)
  const tokens = significant(all)
  const ctx: Context = { source, all, tokens, declared: collectDeclared(tokens) }
  const blocks = blockProblems(ctx)
  const problems = [
    ...unterminatedProblems(ctx),
    ...blocks,
    ...bracketProblems(ctx),
    ...habitProblems(ctx),
    ...limitProblems(ctx),
    ...deprecatedProblems(ctx),
    ...executorProblems(ctx, options.executor),
    ...typoProblems(ctx),
  ]
  // `else if` is only worth a tip when a block is missing its end.
  const hasMissingEnd = blocks.some((problem) => problem.code === "missing-end")
  return problems
    .filter((problem) => problem.code !== "else-if" || hasMissingEnd)
    .sort((a, b) => a.from - b.from)
}

/** "line 12" for messages. */
export function lineLabel(source: string, offset: number): string {
  return `line ${lineAndColumn(source, offset).line}`
}
