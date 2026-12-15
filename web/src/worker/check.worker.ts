import type { LuaVersion } from "@/lib/prometheusTypes"

import { checkSyntax } from "./syntaxCheck"

interface CheckRequest {
  id: number
  source: string
  version: LuaVersion
}

self.onmessage = async (event: MessageEvent<CheckRequest>) => {
  const { id, source, version } = event.data
  try {
    const result = await checkSyntax(source, version)
    self.postMessage({ id, result })
  } catch (error) {
    self.postMessage({ id, error: error instanceof Error ? error.message : String(error) })
  }
}
