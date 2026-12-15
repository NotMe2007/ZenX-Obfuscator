import {
  type Completion,
  type CompletionContext,
  type CompletionResult,
  snippetCompletion,
} from "@codemirror/autocomplete"
import { syntaxTree } from "@codemirror/language"

import {
  availabilityLabel,
  availableOn,
  EXECUTOR_FUNCTIONS,
  EXECUTOR_LIBRARIES,
  type ExecutorChoice,
  type ExecutorFn,
} from "./executorApi"
import { executorFacet } from "./facets"
import { KEYWORDS } from "./lexer"
import { BASE_FUNCTIONS, STD_LIBRARIES, type StdEntry } from "./luauStd"
import { DRAWING_TYPES, loadRobloxApi, type RobloxApi, SIGNAL_METHODS } from "./robloxData"
import { COMMON_SERVICES, serviceSnippetBody, SNIPPETS } from "./snippets"

const WORD = /[A-Za-z_][A-Za-z0-9_]*$/
const WORD_VALID = /^[A-Za-z_][A-Za-z0-9_]*$/

// Completions inside a string, after one of these calls.
const STRING_CONTEXTS: { pattern: RegExp; kind: "service" | "creatable" | "class" | "drawing" }[] = [
  { pattern: /:(?:GetService|FindService)\(\s*["']([A-Za-z]*)$/, kind: "service" },
  { pattern: /Instance\.new\(\s*["']([A-Za-z]*)$/, kind: "creatable" },
  {
    pattern:
      /:(?:IsA|FindFirstChildOfClass|FindFirstChildWhichIsA|FindFirstAncestorOfClass|FindFirstAncestorWhichIsA|FindFirstDescendantOfClass)\(\s*["']([A-Za-z]*)$/,
    kind: "class",
  },
  { pattern: /Drawing\.new\(\s*["']([A-Za-z]*)$/, kind: "drawing" },
]

const COMMON_SERVICE_RANK = new Map(COMMON_SERVICES.map((name, index) => [name, index]))

function signatureInfo(signature: string, doc: string, extra?: string): string {
  const lines = [signature, doc, extra].filter(Boolean)
  return lines.join("\n")
}

/** `name(…)` with the cursor between the brackets, or just the name for values. */
function callApply(name: string, signature: string): string | undefined {
  if (!signature.startsWith("(") && !signature.startsWith("<")) return undefined
  const noArgs = /^(?:<[^>]*>)?\(\)/.test(signature)
  return noArgs ? `${name}()` : undefined
}

function functionCompletion(
  name: string,
  signature: string,
  doc: string,
  options: { detail?: string; boost?: number; extraInfo?: string; type?: string } = {},
): Completion {
  const isFunction = signature.startsWith("(") || signature.startsWith("<")
  const info = signatureInfo(signature ? `${name}${signature}` : name, doc, options.extraInfo)
  const base = {
    label: name,
    detail: options.detail,
    info,
    boost: options.boost,
    type: options.type ?? (isFunction ? "function" : "variable"),
  }
  if (!isFunction) return base
  const noArgs = callApply(name, signature)
  if (noArgs) return { ...base, apply: noArgs }
  return snippetCompletion(`${name}(\${})`, base)
}

function executorCompletion(fn: ExecutorFn, label: string, executor: ExecutorChoice): Completion {
  const tag = availabilityLabel(fn.on)
  const extra = fn.other ? `Same as ${fn.other} on the other executor` : undefined
  return functionCompletion(label, fn.signature, fn.doc, {
    detail: `executor · ${tag}`,
    // With "Any", names both executors have come before single-executor ones.
    boost: executor === "any" && fn.on !== "both" ? -2 : -1,
    extraInfo: extra,
    type: fn.signature ? "function" : "namespace",
  })
}

function stdCompletion(entry: StdEntry, label = entry.name, detail?: string): Completion {
  return functionCompletion(label, entry.signature, entry.doc, { detail })
}

function inStringOrComment(context: CompletionContext): "string" | "comment" | null {
  const node = syntaxTree(context.state).resolveInner(context.pos, -1)
  if (node.name.startsWith("comment")) return "comment"
  if (node.name.startsWith("string")) {
    // At the closing quote's far side we're outside the string.
    if (node.to === context.pos && node.to - node.from > 1) {
      const last = context.state.sliceDoc(node.to - 1, node.to)
      const first = context.state.sliceDoc(node.from, node.from + 1)
      if (last === first && (last === '"' || last === "'" || last === "`")) return null
    }
    return "string"
  }
  return null
}

function stringContextCompletions(api: RobloxApi, kind: (typeof STRING_CONTEXTS)[number]["kind"]): Completion[] {
  switch (kind) {
    case "service":
      return api.services.map((name) => ({
        label: name,
        type: "class",
        detail: "service",
        boost: COMMON_SERVICE_RANK.has(name) ? 20 - (COMMON_SERVICE_RANK.get(name) ?? 0) / 2 : 0,
      }))
    case "creatable":
      return api.creatable.map((name) => ({ label: name, type: "class" }))
    case "class":
      return api.classes.map((name) => ({ label: name, type: "class" }))
    case "drawing":
      return DRAWING_TYPES.map((name) => ({ label: name, type: "class", detail: "Drawing" }))
  }
}

function memberCompletions(
  api: RobloxApi | null,
  object: string,
  executor: ExecutorChoice,
): Completion[] | null {
  const options: Completion[] = []
  if (object === "Enum") {
    if (!api) return null
    for (const name of Object.keys(api.enums)) {
      options.push({ label: name, type: "enum" })
    }
    return options
  }
  const std = STD_LIBRARIES[object]
  if (std) {
    for (const entry of std) options.push(stdCompletion(entry, entry.name, object))
  }
  const robloxMembers = api?.globals[object]
  if (robloxMembers) {
    for (const member of robloxMembers) {
      if (options.some((option) => option.label === member.name)) continue
      options.push({
        label: member.name,
        type: member.kind === "function" ? "function" : "property",
        detail: object,
        info: `${object}.${member.name}: ${member.type}`,
      })
    }
  }
  if (EXECUTOR_LIBRARIES.has(object)) {
    const prefix = `${object}.`
    for (const fn of EXECUTOR_FUNCTIONS) {
      if (!fn.name.startsWith(prefix) || !availableOn(fn, executor)) continue
      const label = fn.name.slice(prefix.length)
      if (options.some((option) => option.label === label)) continue
      options.push(executorCompletion(fn, label, executor))
    }
  }
  return options.length > 0 ? options : null
}

function enumItemCompletions(api: RobloxApi, enumName: string): Completion[] | null {
  const items = api.enums[enumName]
  if (!items) return null
  return items.map((item) => ({ label: item, type: "enum", detail: enumName }))
}

function methodCompletions(api: RobloxApi | null): Completion[] {
  const seen = new Map<string, Completion>()
  const methods = [...SIGNAL_METHODS, ...(api?.methods ?? [])]
  for (const method of methods) {
    if (seen.has(method.name)) continue
    seen.set(
      method.name,
      functionCompletion(method.name, method.sig, "", {
        detail: method.cls,
        boost: method.cls === "RBXScriptSignal" ? 5 : 0,
      }),
    )
  }
  return [...seen.values()]
}

/** Every name written in the document, for plain word completion. */
function documentWords(text: string, current: string): Completion[] {
  const words = new Set<string>()
  const limit = Math.min(text.length, 300_000)
  const pattern = /[A-Za-z_][A-Za-z0-9_]{2,}/g
  const slice = text.slice(0, limit)
  for (const match of slice.matchAll(pattern)) {
    if (match[0] !== current) words.add(match[0])
  }
  for (const keyword of KEYWORDS) words.delete(keyword)
  return [...words].map((word) => ({ label: word, type: "text", boost: -5 }))
}

const KEYWORD_COMPLETIONS: Completion[] = [...KEYWORDS].map((keyword) => ({
  label: keyword,
  type: "keyword",
  boost: -3,
}))

function snippetOptions(atLineStart: boolean): Completion[] {
  return SNIPPETS.map((snippet) =>
    snippetCompletion(snippet.body, {
      label: snippet.label,
      detail: `snippet · ${snippet.worksIn === "executor" ? "executor" : snippet.worksIn === "roblox" ? "Roblox" : "Lua"}`,
      info: `${snippet.detail}\n\n${snippet.body.replace(/\$\{\d+:([^}]*)\}/g, "$1").replace(/\$\{\d*\}/g, "")}`,
      type: "snippet",
      // Snippets win over a plain name with the same spelling.
      boost: atLineStart ? 10 : 8,
    }),
  )
}

function serviceShortcuts(api: RobloxApi): Completion[] {
  return api.services.map((name) =>
    snippetCompletion(serviceSnippetBody(name), {
      label: name,
      detail: "local … = game:GetService",
      info: `local ${name} = game:GetService("${name}")`,
      type: "class",
      boost: COMMON_SERVICE_RANK.has(name) ? 4 : -4,
    }),
  )
}

function globalCompletions(api: RobloxApi | null, executor: ExecutorChoice, atLineStart: boolean): Completion[] {
  const options: Completion[] = [...KEYWORD_COMPLETIONS, ...snippetOptions(atLineStart)]
  for (const entry of BASE_FUNCTIONS) options.push(stdCompletion(entry))
  for (const lib of Object.keys(STD_LIBRARIES)) {
    options.push({ label: lib, type: "namespace", detail: "library" })
  }
  if (api) {
    for (const name of Object.keys(api.globals)) {
      if (STD_LIBRARIES[name]) continue
      options.push({ label: name, type: "namespace", detail: "Roblox" })
    }
    options.push({ label: "Enum", type: "namespace", detail: "Roblox" })
    if (atLineStart) options.push(...serviceShortcuts(api))
  }
  for (const fn of EXECUTOR_FUNCTIONS) {
    if (fn.name.includes(".") || !availableOn(fn, executor)) continue
    options.push(executorCompletion(fn, fn.name, executor))
  }
  // One entry per label: the first one wins (snippets before plain names).
  const seen = new Set<string>()
  return options.filter((option) => {
    const key = `${option.label}\u0000${option.type === "snippet" ? "s" : "n"}`
    if (seen.has(key)) return false
    seen.add(key)
    return true
  })
}

/**
 * The editor's completion source: snippets, Luau and Roblox names, executor
 * functions, `GetService("` services, `Instance.new("` classes, `Enum.` and
 * `:` methods.
 */
export async function luauCompletions(context: CompletionContext): Promise<CompletionResult | null> {
  const executor = context.state.facet(executorFacet)
  const line = context.state.doc.lineAt(context.pos)
  const before = line.text.slice(0, context.pos - line.from)
  const where = inStringOrComment(context)

  if (where === "comment") return null

  if (where === "string") {
    for (const entry of STRING_CONTEXTS) {
      const match = before.match(entry.pattern)
      if (!match) continue
      const api = await loadRobloxApi()
      return {
        from: context.pos - match[1].length,
        options: stringContextCompletions(api, entry.kind),
        validFor: /^[A-Za-z]*$/,
      }
    }
    return null
  }

  // Enum.KeyCode.E
  const enumItem = before.match(/\bEnum\.([A-Za-z0-9_]+)\.([A-Za-z0-9_]*)$/)
  if (enumItem) {
    const api = await loadRobloxApi()
    const options = enumItemCompletions(api, enumItem[1])
    if (!options) return null
    return { from: context.pos - enumItem[2].length, options, validFor: WORD_VALID }
  }

  // crypt.hash, math.floor, Enum.KeyCode, task.wait
  const member = before.match(/(?:^|[^.:\w])([A-Za-z_][A-Za-z0-9_]*)\.([A-Za-z_][A-Za-z0-9_]*)?$/)
  if (member) {
    const object = member[1]
    const api = await loadRobloxApi()
    const options = memberCompletions(api, object, executor)
    if (!options) return null
    return { from: context.pos - (member[2]?.length ?? 0), options, validFor: WORD_VALID }
  }

  // obj:FindFirstChild
  const method = before.match(/[\w)\]"']:([A-Za-z_][A-Za-z0-9_]*)?$/)
  if (method) {
    const api = await loadRobloxApi()
    return { from: context.pos - (method[1]?.length ?? 0), options: methodCompletions(api), validFor: WORD_VALID }
  }

  const word = context.matchBefore(WORD)
  if (!word) return null
  if (!context.explicit && word.to - word.from < 2) return null
  const typed = word.text
  const beforeWord = before.slice(0, before.length - typed.length)
  // Right after a dot or colon that didn't match above (e.g. `a.b.c`): nothing to offer.
  if (/[.:]$/.test(beforeWord)) return null
  // A finished keyword like `end` or `then`: keep Enter for a new line. Only the
  // snippets with that exact name (if, while, repeat) stay.
  if (KEYWORDS.has(typed) && !context.explicit) {
    const exact = snippetOptions(true).filter((option) => option.label === typed)
    return exact.length > 0 ? { from: word.from, options: exact, validFor: WORD_VALID } : null
  }
  const atLineStart = beforeWord.trim() === ""
  const api = await loadRobloxApi()
  const options = globalCompletions(api, executor, atLineStart)
  const known = new Set(options.map((option) => option.label))
  for (const option of documentWords(context.state.doc.toString(), typed)) {
    if (!known.has(option.label)) options.push(option)
  }
  return { from: word.from, options, validFor: WORD_VALID }
}
