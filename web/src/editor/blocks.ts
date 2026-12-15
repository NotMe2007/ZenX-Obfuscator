// Finds blocks that are missing their `end` (or `until`) and stray extra
// `end`s. Lua matches `end` to the nearest open block, so a missing `end`
// is usually reported far away from where it belongs. Indentation tells us
// which block the author meant to close, so we use it to point at the right
// line.
import { indentWidthAt, lex, significant, startsLine, type Token } from "./lexer"

export type OpenerKind = "function" | "if" | "while" | "for" | "do" | "repeat"

export interface Opener {
  kind: OpenerKind
  token: Token
  line: number
  indent: number
}

export interface BlockReport {
  /** Blocks that never got their `end` / `until`. Outermost first. */
  unclosed: Opener[]
  /** `end` / `until` tokens with nothing open to close. */
  extra: Token[]
}

// After one of these, `if` starts a Luau if-expression (`local x = if a then b else c`),
// which has no `end`.
const EXPRESSION_BEFORE_IF = new Set([
  "=",
  "(",
  ",",
  "[",
  "{",
  "return",
  "and",
  "or",
  "not",
  "==",
  "~=",
  "<",
  ">",
  "<=",
  ">=",
  "+",
  "-",
  "*",
  "/",
  "//",
  "%",
  "^",
  "..",
  "+=",
  "-=",
  "*=",
  "/=",
  "..=",
  "#",
  "in",
])

interface StackEntry extends Opener {
  awaitingDo: boolean
}

export function analyzeBlocks(source: string, tokens: Token[] = lex(source)): BlockReport {
  const toks = significant(tokens)
  const stack: StackEntry[] = []
  const unclosed: Opener[] = []
  const extra: Token[] = []

  const open = (kind: OpenerKind, token: Token, awaitingDo = false) => {
    stack.push({ kind, token, line: token.line, indent: indentWidthAt(source, token.from), awaitingDo })
  }

  for (let index = 0; index < toks.length; index += 1) {
    const token = toks[index]
    if (token.kind !== "keyword") {
      continue
    }
    const previous = toks[index - 1]

    switch (token.text) {
      case "function":
        open("function", token)
        break
      case "if":
        if (previous && EXPRESSION_BEFORE_IF.has(previous.text) && previous.kind !== "string") {
          break
        }
        open("if", token)
        break
      case "while":
        open("while", token, true)
        break
      case "for":
        open("for", token, true)
        break
      case "do": {
        const top = stack[stack.length - 1]
        if (top && top.awaitingDo) {
          top.awaitingDo = false
        } else {
          open("do", token)
        }
        break
      }
      case "repeat":
        open("repeat", token)
        break
      case "until":
      case "end": {
        if (stack.length === 0) {
          extra.push(token)
          break
        }
        const wanted = token.text === "until" ? "repeat" : null
        const top = stack[stack.length - 1]
        const atLineStart = startsLine(source, token)
        const indent = indentWidthAt(source, token.from)
        const topMatches = (wanted ? top.kind === wanted : top.kind !== "repeat") && (!atLineStart || top.indent === indent)
        if (topMatches) {
          stack.pop()
          break
        }
        // Look further down for the block this `end` lines up with.
        let target = -1
        if (atLineStart) {
          for (let k = stack.length - 1; k >= 0; k -= 1) {
            const entry = stack[k]
            const kindOk = wanted ? entry.kind === wanted : entry.kind !== "repeat"
            if (kindOk && entry.indent === indent) {
              target = k
              break
            }
          }
        }
        if (target === -1) {
          // No better guess: close the innermost block.
          stack.pop()
          break
        }
        // Everything opened after the target never got closed.
        for (const entry of stack.splice(target + 1)) {
          unclosed.push(entry)
        }
        stack.pop()
        break
      }
      default:
        break
    }
  }

  for (const entry of stack) {
    unclosed.push(entry)
  }
  unclosed.sort((a, b) => a.token.from - b.token.from)
  return { unclosed, extra }
}

/** The word that closes a block of this kind. */
export function closerFor(kind: OpenerKind): "end" | "until" {
  return kind === "repeat" ? "until" : "end"
}

/**
 * Where a missing closer should go: after the last line that is indented
 * deeper than the opener (or right after the opener's line).
 */
export function closerInsertPosition(source: string, opener: Opener): number {
  let lineEnd = source.indexOf("\n", opener.token.from)
  if (lineEnd === -1) {
    return source.length
  }
  let insertAt = lineEnd
  let pos = lineEnd + 1
  while (pos <= source.length) {
    let next = source.indexOf("\n", pos)
    if (next === -1) {
      next = source.length
    }
    const text = source.slice(pos, next)
    if (text.trim() !== "") {
      if (indentWidthAt(source, pos) <= opener.indent) {
        break
      }
      insertAt = next
    }
    if (next >= source.length) {
      break
    }
    pos = next + 1
  }
  return insertAt
}
