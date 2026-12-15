import { Facet } from "@codemirror/state"

import type { LuaVersion } from "@/lib/prometheusTypes"

import type { ExecutorChoice } from "./executorApi"

/** Which executor the user picked in the editor settings. */
export const executorFacet = Facet.define<ExecutorChoice, ExecutorChoice>({
  combine: (values) => values[values.length - 1] ?? "any",
})

/** The Lua version the obfuscator targets (the page's Lua version select). */
export const targetFacet = Facet.define<LuaVersion, LuaVersion>({
  combine: (values) => values[values.length - 1] ?? "LuaU",
})
