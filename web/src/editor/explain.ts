// Plain-English cards for every problem code, and the mapping from the
// Prometheus parser's messages to those codes.
import { lex, type Token } from "./lexer"
import { offsetAt, type Problem } from "./problems"

export interface Card {
  title: string
  meaning: string
  cause: string
  fix: string
}

// {name} in a card is filled from the problem's data.
const CARDS: Record<string, Card> = {
  "missing-end": {
    title: "Missing {closer}",
    meaning: "The {kind} that starts on line {line} is never closed.",
    cause: "Usually an if, for or function inside it lost its {closer}, or the {closer} was deleted by accident.",
    fix: "Add {closer} where the {kind} should stop. The Fix button adds it after the last line indented under it.",
  },
  "extra-end": {
    title: "Extra {closer}",
    meaning: "This {closer} on line {line} has no block left to close.",
    cause: "There is one {closer} too many, or a block above it was written without its opening word (then, do or function).",
    fix: "Delete this {closer}, or check the block above it starts correctly.",
  },
  "expected-end": {
    title: "Missing end",
    meaning: "The parser reached {got} while a block was still open.",
    cause: "An if, for, while or function above this point has no end.",
    fix: "Find the block that isn't closed (the editor marks it) and add end.",
  },
  "unterminated-string": {
    title: "Text not closed",
    meaning: "This text starts with {quote} but never ends with one on the same line.",
    cause: "A missing closing quote, or a quote inside the text that ended it early.",
    fix: "Add the closing {quote}. To put a quote inside text, use the other kind of quote around it or write \\{quote}.",
  },
  "unterminated-long-string": {
    title: "Long text not closed",
    meaning: "This [[ text never reaches its ]].",
    cause: "The closing ]] is missing, or has a different number of = signs than the opening.",
    fix: "Add ]] (with the same = signs as the opening) where the text should end.",
  },
  "unterminated-comment": {
    title: "Comment not closed",
    meaning: "This --[[ comment never reaches its ]], so everything after it is a comment.",
    cause: "The closing ]] is missing.",
    fix: "Add ]] where the comment should end.",
  },
  "unexpected-token": {
    title: "Unexpected {got}",
    meaning: "The parser found {got} where it needed {expected}.",
    cause: "A missing word or symbol just before this point, such as then, do, a bracket or a comma.",
    fix: "Look at the end of the line before this one and add what's missing.",
  },
  "missing-keyword": {
    title: "Missing {word}",
    meaning: "The line before this needs {word} at the end.",
    cause: "{word} was forgotten after the condition.",
    fix: "Add {word} at the end of that line. The Fix button adds it.",
  },
  "compare-as-statement": {
    title: "== on its own",
    meaning: "== compares two values but doesn't do anything with the answer, so it can't be a line on its own.",
    cause: "= (set a value) was meant.",
    fix: "Use = to set a value.",
  },
  "table-separator": {
    title: "Missing comma in table",
    meaning: "Items in a table are separated by commas, and the table ends with }.",
    cause: "A missing comma between two items, or a missing } at the end of the table.",
    fix: "Add a comma after this item, or close the table with }.",
  },
  "unclosed-bracket": {
    title: "{open} never closed",
    meaning: "The {open} on line {line} has no matching {close}.",
    cause: "A missing {close}, often after a function(...) end passed as an argument.",
    fix: "Add {close} where the bracket should end.",
  },
  "extra-bracket": {
    title: "Extra {bracket}",
    meaning: "This {bracket} has no opening bracket before it.",
    cause: "One closing bracket too many, or the opening one was deleted.",
    fix: "Delete this {bracket}, or add the opening bracket where it belongs.",
  },
  "wrong-bracket": {
    title: "Wrong bracket",
    meaning: "The {open} on line {line} must be closed with {expected}, but this is {found}.",
    cause: "Brackets mixed up, or one missing in between.",
    fix: "Use {expected} here, or check the brackets in between.",
  },
  "unexpected-eof": {
    title: "Script ends too early",
    meaning: "The script stops in the middle of a statement.",
    cause: "A missing end, a missing closing bracket, or an unfinished line at the bottom.",
    fix: "Finish the last statement, then close every open block and bracket.",
  },
  "unknown-symbol": {
    title: "Unknown symbol",
    meaning: "Lua doesn't use this character in code.",
    cause: "A character from another language, or a symbol pasted by accident (like smart quotes).",
    fix: "Delete it, or replace smart quotes with plain \" or '.",
  },
  "bad-number": {
    title: "Broken number",
    meaning: "This number has an e (exponent) with nothing after it.",
    cause: "A typo like 1e or 2e+.",
    fix: "Write the exponent, like 1e5, or remove the e.",
  },
  "not-a-statement": {
    title: "Value on its own",
    meaning: "A line can't be just a value. It has to do something: call a function or assign a variable.",
    cause: "A missing = or a missing function call, or a leftover word.",
    fix: "Assign it (local x = ...) or call it (x()).",
  },
  "bad-assignment": {
    title: "Can't assign to this",
    meaning: "The left side of = must be a variable, a field (a.b) or an index (a[b]).",
    cause: "A function call or a value on the left of =, or == written as =.",
    fix: "Put a variable on the left, or use == if you meant to compare.",
  },
  "break-outside-loop": {
    title: "break outside a loop",
    meaning: "break can only stop a for, while or repeat loop.",
    cause: "The break is in a function or if that isn't inside a loop.",
    fix: "Use return to leave a function, or move the break inside the loop.",
  },
  "continue-outside-loop": {
    title: "continue outside a loop",
    meaning: "continue can only skip to the next round of a loop.",
    cause: "The continue isn't inside a for, while or repeat loop.",
    fix: "Move it inside the loop, or use return to leave a function.",
  },
  "expected-expression": {
    title: "Missing value",
    meaning: "The parser needed a value (a number, text, name or call) but found {got}.",
    cause: "Two operators in a row, a trailing operator, or an empty argument.",
    fix: "Put a value here or remove the extra symbol.",
  },
  "luau-only": {
    title: "Luau only",
    meaning: "This is valid Luau (Roblox) but not plain Lua 5.1, the target you picked.",
    cause: "Luau extras like continue, +=, types, `backtick` strings or if-expressions.",
    fix: "Switch the target to LuaU, or rewrite this part in plain Lua 5.1.",
  },
  "value-count": {
    title: "Values don't match names",
    meaning: "{message}.",
    cause: "An extra value after a comma, or a missing name on the left.",
    fix: "Make the number of names on the left match the values on the right. Extra values are thrown away; missing ones become nil.",
  },
  "parse-error": {
    title: "Syntax error",
    meaning: "{message}",
    cause: "Something on or just before this line isn't valid Lua.",
    fix: "Check the line for a missing bracket, quote, comma or keyword.",
  },
  "not-equal": {
    title: "Use ~= for not-equal",
    meaning: "Lua writes not-equal as ~=. != comes from other languages.",
    cause: "A habit from JavaScript, C or Python.",
    fix: "Replace != with ~=.",
  },
  "logic-operator": {
    title: "Use {word}",
    meaning: "Lua writes {op} as the word {word}.",
    cause: "A habit from JavaScript or C.",
    fix: "Replace {op} with {word}.",
  },
  "not-operator": {
    title: "Use not",
    meaning: "Lua writes !x as not x.",
    cause: "A habit from JavaScript or C.",
    fix: "Replace ! with not.",
  },
  increment: {
    title: "No ++ in Lua",
    meaning: "Lua has no ++ or -- operators (-- starts a comment).",
    cause: "A habit from JavaScript or C.",
    fix: "Write {name} += 1 (Luau) or {name} = {name} + 1.",
  },
  "slash-comment": {
    title: "Comments start with --",
    meaning: "In Lua, // is whole-number division, not a comment.",
    cause: "A habit from JavaScript or C.",
    fix: "Start the comment with -- instead.",
  },
  "assign-in-condition": {
    title: "= sets, == compares",
    meaning: "A single = inside a condition tries to set a variable, which isn't allowed there.",
    cause: "== was meant.",
    fix: "Use == to compare.",
  },
  "string-plus": {
    title: "Join text with ..",
    meaning: "+ adds numbers. Lua joins text with .. (two dots).",
    cause: "A habit from JavaScript or Python.",
    fix: "Replace + with .. , and wrap numbers with tostring() if needed.",
  },
  "else-if": {
    title: "else if vs elseif",
    meaning: "else if (two words) starts a new if that needs its own end. elseif (one word) continues the same if.",
    cause: "Writing else if is a common reason for a missing end.",
    fix: "Use elseif, or add the extra end.",
  },
  "nil-word": {
    title: "Use nil",
    meaning: "Lua has no {word}. The empty value is nil.",
    cause: "A habit from another language.",
    fix: "Replace {word} with nil.",
  },
  "this-self": {
    title: "Use self",
    meaning: "Inside a method (function Obj:name()), Lua calls the object self.",
    cause: "A habit from JavaScript or C#.",
    fix: "Replace this with self.",
  },
  "declare-word": {
    title: "Use local",
    meaning: "Lua declares variables with local. {word} isn't a Lua word.",
    cause: "A habit from JavaScript.",
    fix: "Replace {word} with local.",
  },
  "console-log": {
    title: "Use print",
    meaning: "Lua prints with print(), or warn() for a yellow line.",
    cause: "A habit from JavaScript.",
    fix: "Replace console.log with print.",
  },
  "setfenv-running": {
    title: "Not supported when obfuscated",
    meaning: "setfenv({level}, ...) swaps the environment of a function that is already running. The obfuscator doesn't support that, so globals may still come from the old environment.",
    cause: "Old Lua 5.1 sandboxing code.",
    fix: "Call setfenv(f, env) before running f, or pass the table you need as a parameter.",
  },
  "module-call": {
    title: "module() isn't supported",
    meaning: "module(...) changes the running function's environment, which the obfuscator doesn't support.",
    cause: "Old Lua 5.1 module style.",
    fix: "Build a table and return it: local M = {} ... return M.",
  },
  "runtime-code": {
    title: "Not obfuscated",
    meaning: "The text passed to loadstring is code that runs later. The obfuscator only changes your script, not code inside text.",
    cause: "Code stored as text.",
    fix: "Write it as normal code, or obfuscate that code separately.",
  },
  "debug-introspection": {
    title: "debug.{member} after obfuscation",
    meaning: "After obfuscation, debug.{member} sees the obfuscated code: different names, lines and locals.",
    cause: "Code that reads its own functions, locals or line numbers.",
    fix: "Don't rely on names or line numbers from debug functions in an obfuscated script.",
  },
  "deprecated-global": {
    title: "Use {replacement}",
    meaning: "{name}() is Roblox's old version. {replacement}() is more accurate and doesn't throttle.",
    cause: "Older tutorials and scripts.",
    fix: "Replace {name}( with {replacement}(.",
  },
  "executor-missing": {
    title: "Not in {executor}",
    meaning: "{executor}'s docs don't list {name}.",
    cause: "The function comes from another executor.",
    fix: "Use {other} instead (same thing, {executor}'s name), or set the executor to Any.",
  },
  typo: {
    title: "Unknown name {name}",
    meaning: "Nothing called {name} exists.",
    cause: "A typo.",
    fix: "Did you mean {suggestion}?",
  },
}

export function cardFor(problem: Pick<Problem, "code" | "data" | "message">): Card {
  const card = CARDS[problem.code] ?? CARDS["parse-error"]
  const values: Record<string, string> = { message: problem.message, ...problem.data }
  const fill = (text: string) => text.replace(/\{(\w+)\}/g, (whole, key: string) => values[key] ?? whole)
  let fix = fill(card.fix)
  if (problem.code === "executor-missing" && !values.other) {
    fix = "Remove it, or set the executor to Any if you run this somewhere else."
  }
  return { title: fill(card.title), meaning: fill(card.meaning), cause: fill(card.cause), fix }
}

export function hasCard(code: string): boolean {
  return code in CARDS
}

const POSITION = /(Parsing|Lexing) Error at Position (\d+):(\d+), ([\s\S]*)$/

function describeToken(kind: string, text: string): string {
  if (kind === "Eof") return "the end of the script"
  return `"${text}"`
}

function describeExpected(kind: string, text: string | undefined): string {
  if (text) return `"${text}"`
  if (kind === "Eof") return "the end of the script"
  if (kind === "Ident" || kind === "Identifier") return "a name"
  return kind.toLowerCase()
}

/**
 * The parser reports the position of the last token it accepted; the bad
 * token is the one after it. Returns its index, or -1.
 */
function tokenAfter(tokens: Token[], offset: number, text: string): number {
  const at = tokens.findIndex((token) => token.from >= offset)
  if (at !== -1 && tokens[at].from === offset && tokens[at + 1]?.text === text) return at + 1
  return tokens.findIndex((token) => token.from >= offset && token.text === text)
}

/**
 * Turns a Prometheus parser error into a Problem at the right place, or
 * null when the message has no position.
 */
export function parserProblem(source: string, rawMessage: string): Problem | null {
  const firstLine = rawMessage.split("\n")[0].replace(/^.*?((?:Parsing|Lexing) Error)/, "$1")
  const match = POSITION.exec(firstLine)
  if (!match) return null
  const [, stage, lineText, columnText, rest] = match
  const message = rest.trim()
  let from = offsetAt(source, Number(lineText), Number(columnText))
  let code = "parse-error"
  let data: Record<string, string> = {}
  let shortMessage = message

  const unexpected = /^unexpected token <(\w+)> "([\s\S]*?)", expected <(\w+)>(?: "([\s\S]*)")?$/.exec(message)
  if (unexpected) {
    const [, gotKind, gotText, expectedKind, expectedText] = unexpected
    const got = describeToken(gotKind, gotText)
    const expected = describeExpected(expectedKind, expectedText)
    data = { got, expected }
    code = expectedText === "end" ? "expected-end" : "unexpected-token"
    shortMessage = `Expected ${expected}, found ${got}`
    // The parser points at the token before the bad one; move to the bad one.
    const tokens = lex(source).filter((token) => token.kind !== "comment")
    let gotIndex = -1
    if (gotKind !== "Eof") {
      gotIndex = tokenAfter(tokens, from, gotText)
      if (gotIndex !== -1) from = tokens[gotIndex].from
    } else {
      from = source.trimEnd().length
      gotIndex = tokens.length
    }
    const before = gotIndex > 0 ? tokens[gotIndex - 1] : undefined
    const endedLine = before && (gotIndex >= tokens.length || tokens[gotIndex].line > before.line)
    if ((expectedText === "then" || expectedText === "do") && before && endedLine) {
      // `if x` / `while x` with no then/do: point at the end of the condition.
      code = "missing-keyword"
      data = { word: expectedText }
      shortMessage = `Missing ${expectedText}`
      return {
        from: before.from,
        to: before.to,
        severity: "error",
        code,
        message: shortMessage,
        data,
        fix: { label: `Add ${expectedText}`, changes: [{ from: before.to, to: before.to, insert: ` ${expectedText}` }] },
      }
    }
    if (expectedKind === "Eof" && gotText === "end") {
      code = "extra-end"
      data = { closer: "end", line: String(tokens[gotIndex]?.line ?? lineText) }
      shortMessage = "This end has nothing to close"
    } else if (expectedText === "=" && gotText === "==") {
      code = "compare-as-statement"
      shortMessage = "== on its own does nothing; use = to set a value"
    } else if (expectedText === "=" || (expectedKind === "Eof" && gotKind === "Identifier")) {
      code = "not-a-statement"
      shortMessage = "A value on its own isn't a statement"
    }
  } else if (/^Unexpected Token "([\s\S]*)"\. Expected a Expression!$/.test(message)) {
    const got = /^Unexpected Token "([\s\S]*)"/.exec(message)?.[1] ?? ""
    code = "expected-expression"
    data = { got: got === "" ? "the end of the script" : `"${got}"` }
    shortMessage = `Expected a value, found ${data.got}`
    const tokens = lex(source).filter((token) => token.kind !== "comment")
    const index = tokenAfter(tokens, from, got)
    if (index !== -1) from = tokens[index].from
  } else if (message.startsWith("Unterminated String") || message.startsWith("Unterminated interpolated string")) {
    code = "unterminated-string"
    const lineStart = source.lastIndexOf("\n", from - 1) + 1
    const quote = /["'`]/.exec(source.slice(lineStart, from + 1))?.[0] ?? '"'
    data = { quote }
    shortMessage = "Text is missing its closing quote"
  } else if (message.startsWith("Unexpected end of Input")) {
    code = "unexpected-eof"
    from = source.trimEnd().length
    shortMessage = "The script ends in the middle of a statement"
  } else if (message.startsWith("Unknown Symbol") || message.startsWith("Unexpected char")) {
    code = "unknown-symbol"
    shortMessage = "Lua doesn't use this character"
  } else if (message.startsWith("Expected a Valid Exponent")) {
    code = "bad-number"
    shortMessage = "Broken number"
  } else if (message.startsWith("expressions are not valid statements")) {
    code = "not-a-statement"
    shortMessage = "A value on its own isn't a statement"
  } else if (message.startsWith('expected a ";" or a ","')) {
    code = "table-separator"
    shortMessage = "Missing comma (or }) in a table"
  } else if (message.startsWith("expected a valid assignment statement lhs")) {
    code = "bad-assignment"
    shortMessage = "Can't assign to this"
  } else if (message.startsWith("the break Statement")) {
    code = "break-outside-loop"
    shortMessage = "break is only valid inside a loop"
  } else if (message.startsWith("the continue Statement")) {
    code = "continue-outside-loop"
    shortMessage = "continue is only valid inside a loop"
  } else {
    shortMessage = `${stage} error: ${message}`
  }

  from = Math.max(0, Math.min(from, source.length))
  const wordEnd = /^[A-Za-z0-9_]+|^\S/.exec(source.slice(from))?.[0].length ?? 0
  return {
    from,
    to: Math.min(source.length, from + Math.max(1, wordEnd)),
    severity: "error",
    code,
    message: shortMessage,
    data,
  }
}
