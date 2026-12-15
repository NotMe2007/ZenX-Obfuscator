// One shape for every problem the editor finds, whichever check found it.

export type Severity = "error" | "warning" | "info"

export interface TextChange {
  from: number
  to: number
  insert: string
}

export interface ProblemFix {
  /** Button text, e.g. "Use ~=". */
  label: string
  changes: TextChange[]
}

export interface Problem {
  from: number
  to: number
  severity: Severity
  /** Key into the explain catalog (explain.ts). */
  code: string
  /** One short line, shown in lists and the Obfuscate guard. */
  message: string
  /** Values the explain card fills in, e.g. { kind: "function", line: "3" }. */
  data?: Record<string, string>
  fix?: ProblemFix
}

export function lineAndColumn(source: string, offset: number): { line: number; column: number } {
  let line = 1
  let lineStart = 0
  for (let index = source.indexOf("\n"); index !== -1 && index < offset; index = source.indexOf("\n", index + 1)) {
    line += 1
    lineStart = index + 1
  }
  return { line, column: offset - lineStart + 1 }
}

/** Offset of a 1-based line and column, clamped to the text. */
export function offsetAt(source: string, line: number, column: number): number {
  let offset = 0
  for (let current = 1; current < line; current += 1) {
    const next = source.indexOf("\n", offset)
    if (next === -1) return source.length
    offset = next + 1
  }
  const lineEnd = source.indexOf("\n", offset)
  const end = lineEnd === -1 ? source.length : lineEnd
  return Math.min(offset + Math.max(0, column - 1), end)
}

export function countBySeverity(problems: Problem[]): Record<Severity, number> {
  const counts: Record<Severity, number> = { error: 0, warning: 0, info: 0 }
  for (const problem of problems) counts[problem.severity] += 1
  return counts
}
