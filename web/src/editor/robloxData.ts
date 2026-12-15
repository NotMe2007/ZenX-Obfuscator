// The Roblox API list (services, classes, enums, globals, methods) is about
// 34 KB gzipped, so it loads on first use instead of with the page.

export interface RobloxMember {
  name: string
  kind: "function" | "property"
  type: string
}

export interface RobloxMethod {
  name: string
  /** The class that declares it, e.g. "Instance". */
  cls: string
  /** Parameters and return type, e.g. "(name: string): Instance?". */
  sig: string
}

export interface RobloxApi {
  meta: { source: string; generated: string }
  services: string[]
  creatable: string[]
  classes: string[]
  enums: Record<string, string[]>
  globals: Record<string, RobloxMember[]>
  methods: RobloxMethod[]
}

let loaded: RobloxApi | null = null
let loading: Promise<RobloxApi> | null = null

export function loadRobloxApi(): Promise<RobloxApi> {
  if (loaded) return Promise.resolve(loaded)
  if (!loading) {
    loading = import("./data/robloxApi.json").then((module) => {
      loaded = (module.default ?? module) as RobloxApi
      return loaded
    })
  }
  return loading
}

/** The list if it has loaded already, else null (and starts loading it). */
export function robloxApiNow(): RobloxApi | null {
  if (!loaded) void loadRobloxApi()
  return loaded
}

/** Types Drawing.new accepts. */
export const DRAWING_TYPES = ["Line", "Circle", "Square", "Triangle", "Quad", "Text", "Image"]

/** Methods every RBXScriptSignal and RBXScriptConnection has. */
export const SIGNAL_METHODS: RobloxMethod[] = [
  { name: "Connect", cls: "RBXScriptSignal", sig: "(callback: (...any) -> ()): RBXScriptConnection" },
  { name: "Once", cls: "RBXScriptSignal", sig: "(callback: (...any) -> ()): RBXScriptConnection" },
  { name: "Wait", cls: "RBXScriptSignal", sig: "(): ...any" },
  { name: "ConnectParallel", cls: "RBXScriptSignal", sig: "(callback: (...any) -> ()): RBXScriptConnection" },
  { name: "Disconnect", cls: "RBXScriptConnection", sig: "(): ()" },
]
