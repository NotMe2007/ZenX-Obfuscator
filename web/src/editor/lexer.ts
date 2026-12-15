// A small, forgiving Luau lexer for the editor. It never throws: unfinished
// strings and comments become tokens marked `unterminated`, so the checks
// that run on every keystroke can still look at the rest of the script.

export type TokenKind = "name" | "keyword" | "number" | "string" | "comment" | "op" | "unknown"

export interface Token {
  kind: TokenKind
  text: string
  from: number
  to: number
  /** 1-based line number of the token's first character. */
  line: number
  unterminated?: boolean
}

export const KEYWORDS = new Set([
  "and",
  "break",
  "do",
  "else",
  "elseif",
  "end",
  "false",
  "for",
  "function",
  "if",
  "in",
  "local",
  "nil",
  "not",
  "or",
  "repeat",
  "return",
  "then",
  "true",
  "until",
  "while",
])

// Longest first, so `...` wins over `..` and `//=` over `//`.
const OPERATORS = [
  "...",
  "..=",
  "//=",
  "..",
  "==",
  "~=",
  "<=",
  ">=",
  "//",
  "+=",
  "-=",
  "*=",
  "/=",
  "%=",
  "^=",
  "->",
  "::",
  "!=",
  "&&",
  "||",
  "++",
]

function longBracketLevel(source: string, index: number): number {
  // At `[`: returns the number of `=` in `[==[`, or -1 when it isn't a long bracket.
  let i = index + 1
  let level = 0
  while (source[i] === "=") {
    level += 1
    i += 1
  }
  return source[i] === "[" ? level : -1
}

function findLongBracketEnd(source: string, start: number, level: number): number {
  const close = `]${"=".repeat(level)}]`
  const end = source.indexOf(close, start)
  return end === -1 ? -1 : end + close.length
}

export function lex(source: string): Token[] {
  const tokens: Token[] = []
  const length = source.length
  let i = 0
  let line = 1

  const countLines = (from: number, to: number) => {
    for (let k = from; k < to; k += 1) {
      if (source.charCodeAt(k) === 10) {
        line += 1
      }
    }
  }

  const push = (kind: TokenKind, from: number, to: number, unterminated = false) => {
    const token: Token = { kind, text: source.slice(from, to), from, to, line }
    if (unterminated) {
      token.unterminated = true
    }
    tokens.push(token)
    countLines(from, to)
  }

  while (i < length) {
    const ch = source[i]

    if (ch === "\n") {
      line += 1
      i += 1
      continue
    }
    if (ch === " " || ch === "\t" || ch === "\r" || ch === "\f" || ch === "\v") {
      i += 1
      continue
    }

    // Comments
    if (ch === "-" && source[i + 1] === "-") {
      const start = i
      if (source[i + 2] === "[") {
        const level = longBracketLevel(source, i + 2)
        if (level >= 0) {
          const end = findLongBracketEnd(source, i + 4 + level, level)
          if (end === -1) {
            push("comment", start, length, true)
            i = length
          } else {
            push("comment", start, end)
            i = end
          }
          continue
        }
      }
      let end = source.indexOf("\n", i)
      if (end === -1) {
        end = length
      }
      push("comment", start, end)
      i = end
      continue
    }

    // Long strings
    if (ch === "[") {
      const level = longBracketLevel(source, i)
      if (level >= 0) {
        const end = findLongBracketEnd(source, i + 2 + level, level)
        if (end === -1) {
          push("string", i, length, true)
          i = length
        } else {
          push("string", i, end)
          i = end
        }
        continue
      }
    }

    // Quoted and backtick strings
    if (ch === '"' || ch === "'" || ch === "`") {
      const start = i
      i += 1
      let closed = false
      let braceDepth = 0
      while (i < length) {
        const c = source[i]
        if (c === "\\") {
          i += 2
          continue
        }
        if (ch === "`" && c === "{") {
          braceDepth += 1
        } else if (ch === "`" && c === "}" && braceDepth > 0) {
          braceDepth -= 1
        } else if (c === ch && braceDepth === 0) {
          i += 1
          closed = true
          break
        } else if (c === "\n" && ch !== "`") {
          break
        }
        i += 1
      }
      push("string", start, Math.min(i, length), !closed)
      continue
    }

    // Numbers
    if (/[0-9]/.test(ch) || (ch === "." && /[0-9]/.test(source[i + 1] ?? ""))) {
      const start = i
      if (ch === "0" && /[xXbB]/.test(source[i + 1] ?? "")) {
        i += 2
        while (i < length && /[0-9a-fA-F_]/.test(source[i])) {
          i += 1
        }
      } else {
        while (i < length && /[0-9_.]/.test(source[i])) {
          i += 1
        }
        if (/[eE]/.test(source[i] ?? "")) {
          i += 1
          if (/[+-]/.test(source[i] ?? "")) {
            i += 1
          }
          while (i < length && /[0-9_]/.test(source[i])) {
            i += 1
          }
        }
      }
      push("number", start, i)
      continue
    }

    // Names and keywords
    if (/[A-Za-z_]/.test(ch)) {
      const start = i
      i += 1
      while (i < length && /[A-Za-z0-9_]/.test(source[i])) {
        i += 1
      }
      const text = source.slice(start, i)
      push(KEYWORDS.has(text) ? "keyword" : "name", start, i)
      continue
    }

    // Operators and punctuation
    const op = OPERATORS.find((candidate) => source.startsWith(candidate, i))
    if (op) {
      push("op", i, i + op.length)
      i += op.length
      continue
    }
    if (/[+\-*/%^#=<>(){}[\];:,.~&|!?@]/.test(ch)) {
      push("op", i, i + 1)
      i += 1
      continue
    }

    // Anything else (stray unicode, `$`, ...)
    push("unknown", i, i + 1)
    i += 1
  }

  return tokens
}

/** Tokens that matter for structure: no comments. */
export function significant(tokens: Token[]): Token[] {
  return tokens.filter((token) => token.kind !== "comment")
}

/** Width of the leading whitespace of the line that contains `pos` (tabs count as 4). */
export function indentWidthAt(source: string, pos: number): number {
  let start = source.lastIndexOf("\n", pos - 1) + 1
  let width = 0
  while (start < source.length) {
    const c = source[start]
    if (c === " ") {
      width += 1
    } else if (c === "\t") {
      width += 4
    } else {
      break
    }
    start += 1
  }
  return width
}

/** True when the token is the first non-blank thing on its line. */
export function startsLine(source: string, token: Token): boolean {
  const lineStart = source.lastIndexOf("\n", token.from - 1) + 1
  return source.slice(lineStart, token.from).trim() === ""
}
