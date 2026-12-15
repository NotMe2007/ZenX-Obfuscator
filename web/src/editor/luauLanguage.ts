// Luau syntax colors and auto-indent for CodeMirror. Based on CodeMirror's
// legacy Lua mode, with Luau additions: `continue`, backtick strings,
// compound assignment, `//`, binary and `_` number literals, type keywords.
import { StreamLanguage, type StreamParser } from "@codemirror/language"

function wordSet(words: string[]): Set<string> {
  return new Set(words)
}

const keywords = wordSet([
  "and",
  "break",
  "do",
  "else",
  "elseif",
  "end",
  "for",
  "function",
  "if",
  "in",
  "local",
  "not",
  "or",
  "repeat",
  "return",
  "then",
  "until",
  "while",
  "continue",
])

const atoms = wordSet(["true", "false", "nil"])

// Contextual Luau keywords: colored only where they start a statement.
const softKeywords = wordSet(["type", "export"])

/** Lua, Luau and Roblox global names the editor colors as built-ins. */
export const BUILTIN_NAMES = [
  // Lua / Luau base library
  "_G",
  "_VERSION",
  "assert",
  "collectgarbage",
  "error",
  "getfenv",
  "getmetatable",
  "ipairs",
  "load",
  "loadstring",
  "next",
  "pairs",
  "pcall",
  "print",
  "rawequal",
  "rawget",
  "rawlen",
  "rawset",
  "require",
  "select",
  "setfenv",
  "setmetatable",
  "tonumber",
  "tostring",
  "type",
  "typeof",
  "unpack",
  "xpcall",
  "newproxy",
  "gcinfo",
  // libraries
  "bit32",
  "buffer",
  "coroutine",
  "debug",
  "math",
  "os",
  "string",
  "table",
  "utf8",
  "vector",
  // Roblox globals
  "game",
  "workspace",
  "Workspace",
  "script",
  "shared",
  "plugin",
  "task",
  "wait",
  "spawn",
  "delay",
  "tick",
  "time",
  "elapsedTime",
  "warn",
  "settings",
  "UserSettings",
  "Enum",
  "Instance",
  "Axes",
  "BrickColor",
  "CFrame",
  "Color3",
  "ColorSequence",
  "ColorSequenceKeypoint",
  "DateTime",
  "DockWidgetPluginGuiInfo",
  "Faces",
  "Font",
  "NumberRange",
  "NumberSequence",
  "NumberSequenceKeypoint",
  "OverlapParams",
  "PathWaypoint",
  "PhysicalProperties",
  "Random",
  "Ray",
  "RaycastParams",
  "Rect",
  "Region3",
  "Region3int16",
  "TweenInfo",
  "UDim",
  "UDim2",
  "Vector2",
  "Vector2int16",
  "Vector3",
  "Vector3int16",
]

const builtins = wordSet(BUILTIN_NAMES)

const indentWords = wordSet(["function", "repeat", "do", "then"])
const dedentWords = wordSet(["end", "until"])
const dedentPartial = /^\s*(?:end|until|else|elseif|\)|\}|\])/

interface LuauState {
  indentDepth: number
  cur: (stream: Parameters<StreamParser<LuauState>["token"]>[0], state: LuauState) => string | null
  /** Pending `while`/`for` whose `do` should not indent twice. */
  loopHeads: number
  /** Last word token, to tell `if` statements from if-expressions. */
  lastSignificant: string
  /** True while inside a Luau if-expression on this line (`= if a then b else c`). */
  inIfExpression: boolean
}

const EXPRESSION_BEFORE_IF = new Set(["=", "(", ",", "[", "{", "return", "and", "or", "not", "==", "~=", "..", "+", "-", "*", "/", "+=", "-=", "..="])

type Stream = Parameters<StreamParser<LuauState>["token"]>[0]

function readBracketLevel(stream: Stream): number {
  let level = 0
  while (stream.eat("=")) {
    level += 1
  }
  stream.eat("[")
  return level
}

function bracketed(level: number, style: string) {
  return (stream: Stream, state: LuauState): string => {
    let current: number | null = null
    let ch: string | void
    while ((ch = stream.next()) != null) {
      if (current == null) {
        if (ch === "]") {
          current = 0
        }
      } else if (ch === "=") {
        current += 1
      } else if (ch === "]" && current === level) {
        state.cur = normal
        break
      } else {
        current = ch === "]" ? 0 : null
      }
    }
    return style
  }
}

function quoted(quote: string, style: string) {
  return (stream: Stream, state: LuauState): string => {
    let escaped = false
    let ch: string | void
    while ((ch = stream.next()) != null) {
      if (ch === quote && !escaped) {
        state.cur = normal
        return style
      }
      escaped = !escaped && ch === "\\"
    }
    // Plain quotes end at the line break (an unfinished string); backticks may span lines.
    if (quote !== "`" && !escaped) {
      state.cur = normal
    }
    return style
  }
}

function normal(stream: Stream, state: LuauState): string | null {
  const ch = stream.next()
  if (ch == null) {
    return null
  }
  if (ch === "-" && stream.eat("-")) {
    if (stream.eat("[") && /[[=]/.test(stream.peek() ?? "")) {
      return (state.cur = bracketed(readBracketLevel(stream), "comment"))(stream, state)
    }
    stream.skipToEnd()
    return "comment"
  }
  if (ch === '"' || ch === "'") {
    return (state.cur = quoted(ch, "string"))(stream, state)
  }
  if (ch === "`") {
    return (state.cur = quoted("`", "string-2"))(stream, state)
  }
  if (ch === "[" && /[[=]/.test(stream.peek() ?? "")) {
    return (state.cur = bracketed(readBracketLevel(stream), "string"))(stream, state)
  }
  if (/\d/.test(ch) || (ch === "." && /\d/.test(stream.peek() ?? ""))) {
    if (ch === "0" && /[xXbB]/.test(stream.peek() ?? "")) {
      stream.next()
      stream.eatWhile(/[0-9a-fA-F_]/)
    } else {
      stream.eatWhile(/[\d_.]/)
      if (stream.eat(/[eE]/)) {
        stream.eat(/[+-]/)
        stream.eatWhile(/[\d_]/)
      }
    }
    return "number"
  }
  if (/[A-Za-z_]/.test(ch)) {
    stream.eatWhile(/[\w]/)
    return "variable"
  }
  if (/[+\-*/%^#=<>~.:&|!]/.test(ch)) {
    stream.eatWhile(/[+\-*/%^=<>~.&|]/)
    return "operator"
  }
  return null
}

const luauParser: StreamParser<LuauState> = {
  name: "luau",

  startState() {
    return { indentDepth: 0, cur: normal, loopHeads: 0, lastSignificant: "", inIfExpression: false }
  },

  copyState(state) {
    return { ...state }
  },

  token(stream, state) {
    if (stream.sol()) {
      state.inIfExpression = false
    }
    if (stream.eatSpace()) {
      return null
    }
    let style = state.cur(stream, state)
    const word = stream.current()

    if (style === "variable") {
      if (keywords.has(word)) {
        style = "keyword"
      } else if (atoms.has(word)) {
        style = "atom"
      } else if (softKeywords.has(word) && /^\s*$/.test(stream.string.slice(0, stream.start)) && /^\s+[A-Za-z_]/.test(stream.string.slice(stream.pos))) {
        style = "keyword"
      } else if (builtins.has(word) && !/[.:]\s*$/.test(stream.string.slice(0, stream.start))) {
        style = "builtin"
      } else if (/^\s*\(/.test(stream.string.slice(stream.pos))) {
        style = "variableName.function"
      }
    }

    if (style !== "comment" && style !== "string" && style !== "string-2") {
      if (word === "if" && EXPRESSION_BEFORE_IF.has(state.lastSignificant)) {
        state.inIfExpression = true
      }
      if (state.inIfExpression && (word === "then" || word === "elseif" || word === "else" || word === "if")) {
        state.lastSignificant = word
        return style
      }
      if (word === "while" || word === "for") {
        state.loopHeads += 1
      } else if (word === "do" && state.loopHeads > 0) {
        state.loopHeads -= 1
        state.indentDepth += 1
      } else if (word === "then") {
        // `local x = if a then b else c` has no block to indent.
        state.indentDepth += 1
      } else if (word === "if" || word === "elseif") {
        // counted at `then`
      } else if (indentWords.has(word) || word === "(" || word === "{" || word === "[") {
        state.indentDepth += 1
      } else if (dedentWords.has(word) || word === ")" || word === "}" || word === "]") {
        state.indentDepth = Math.max(0, state.indentDepth - 1)
      }
      if (word === "elseif" || word === "else") {
        // an `else` keeps the depth of its `if`; `elseif ... then` adds one again
        if (word === "elseif") {
          state.indentDepth = Math.max(0, state.indentDepth - 1)
        }
      }
      if (style !== null) {
        state.lastSignificant = word
      }
    }
    return style
  },

  indent(state, textAfter, cx) {
    const closing = dedentPartial.test(textAfter)
    return cx.unit * Math.max(0, state.indentDepth - (closing ? 1 : 0))
  },

  languageData: {
    indentOnInput: /^\s*(?:end|until|else|elseif|\)|\}|\])$/,
    commentTokens: { line: "--", block: { open: "--[[", close: "]]" } },
    closeBrackets: { brackets: ["(", "[", "{", "'", '"', "`"] },
  },
}

export const luauLanguage = StreamLanguage.define(luauParser)
