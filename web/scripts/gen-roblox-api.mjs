// Builds web/src/editor/data/robloxApi.json for the editor's Roblox completions.
//
// Source: the Roblox type definitions that luau-lsp ships (MIT license,
// https://github.com/JohnnyMorganz/luau-lsp). Run it again when Roblox adds
// services, classes or enums:
//
//   node web/scripts/gen-roblox-api.mjs            (downloads the file)
//   node web/scripts/gen-roblox-api.mjs defs.luau  (uses a local copy)
import { readFile, writeFile } from "node:fs/promises"
import path from "node:path"
import { fileURLToPath } from "node:url"

const DEFS_URL = "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.None.d.luau"
const here = path.dirname(fileURLToPath(import.meta.url))
const outFile = path.join(here, "..", "src", "editor", "data", "robloxApi.json")

// Classes whose methods are offered after `:`. Kept to what scripts use most,
// so the list stays short enough to read.
const METHOD_CLASSES = [
  "Object",
  "Instance",
  "ServiceProvider",
  "DataModel",
  "Players",
  "Player",
  "Humanoid",
  "Model",
  "PVInstance",
  "BasePart",
  "WorldRoot",
  "BaseRemoteEvent",
  "RemoteEvent",
  "UnreliableRemoteEvent",
  "RemoteFunction",
  "BindableEvent",
  "BindableFunction",
  "TweenService",
  "TweenBase",
  "RunService",
  "UserInputService",
  "HttpService",
  "TeleportService",
  "StarterGui",
  "Debris",
  "CollectionService",
  "ContextActionService",
  "VirtualUser",
  "Animator",
  "AnimationTrack",
  "Sound",
  "GuiObject",
  "GuiButton",
  "TextBox",
  "MarketplaceService",
  "PathfindingService",
  "Path",
]

function parseMetadata(text) {
  const line = text.split("\n", 1)[0]
  const match = line.match(/^--#METADATA#(\{.*\})\s*$/)
  if (!match) {
    throw new Error("No METADATA line at the top of the definitions file")
  }
  return JSON.parse(match[1])
}

function cleanType(type) {
  return type.replace(/,\s*$/, "").replace(/\s+/g, " ").trim()
}

function parseDeclaredTables(lines) {
  // declare Vector3: {
  //   new: ((x: number?, ...) -> Vector3),
  // }
  const tables = {}
  for (let i = 0; i < lines.length; i += 1) {
    const head = lines[i].match(/^declare ([A-Za-z_][A-Za-z0-9_]*): \{\s*$/)
    if (!head) {
      continue
    }
    const name = head[1]
    const members = []
    let deprecated = false
    for (i += 1; i < lines.length && !/^\}/.test(lines[i]); i += 1) {
      const line = lines[i]
      if (/^(?:\t| {4})@\[?deprecated/.test(line)) {
        deprecated = true
        continue
      }
      const member = line.match(/^(?:\t| {4})([A-Za-z_][A-Za-z0-9_]*): (.+)$/)
      if (!member) {
        continue
      }
      if (!deprecated) {
        const type = cleanType(member[2])
        const isFunction = /->/.test(type) && /^[(<]/.test(type)
        members.push({ name: member[1], kind: isFunction ? "function" : "property", type })
      }
      deprecated = false
    }
    tables[name] = members
  }
  return tables
}

function parseExternTypes(lines) {
  // declare extern type Instance extends Object with
  //   Name: string
  //   function Clone(self): Instance
  // end
  const types = {}
  for (let i = 0; i < lines.length; i += 1) {
    const head = lines[i].match(/^declare extern type ([A-Za-z_][A-Za-z0-9_]*)(?: extends ([A-Za-z_][A-Za-z0-9_]*))? with(?: end)?\s*$/)
    if (!head) {
      continue
    }
    const [, name, parent] = head
    const entry = { parent: parent ?? null, methods: [], properties: [] }
    types[name] = entry
    if (/ with end\s*$/.test(lines[i])) {
      continue
    }
    let deprecated = false
    for (i += 1; i < lines.length && !/^end\b/.test(lines[i]); i += 1) {
      const line = lines[i]
      if (/^\t@\[?deprecated/.test(line)) {
        deprecated = true
        continue
      }
      const method = line.match(/^\t+function ([A-Za-z_][A-Za-z0-9_]*)\(self(?:, )?(.*)\): (.+)$/)
      if (method) {
        if (!deprecated && /^[A-Z]/.test(method[1]) && !entry.methods.some((m) => m.name === method[1])) {
          entry.methods.push({ name: method[1], params: method[2], returns: cleanType(method[3]) })
        }
        deprecated = false
        continue
      }
      const property = line.match(/^\t([A-Za-z_][A-Za-z0-9_]*): (.+)$/)
      if (property) {
        if (!deprecated && /^[A-Z]/.test(property[1])) {
          entry.properties.push({ name: property[1], type: cleanType(property[2]) })
        }
        deprecated = false
      }
    }
  }
  return types
}

async function main() {
  const localFile = process.argv[2]
  const text = localFile ? await readFile(localFile, "utf8") : await (await fetch(DEFS_URL)).text()
  const lines = text.split(/\r?\n/)
  const metadata = parseMetadata(text)
  const tables = parseDeclaredTables(lines)
  const externs = parseExternTypes(lines)

  const enums = {}
  for (const [name, entry] of Object.entries(externs)) {
    const match = name.match(/^Enum([A-Za-z0-9_]+)_INTERNAL$/)
    if (match && entry.parent === "Enum") {
      enums[match[1]] = entry.properties.map((p) => p.name).sort()
    }
  }

  const classes = Object.keys(externs)
    .filter((name) => !/^Enum/.test(name) && !/_INTERNAL$/.test(name))
    .filter((name) => {
      // Only Instance classes, not datatypes like Vector3.
      let current = name
      for (let depth = 0; current && depth < 40; depth += 1) {
        if (current === "Instance") {
          return true
        }
        current = externs[current]?.parent
      }
      return false
    })
    .sort()

  const methods = []
  for (const className of METHOD_CLASSES) {
    const entry = externs[className]
    if (!entry) {
      console.warn(`warning: class ${className} not found`)
      continue
    }
    for (const method of entry.methods) {
      methods.push({ name: method.name, cls: className, sig: `(${method.params}): ${method.returns}` })
    }
  }

  // Datatype and library tables people type a dot after: Vector3.new, task.wait...
  const globals = {}
  for (const [name, members] of Object.entries(tables)) {
    if (members.length > 0) {
      globals[name] = members
    }
  }

  const output = {
    meta: {
      source: "luau-lsp scripts/globalTypes.None.d.luau (MIT)",
      generated: new Date().toISOString().slice(0, 10),
    },
    services: [...new Set(metadata.SERVICES)].sort(),
    creatable: [...new Set(metadata.CREATABLE_INSTANCES)].sort(),
    classes,
    enums,
    globals,
    methods,
  }
  await writeFile(outFile, `${JSON.stringify(output)}\n`)
  console.log(
    `wrote ${path.relative(process.cwd(), outFile)}: ${output.services.length} services, ${output.creatable.length} creatable, ` +
      `${classes.length} classes, ${Object.keys(enums).length} enums, ${Object.keys(globals).length} globals, ${methods.length} methods`,
  )
}

await main()
