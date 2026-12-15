// Runs the parser check in its own worker so typing never waits for it.
import type { LuaVersion } from "@/lib/prometheusTypes"
import type { SyntaxCheckResult } from "@/worker/syntaxCheck"

interface Pending {
  resolve: (result: SyntaxCheckResult) => void
  reject: (error: Error) => void
}

let worker: Worker | null = null
let nextId = 1
const pending = new Map<number, Pending>()

function getWorker(): Worker {
  if (worker) return worker
  worker = new Worker(new URL("../worker/check.worker.ts", import.meta.url), { type: "module" })
  worker.onmessage = (event: MessageEvent<{ id: number; result?: SyntaxCheckResult; error?: string }>) => {
    const entry = pending.get(event.data.id)
    if (!entry) return
    pending.delete(event.data.id)
    if (event.data.result) entry.resolve(event.data.result)
    else entry.reject(new Error(event.data.error ?? "Syntax check failed"))
  }
  worker.onerror = (event) => {
    for (const entry of pending.values()) entry.reject(new Error(event.message || "Syntax check worker failed"))
    pending.clear()
    worker?.terminate()
    worker = null
  }
  return worker
}

export function checkSyntaxInWorker(source: string, version: LuaVersion): Promise<SyntaxCheckResult> {
  if (typeof Worker === "undefined") return Promise.reject(new Error("Workers are not available"))
  const id = nextId
  nextId += 1
  return new Promise((resolve, reject) => {
    pending.set(id, { resolve, reject })
    getWorker().postMessage({ id, source, version })
  })
}
