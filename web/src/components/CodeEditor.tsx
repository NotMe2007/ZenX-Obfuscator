import { closeLintPanel, forEachDiagnostic, openLintPanel } from "@codemirror/lint"
import { Compartment, EditorState } from "@codemirror/state"
import { EditorView } from "@codemirror/view"
import { Check, CircleAlert, Copy, TriangleAlert } from "lucide-react"
import type { ReactNode } from "react"
import { useEffect, useRef, useState } from "react"
import { toast } from "sonner"

import { checkSyntaxInWorker } from "@/editor/syntaxClient"
import type { ExecutorChoice } from "@/editor/executorApi"
import { executorFacet, targetFacet } from "@/editor/facets"
import { baseExtensions, PHONE_KEYS, smartExtensions } from "@/editor/setup"
import { writeClipboard } from "@/lib/clipboard"
import type { LuaVersion } from "@/lib/prometheusTypes"
import { cn } from "@/lib/utils"
import { Button } from "@/components/ui/button"

export interface ProblemCounts {
  error: number
  warning: number
  info: number
}

interface CodeEditorProps {
  value: string
  onChange?: (value: string) => void
  readOnly?: boolean
  label: string
  className?: string
  /** Show a Copy button in the header. "primary" makes it the main (filled) button. */
  copyable?: boolean | "primary"
  /** Accessible name of the Copy button, like "Copy source". */
  copyLabel?: string
  /** Extra buttons shown between Copy and the action button. */
  headerActions?: ReactNode
  actionButton?: {
    label: string
    icon?: ReactNode
    onClick: () => void
    disabled?: boolean
  }
  /** Autocomplete, snippets, auto `end` and error checks (the input box). */
  smart?: boolean
  /** Executor the completions and the executor support check use. */
  executor?: ExecutorChoice
  /** Lua version the syntax check uses. */
  target?: LuaVersion
  /** Gets the CodeMirror view once it exists (null when it goes away). */
  onViewReady?: (view: EditorView | null) => void
}

const EMPTY_COUNTS: ProblemCounts = { error: 0, warning: 0, info: 0 }

function countDiagnostics(state: EditorState): ProblemCounts {
  const counts = { ...EMPTY_COUNTS }
  forEachDiagnostic(state, (diagnostic) => {
    if (diagnostic.severity === "error") counts.error += 1
    else if (diagnostic.severity === "warning") counts.warning += 1
    else counts.info += 1
  })
  return counts
}

function sameCounts(a: ProblemCounts, b: ProblemCounts): boolean {
  return a.error === b.error && a.warning === b.warning && a.info === b.info
}

function usesTouch(): boolean {
  return typeof window !== "undefined" && typeof window.matchMedia === "function" && window.matchMedia("(pointer: coarse)").matches
}

export function CodeEditor({
  value,
  onChange,
  readOnly = false,
  label,
  className,
  copyable = false,
  copyLabel = "Copy",
  headerActions,
  actionButton,
  smart = false,
  executor = "any",
  target = "LuaU",
  onViewReady,
}: CodeEditorProps) {
  const [copied, setCopied] = useState(false)
  const [counts, setCounts] = useState<ProblemCounts>(EMPTY_COUNTS)
  const [panelOpen, setPanelOpen] = useState(false)
  const [touch] = useState(usesTouch)
  const canCopy = value.trim().length > 0

  async function copyValue() {
    if (!canCopy) {
      return
    }
    if (await writeClipboard(value)) {
      setCopied(true)
      window.setTimeout(() => setCopied(false), 1200)
    } else {
      toast.error("Could not copy. Select the text and copy it by hand.")
    }
  }

  const parentRef = useRef<HTMLDivElement | null>(null)
  const viewRef = useRef<EditorView | null>(null)
  const valueRef = useRef(value)
  valueRef.current = value
  const settingsRef = useRef({ executor, target })
  settingsRef.current = { executor, target }
  const compartments = useRef({ executor: new Compartment(), target: new Compartment() })
  const onViewReadyRef = useRef(onViewReady)
  onViewReadyRef.current = onViewReady

  useEffect(() => {
    if (!parentRef.current) {
      return
    }

    let lastCounts = EMPTY_COUNTS
    const view = new EditorView({
      parent: parentRef.current,
      state: EditorState.create({
        doc: valueRef.current,
        extensions: [
          baseExtensions(),
          smart && !readOnly ? smartExtensions(checkSyntaxInWorker) : [],
          compartments.current.executor.of(executorFacet.of(settingsRef.current.executor)),
          compartments.current.target.of(targetFacet.of(settingsRef.current.target)),
          EditorView.lineWrapping,
          EditorView.editable.of(!readOnly),
          EditorState.readOnly.of(readOnly),
          EditorView.contentAttributes.of({ autocapitalize: "off", autocorrect: "off", spellcheck: "false" }),
          EditorView.updateListener.of((update) => {
            if (update.docChanged) {
              onChange?.(update.state.doc.toString())
            }
            if (smart) {
              const next = countDiagnostics(update.state)
              if (!sameCounts(next, lastCounts)) {
                lastCounts = next
                setCounts(next)
              }
              const open = update.view.dom.querySelector(".cm-panel-lint") !== null
              setPanelOpen(open)
            }
          }),
          EditorView.theme({
            "&": {
              color: "var(--foreground)",
            },
            ".cm-content": {
              padding: "12px 0",
            },
            ".cm-gutters": {
              backgroundColor: "transparent",
              borderRight: "1px solid var(--border)",
              color: "var(--muted-foreground)",
            },
            ".cm-activeLine": {
              backgroundColor: "color-mix(in oklch, var(--accent) 35%, transparent)",
            },
            ".cm-activeLineGutter": {
              backgroundColor: "color-mix(in oklch, var(--accent) 45%, transparent)",
            },
            ".cm-tooltip": {
              backgroundColor: "var(--popover)",
              color: "var(--popover-foreground)",
              border: "1px solid var(--border)",
              borderRadius: "6px",
              overflow: "hidden",
            },
            ".cm-tooltip-autocomplete > ul": {
              fontFamily: "var(--font-mono, ui-monospace, monospace)",
              maxHeight: "16em",
            },
            ".cm-tooltip-autocomplete > ul > li[aria-selected]": {
              backgroundColor: "var(--primary)",
              color: "var(--primary-foreground)",
            },
            ".cm-completionDetail": {
              marginLeft: "0.75em",
              fontStyle: "normal",
              opacity: "0.7",
              fontSize: "0.85em",
            },
            ".cm-completionInfo": {
              whiteSpace: "pre-wrap",
              maxWidth: "380px",
              fontSize: "12px",
              padding: "6px 8px",
            },
            ".cm-tooltip-lint": {
              maxWidth: "380px",
            },
            ".cm-diagnostic": {
              padding: "6px 10px",
              fontSize: "12px",
              lineHeight: "1.45",
            },
            ".zx-card-title": {
              fontWeight: "600",
              marginBottom: "2px",
            },
            ".zx-card p": {
              margin: "2px 0",
            },
            ".cm-diagnosticAction": {
              backgroundColor: "var(--primary)",
              color: "var(--primary-foreground)",
              borderRadius: "4px",
              padding: "2px 8px",
              marginLeft: "0",
              marginTop: "6px",
              marginRight: "6px",
            },
            ".cm-panel.cm-panel-lint ul": {
              maxHeight: "160px",
            },
            ".cm-panels": {
              backgroundColor: "var(--card)",
              color: "var(--card-foreground)",
            },
            ".cm-panels-top": {
              borderBottom: "1px solid var(--border)",
            },
            ".cm-panels-bottom": {
              borderTop: "1px solid var(--border)",
            },
          }),
        ],
      }),
    })

    viewRef.current = view
    onViewReadyRef.current?.(view)
    return () => {
      view.destroy()
      viewRef.current = null
      onViewReadyRef.current?.(null)
    }
  }, [onChange, readOnly, smart, label])

  useEffect(() => {
    const view = viewRef.current
    if (!view) return
    view.dispatch({
      effects: [
        compartments.current.executor.reconfigure(executorFacet.of(executor)),
        compartments.current.target.reconfigure(targetFacet.of(target)),
      ],
    })
  }, [executor, target])

  useEffect(() => {
    const view = viewRef.current
    if (!view || view.state.doc.toString() === value) {
      return
    }

    view.dispatch({
      changes: { from: 0, to: view.state.doc.length, insert: value },
    })
  }, [value])

  function toggleProblems() {
    const view = viewRef.current
    if (!view) return
    if (panelOpen) closeLintPanel(view)
    else openLintPanel(view)
  }

  const problemTotal = counts.error + counts.warning + counts.info

  return (
    <div className={cn("flex min-h-0 min-w-0 flex-1 flex-col overflow-hidden rounded-md border bg-card", className)} aria-label={label}>
      <div className="flex flex-wrap items-center justify-between gap-2 border-b px-3 py-2 text-xs font-medium text-muted-foreground">
        <span>{label}</span>
        <div className="flex flex-wrap items-center justify-end gap-2">
          {smart && problemTotal > 0 ? (
            <Button
              size="sm"
              variant="outline"
              onClick={toggleProblems}
              aria-label={`${problemTotal} problems, ${panelOpen ? "hide" : "show"} list`}
              title={panelOpen ? "Hide the problem list" : "Show the problem list"}
              className="h-7 px-2 text-xs"
              data-testid="problem-count"
            >
              {counts.error > 0 ? (
                <span className="inline-flex items-center gap-1 text-destructive">
                  <CircleAlert />
                  {counts.error}
                </span>
              ) : null}
              {counts.warning > 0 ? (
                <span className="inline-flex items-center gap-1 text-amber-600 dark:text-amber-400">
                  <TriangleAlert />
                  {counts.warning}
                </span>
              ) : null}
              {counts.error === 0 && counts.warning === 0 ? <span>{counts.info} tips</span> : null}
            </Button>
          ) : null}
          {copyable ? (
            <Button
              size="sm"
              variant={copyable === "primary" ? "default" : "outline"}
              onClick={copyValue}
              disabled={!canCopy}
              aria-label={copyLabel}
              title={copyLabel}
              className="h-7 px-2 text-xs"
            >
              {copied ? <Check /> : <Copy />}
              {copied ? "Copied" : "Copy"}
            </Button>
          ) : null}
          {headerActions}
          {actionButton ? (
            <Button
              size="sm"
              variant={copyable === "primary" ? "outline" : "default"}
              onClick={actionButton.onClick}
              disabled={actionButton.disabled}
              className="h-7 px-2 text-xs"
            >
              {actionButton.icon}
              {actionButton.label}
            </Button>
          ) : null}
        </div>
      </div>
      <div ref={parentRef} className="min-h-0 flex-1 overflow-hidden" />
      {smart && touch && !readOnly ? (
        <div className="flex gap-1 overflow-x-auto border-t px-2 py-1.5" role="toolbar" aria-label="Code keys">
          {PHONE_KEYS.map((key) => (
            <button
              key={key.label}
              type="button"
              title={key.title}
              aria-label={key.title}
              className="min-w-9 shrink-0 rounded-md border bg-background px-2 py-1.5 font-mono text-sm active:bg-accent"
              // pointerdown + preventDefault keeps the editor focused, so the phone keyboard stays open.
              onPointerDown={(event) => {
                event.preventDefault()
                const view = viewRef.current
                if (!view) return
                view.focus()
                key.run(view)
              }}
            >
              {key.label}
            </button>
          ))}
        </div>
      ) : null}
    </div>
  )
}
