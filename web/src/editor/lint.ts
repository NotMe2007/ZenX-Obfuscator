import { type Action, type Diagnostic, linter, lintGutter } from "@codemirror/lint"
import type { EditorView } from "@codemirror/view"

import { collectProblems, type SyntaxChecker } from "./diagnostics"
import { cardFor } from "./explain"
import { executorFacet, targetFacet } from "./facets"
import type { Problem } from "./problems"

function renderCard(problem: Problem): () => Node {
  return () => {
    const card = cardFor(problem)
    const root = document.createElement("div")
    root.className = "zx-card"
    const title = document.createElement("div")
    title.className = "zx-card-title"
    title.textContent = card.title
    root.append(title)
    const rows: [string, string][] = [
      ["", card.meaning],
      ["Why: ", card.cause],
      ["Fix: ", card.fix],
    ]
    for (const [label, text] of rows) {
      const paragraph = document.createElement("p")
      if (label) {
        const strong = document.createElement("strong")
        strong.textContent = label
        paragraph.append(strong)
      }
      paragraph.append(text)
      root.append(paragraph)
    }
    return root
  }
}

function fixAction(problem: Problem): Action[] {
  const fix = problem.fix
  if (!fix) return []
  return [
    {
      name: fix.label,
      apply(view: EditorView, from: number) {
        // The text may have moved since the check ran.
        const delta = from - problem.from
        view.dispatch({
          changes: fix.changes.map((change) => ({
            from: change.from + delta,
            to: change.to + delta,
            insert: change.insert,
          })),
          userEvent: "input",
        })
      },
    },
  ]
}

export function toDiagnostic(problem: Problem): Diagnostic {
  return {
    from: problem.from,
    to: Math.max(problem.to, problem.from),
    severity: problem.severity,
    message: problem.message,
    renderMessage: renderCard(problem),
    actions: fixAction(problem),
  }
}

/** Underlines, gutter dots and explain cards, refreshed while typing. */
export function luauLinter(check?: SyntaxChecker) {
  return [
    linter(
      async (view) => {
        const source = view.state.doc.toString()
        if (source.trim() === "") return []
        const problems = await collectProblems(source, {
          executor: view.state.facet(executorFacet),
          version: view.state.facet(targetFacet),
          check,
        })
        return problems.map(toDiagnostic)
      },
      {
        delay: 400,
        needsRefresh: (update) =>
          update.startState.facet(executorFacet) !== update.state.facet(executorFacet) ||
          update.startState.facet(targetFacet) !== update.state.facet(targetFacet),
      },
    ),
    lintGutter(),
  ]
}
