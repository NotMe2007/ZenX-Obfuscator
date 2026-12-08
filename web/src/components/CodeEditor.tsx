import { StreamLanguage, defaultHighlightStyle, syntaxHighlighting } from "@codemirror/language"
import { lua } from "@codemirror/legacy-modes/mode/lua"
import { EditorState } from "@codemirror/state"
import { EditorView, highlightActiveLine, highlightActiveLineGutter, lineNumbers } from "@codemirror/view"
import { Check, Copy } from "lucide-react"
import type { ReactNode } from "react"
import { useEffect, useRef, useState } from "react"
import { toast } from "sonner"

import { cn } from "@/lib/utils"
import { Button } from "@/components/ui/button"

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
  actionButton?: {
    label: string
    icon?: ReactNode
    onClick: () => void
    disabled?: boolean
  }
}

async function writeClipboard(text: string) {
  try {
    await navigator.clipboard.writeText(text)
    return true
  } catch {
    // Older browsers, or no clipboard permission: copy through a hidden textarea.
    const area = document.createElement("textarea")
    area.value = text
    area.setAttribute("readonly", "")
    area.style.position = "fixed"
    area.style.opacity = "0"
    document.body.appendChild(area)
    area.select()
    let ok = false
    try {
      ok = document.execCommand("copy")
    } catch {
      ok = false
    }
    area.remove()
    return ok
  }
}

export function CodeEditor({ value, onChange, readOnly = false, label, className, copyable = false, copyLabel = "Copy", actionButton }: CodeEditorProps) {
  const [copied, setCopied] = useState(false)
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

  useEffect(() => {
    if (!parentRef.current) {
      return
    }

    const view = new EditorView({
      parent: parentRef.current,
      state: EditorState.create({
        doc: valueRef.current,
        extensions: [
          lineNumbers(),
          highlightActiveLineGutter(),
          highlightActiveLine(),
          StreamLanguage.define(lua),
          syntaxHighlighting(defaultHighlightStyle, { fallback: true }),
          EditorView.lineWrapping,
          EditorView.editable.of(!readOnly),
          EditorState.readOnly.of(readOnly),
          EditorView.updateListener.of((update) => {
            if (update.docChanged) {
              onChange?.(update.state.doc.toString())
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
          }),
        ],
      }),
    })

    viewRef.current = view
    return () => {
      view.destroy()
      viewRef.current = null
    }
  }, [onChange, readOnly])

  useEffect(() => {
    const view = viewRef.current
    if (!view || view.state.doc.toString() === value) {
      return
    }

    view.dispatch({
      changes: { from: 0, to: view.state.doc.length, insert: value },
    })
  }, [value])

  return (
    <div className={cn("flex min-h-0 min-w-0 flex-1 flex-col overflow-hidden rounded-md border bg-card", className)} aria-label={label}>
      <div className="flex items-center justify-between gap-2 border-b px-3 py-2 text-xs font-medium text-muted-foreground">
        <span>{label}</span>
        <div className="flex items-center gap-2">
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
    </div>
  )
}
