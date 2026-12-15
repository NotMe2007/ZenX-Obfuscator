import {
  acceptCompletion,
  autocompletion,
  closeBrackets,
  closeBracketsKeymap,
  completionStatus,
  insertBracket,
  nextSnippetField,
} from "@codemirror/autocomplete"
import { defaultKeymap, history, historyKeymap, indentMore, redo, undo } from "@codemirror/commands"
import {
  bracketMatching,
  defaultHighlightStyle,
  foldGutter,
  foldKeymap,
  foldService,
  indentOnInput,
  indentUnit,
  syntaxHighlighting,
} from "@codemirror/language"
import { lintKeymap } from "@codemirror/lint"
import { highlightSelectionMatches, search, searchKeymap } from "@codemirror/search"
import { EditorState, type Extension } from "@codemirror/state"
import {
  crosshairCursor,
  drawSelection,
  dropCursor,
  type EditorView,
  highlightActiveLine,
  highlightActiveLineGutter,
  highlightSpecialChars,
  keymap,
  lineNumbers,
  rectangularSelection,
} from "@codemirror/view"

import { luauCompletions } from "./completions"
import type { SyntaxChecker } from "./diagnostics"
import { editorKeys } from "./keys"
import { luauLinter } from "./lint"
import { luauLanguage } from "./luauLanguage"

function leadingWidth(text: string, tabSize: number): number {
  let width = 0
  for (const char of text) {
    if (char === " ") width += 1
    else if (char === "\t") width += tabSize
    else break
  }
  return width
}

/** Folds a line together with the more-indented lines under it. */
export const indentationFolding = foldService.of((state, lineStart, lineEnd) => {
  const line = state.doc.lineAt(lineStart)
  if (line.text.trim() === "") return null
  const tabSize = state.tabSize
  const base = leadingWidth(line.text, tabSize)
  let last = -1
  for (let number = line.number + 1; number <= state.doc.lines; number += 1) {
    const next = state.doc.line(number)
    if (next.text.trim() === "") continue
    if (leadingWidth(next.text, tabSize) <= base) break
    last = number
  }
  if (last === -1) return null
  return { from: lineEnd, to: state.doc.line(last).to }
})

/** What every code box gets: colors, line numbers, search, folding. */
export function baseExtensions(): Extension[] {
  return [
    lineNumbers(),
    foldGutter(),
    highlightSpecialChars(),
    highlightActiveLineGutter(),
    highlightActiveLine(),
    drawSelection(),
    luauLanguage,
    syntaxHighlighting(defaultHighlightStyle, { fallback: true }),
    bracketMatching(),
    highlightSelectionMatches(),
    indentationFolding,
    search({ top: true }),
    EditorState.tabSize.of(4),
    keymap.of([...searchKeymap, ...foldKeymap]),
  ]
}

/** The input box: typing help, snippets and error checks. */
export function smartExtensions(check?: SyntaxChecker): Extension[] {
  return [
    history(),
    dropCursor(),
    EditorState.allowMultipleSelections.of(true),
    rectangularSelection(),
    crosshairCursor(),
    indentOnInput(),
    indentUnit.of("\t"),
    closeBrackets(),
    autocompletion({
      override: [luauCompletions],
      defaultKeymap: false,
      // Prefix matches only: fuzzy matches (loadst -> RobloxReplicatedStorage) confuse more than help.
      filterStrict: true,
      icons: true,
      maxRenderedOptions: 80,
    }),
    editorKeys,
    keymap.of([...closeBracketsKeymap, ...defaultKeymap, ...historyKeymap, ...lintKeymap]),
    luauLinter(check),
  ]
}

/** Buttons on the phone key bar, run against the editor. */
export const PHONE_KEYS: { label: string; title: string; run: (view: EditorView) => void }[] = [
  {
    label: "Tab",
    title: "Accept suggestion or jump to next blank",
    run: (view) => {
      if (completionStatus(view.state) === "active" && acceptCompletion(view)) return
      if (nextSnippetField(view)) return
      indentMore(view)
    },
  },
  ...["(", ")", '"', "."].map((text) => ({
    label: text,
    title: `Type ${text}`,
    run: (view: EditorView) => typeText(view, text),
  })),
  ...[":", "=", "end"].map((text) => ({
    label: text,
    title: `Type ${text}`,
    run: (view: EditorView) => typeText(view, text),
  })),
  { label: "Undo", title: "Undo", run: (view) => void undo(view) },
  { label: "Redo", title: "Redo", run: (view) => void redo(view) },
]

function typeText(view: EditorView, text: string): void {
  const bracket = text.length === 1 ? insertBracket(view.state, text) : null
  if (bracket) {
    view.dispatch(bracket)
    return
  }
  view.dispatch(view.state.replaceSelection(text), { scrollIntoView: true, userEvent: "input.type" })
}
