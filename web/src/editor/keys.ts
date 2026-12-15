import {
  acceptCompletion,
  closeCompletion,
  completionStatus,
  moveCompletionSelection,
  selectedCompletion,
  startCompletion,
} from "@codemirror/autocomplete"
import { indentMore, indentLess, insertNewlineAndIndent } from "@codemirror/commands"
import { getIndentUnit, indentString } from "@codemirror/language"
import { EditorSelection, Prec } from "@codemirror/state"
import { type Command, type EditorView, keymap } from "@codemirror/view"

import { analyzeBlocks, closerFor } from "./blocks"

const CLOSERS_ONLY = /^[\s)\]},;]*$/

/**
 * Enter after a line that opens a block (`then`, `do`, `function()`,
 * `repeat`) whose `end` is missing: adds the `end` (or `until`) below and
 * puts the cursor on an indented line between them. Returns false when
 * nothing needs closing, so the normal Enter runs.
 */
export const insertNewlineAndEnd: Command = (view) => {
  const { state } = view
  const range = state.selection.main
  if (!range.empty || state.selection.ranges.length > 1) return false
  const line = state.doc.lineAt(range.head)
  const before = line.text.slice(0, range.head - line.from)
  const after = line.text.slice(range.head - line.from)
  if (before.trim() === "" || !CLOSERS_ONLY.test(after)) return false

  const source = state.doc.toString()
  const { unclosed } = analyzeBlocks(source)
  const opener = [...unclosed]
    .reverse()
    .find((candidate) => candidate.line === line.number && candidate.token.from < range.head)
  if (!opener) return false

  const lineIndent = /^\s*/.exec(line.text)?.[0] ?? ""
  const unit = indentString(state, getIndentUnit(state))
  const closer = closerFor(opener.kind) === "until" ? "until " : "end"
  const inner = `\n${lineIndent}${unit}`
  const insert = `${inner}\n${lineIndent}${closer}`
  view.dispatch(
    state.update({
      changes: { from: range.head, insert },
      selection: EditorSelection.cursor(range.head + inner.length),
      scrollIntoView: true,
      userEvent: "input",
    }),
  )
  return true
}

function wordBeforeCursor(view: EditorView): string {
  const { state } = view
  const head = state.selection.main.head
  const line = state.doc.lineAt(head)
  const match = /[A-Za-z_][A-Za-z0-9_]*$/.exec(line.text.slice(0, head - line.from))
  return match?.[0] ?? ""
}

/**
 * Enter with the suggestion list open: accept the suggestion, unless it's
 * exactly the word already typed and accepting would add nothing. Then
 * Enter is a new line (with an automatic `end` when one is missing).
 */
const enter: Command = (view) => {
  if (completionStatus(view.state) === "active") {
    const selected = selectedCompletion(view.state)
    const typed = wordBeforeCursor(view)
    const addsNothing =
      selected && selected.label === typed && selected.type !== "snippet" && selected.apply === undefined
    if (!addsNothing) return acceptCompletion(view)
    closeCompletion(view)
  }
  return insertNewlineAndEnd(view) || insertNewlineAndIndent(view)
}

const tab: Command = (view) => {
  if (completionStatus(view.state) === "active") return acceptCompletion(view)
  return indentMore(view)
}

/**
 * Keys for the editor. These run before CodeMirror's own keymaps, and while
 * a snippet is active its Tab / Shift-Tab (next / previous blank) run first.
 */
export const editorKeys = Prec.high(
  keymap.of([
    { key: "Enter", run: enter },
    { key: "Tab", run: tab, shift: indentLess },
    { key: "Ctrl-Space", run: startCompletion },
    { key: "Escape", run: closeCompletion },
    { key: "ArrowDown", run: moveCompletionSelection(true) },
    { key: "ArrowUp", run: moveCompletionSelection(false) },
    { key: "PageDown", run: moveCompletionSelection(true, "page") },
    { key: "PageUp", run: moveCompletionSelection(false, "page") },
  ]),
)
