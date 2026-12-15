// Executor functions offered by autocomplete, from the Volt docs
// (https://volt.rs/docs) and the Potassium docs
// (https://docs.potassium.pro/api-reference/introduction). Signatures follow
// the common executor naming standard; the doc lines are our own words.
//
// Each row: [name, signature, doc, where it exists, other executor's name].
// "both" means Volt and Potassium both document it. When the two executors
// name the same thing differently, each row names the other one, and the
// executor support check offers to swap them.

export type ExecutorChoice = "any" | "volt" | "potassium"
export type Availability = "both" | "volt" | "potassium"

export interface ExecutorFn {
  /** Full name, e.g. "readfile" or "crypt.hash". */
  name: string
  /** Parameters and return type, e.g. "(path: string): string". Empty for a library or value. */
  signature: string
  doc: string
  on: Availability
  /** The same thing in the other executor, when it has another name. */
  other?: string
}

export const EXECUTOR_LABELS: Record<ExecutorChoice, string> = {
  any: "Any executor",
  volt: "Volt",
  potassium: "Potassium",
}

export const EXECUTOR_DOCS: Record<Exclude<Availability, "both">, string> = {
  volt: "https://volt.rs/docs",
  potassium: "https://docs.potassium.pro/api-reference/introduction",
}

type Row = [string, string, string, Availability?, string?]

const ROWS: Row[] = [
  // Closures
  ["checkcaller", "(): boolean", "True when the executor called the running function"],
  ["clonefunction", "<T>(func: T): T", "Makes a copy of a function"],
  ["getfunctionhash", "(func: function): string", "Hash of a Lua function's bytecode and constants"],
  ["hookfunction", "<T>(func: T, hook: function): T", "Replaces a function and returns the original"],
  ["iscclosure", "(func: function): boolean", "True for a C function"],
  ["islclosure", "(func: function): boolean", "True for a Lua function"],
  ["isnewcclosure", "(func: function): boolean", "True for a function made by newcclosure"],
  ["isexecutorclosure", "(func: function): boolean", "True for a function the executor made"],
  ["isfunctionhooked", "(func: function): boolean", "True when hookfunction replaced this function"],
  ["newcclosure", "<T>(func: T): T", "Wraps a Lua function as a C function"],
  ["newlclosure", "<T>(func: T): T", "Wraps a function as a Lua function"],
  ["restorefunction", "(func: function): ()", "Undoes hookfunction on a function"],
  ["setstackhidden", "(func: function | number, hidden: boolean?): ()", "Hides a function from stack traces"],
  ["hookproto", "(proto: function, hook: function): ()", "Hooks a function prototype", "volt"],
  ["isprotohooked", "(proto: function): boolean", "True when a prototype is hooked", "volt"],
  ["restoreproto", "(proto: function): ()", "Undoes hookproto", "volt"],
  ["trampoline_call", "(func: function, ...any): ...any", "Calls a function from a clean stack", "volt"],

  // Metatable
  ["getrawmetatable", "(object: any): table", "Gets a metatable even when __metatable is locked"],
  ["setrawmetatable", "(object: any, metatable: table): ()", "Sets a metatable even when __metatable is locked"],
  ["hookmetamethod", "(object: any, method: string, hook: function): function", "Replaces a metamethod and returns the original"],
  ["getnamecallmethod", "(): string", "Name of the method in the current __namecall"],
  ["setnamecallmethod", "(name: string): ()", "Changes the method name for the current __namecall"],
  ["isreadonly", "(tbl: table): boolean", "True when a table is read-only"],
  ["setreadonly", "(tbl: table, readonly: boolean): ()", "Locks or unlocks a table"],
  ["makereadonly", "(tbl: table): ()", "Locks a table"],
  ["makewritable", "(tbl: table): ()", "Unlocks a table"],
  ["iswritable", "(tbl: table): boolean", "True when a table can be changed", "volt"],

  // Debug (added to Luau's own debug library)
  ["debug.getcallstack", "(thread: thread?): {function}", "Functions on the call stack"],
  ["debug.getconstant", "(func: function | number, index: number): any", "One constant of a function"],
  ["debug.getconstants", "(func: function | number): {any}", "All constants of a function"],
  ["debug.getinfo", "(func: function | number): table", "Info about a function: source, line, name, upvalue count"],
  ["debug.getproto", "(func: function | number, index: number, active: boolean?): function | {function}", "A function defined inside another"],
  ["debug.getprotos", "(func: function | number): {function}", "All functions defined inside a function"],
  ["debug.getstack", "(level: number, index: number?): any", "Values on the stack at a level"],
  ["debug.getupvalue", "(func: function | number, index: number): any", "One upvalue of a function"],
  ["debug.getupvalues", "(func: function | number): {any}", "All upvalues of a function"],
  ["debug.isvalidlevel", "(level: number): boolean", "True when a stack level exists"],
  ["debug.setconstant", "(func: function | number, index: number, value: any): ()", "Changes a constant of a function"],
  ["debug.setinfo", "(func: function, info: table): ()", "Changes the debug info of a function"],
  ["debug.setstack", "(level: number, index: number, value: any): ()", "Changes a value on the stack"],
  ["debug.setupvalue", "(func: function | number, index: number, value: any): ()", "Changes an upvalue of a function"],
  ["debug.validlevel", "(level: number): boolean", "True when a stack level exists", "volt"],
  ["debug.getregistry", "(): table", "The Lua registry table", "potassium"],
  ["debug.getsafeenv", "(): table", "The safe global environment", "potassium"],
  ["debug.setsafeenv", "(env: table): ()", "Sets the safe global environment", "potassium"],
  ["debug.setname", "(func: function, name: string): ()", "Renames a function in stack traces", "potassium"],
  ["getconstant", "(func: function | number, index: number): any", "Same as debug.getconstant", "volt"],
  ["getconstants", "(func: function | number): {any}", "Same as debug.getconstants", "volt"],
  ["getinfo", "(func: function | number): table", "Same as debug.getinfo", "volt"],
  ["getproto", "(func: function | number, index: number, active: boolean?): any", "Same as debug.getproto", "volt"],
  ["getprotos", "(func: function | number): {function}", "Same as debug.getprotos", "volt"],
  ["getstack", "(level: number, index: number?): any", "Same as debug.getstack", "volt"],
  ["getupvalue", "(func: function | number, index: number): any", "Same as debug.getupvalue", "volt"],
  ["getupvalues", "(func: function | number): {any}", "Same as debug.getupvalues", "volt"],
  ["setconstant", "(func: function | number, index: number, value: any): ()", "Same as debug.setconstant", "volt"],
  ["setstack", "(level: number, index: number, value: any): ()", "Same as debug.setstack", "volt"],
  ["setupvalue", "(func: function | number, index: number, value: any): ()", "Same as debug.setupvalue", "volt"],

  // Environment
  ["getgenv", "(): table", "The executor's shared global table; values here are seen by every script you run"],
  ["getrenv", "(): table", "The game's global table"],
  ["getsenv", "(script: LocalScript | ModuleScript): table", "The globals of a running game script"],
  ["gettenv", "(thread: thread): table", "The globals of a thread"],
  ["getgc", "(includeTables: boolean?): {any}", "Every function (and table) still in memory"],
  ["filtergc", "(kind: string, options: table?, returnOne: boolean?): any", "Searches memory for functions or tables that match"],
  ["getreg", "(): table", "The Lua registry"],
  ["getallthreads", "(): {thread}", "Every thread in memory"],

  // Scripts
  ["decompile", "(script: LocalScript | ModuleScript): string", "Turns a game script back into readable source"],
  ["getcallingscript", "(): BaseScript?", "The script that called the running code"],
  ["getloadedmodules", "(excludeCore: boolean?): {ModuleScript}", "ModuleScripts that have been required"],
  ["getrunningscripts", "(): {BaseScript}", "Scripts that are running now"],
  ["getscripts", "(): {BaseScript}", "Every script in the game"],
  ["getscriptbytecode", "(script: LocalScript | ModuleScript): string", "A script's compiled bytecode"],
  ["getscriptclosure", "(script: LocalScript | ModuleScript): function", "A script's main function"],
  ["getscripthash", "(script: LocalScript | ModuleScript): string", "Hash of a script's bytecode"],
  ["getscriptfromthread", "(thread: thread): BaseScript?", "The script a thread belongs to"],
  ["getscriptthread", "(script: BaseScript): thread?", "The main thread of a script"],
  ["getthreadidentity", "(): number", "The running thread's identity level"],
  ["setthreadidentity", "(identity: number): ()", "Sets the running thread's identity level"],
  ["getfunctionbytecode", "(func: function): string", "A function's compiled bytecode", "volt"],
  ["getmodules", "(): {ModuleScript}", "Every ModuleScript", "volt"],
  ["dumpbytecode", "(func: function): string", "Dumps a function's bytecode", "potassium"],

  // Reflection
  ["gethiddenproperty", "(object: Instance, property: string): (any, boolean)", "Reads a property scripts normally can't"],
  ["sethiddenproperty", "(object: Instance, property: string, value: any): boolean", "Writes a property scripts normally can't"],
  ["gethiddenproperties", "(object: Instance): table", "Every hidden property of an instance"],
  ["getproperties", "(object: Instance): table", "Every property of an instance"],
  ["isscriptable", "(object: Instance, property: string): boolean", "True when scripts can read the property"],
  ["setscriptable", "(object: Instance, property: string, scriptable: boolean): boolean", "Lets scripts read a hidden property"],
  ["isnetworkowner", "(part: BasePart): boolean", "True when your client controls the part's physics"],
  ["setsimulationradius", "(radius: number, maxRadius: number?): ()", "Sets your physics radius (does nothing on Volt)"],
  ["getsimulationradius", "(): number", "Your physics radius", "potassium"],
  ["getbspval", "(object: Instance, property: string): any", "Reads a binary-string property", "potassium"],
  ["getpcd", "(part: BasePart): (string, string)", "Physical collision data of a part", "potassium"],
  ["getproximitypromptduration", "(prompt: ProximityPrompt): number", "How long a prompt must be held", "potassium"],
  ["setproximitypromptduration", "(prompt: ProximityPrompt, duration: number): ()", "Changes how long a prompt must be held", "potassium"],

  // Instances and cache
  ["cloneref", "<T>(object: T): T", "A new reference to the same instance"],
  ["compareinstances", "(a: Instance, b: Instance): boolean", "True when two references are the same instance"],
  ["cache", "", "Instance cache library: invalidate, iscached, replace"],
  ["cache.invalidate", "(object: Instance): ()", "Drops an instance from the cache"],
  ["cache.iscached", "(object: Instance): boolean", "True when an instance is in the cache"],
  ["cache.replace", "(object: Instance, newObject: Instance): ()", "Swaps an instance in the cache"],
  ["fireclickdetector", "(detector: ClickDetector, distance: number?, event: string?): ()", "Clicks a ClickDetector"],
  ["fireproximityprompt", "(prompt: ProximityPrompt, amount: number?, skip: boolean?): ()", "Triggers a ProximityPrompt"],
  ["firetouchinterest", "(part: BasePart, other: BasePart, toggle: number): ()", "Starts (0) or ends (1) a touch between two parts"],
  ["getcallbackvalue", "(object: Instance, property: string): function?", "Reads a callback property such as OnInvoke"],
  ["getcustomasset", "(path: string, noCache: boolean?): string", "Content id for a file in the workspace folder"],
  ["gethui", "(): Folder", "A hidden folder for your GUIs"],
  ["getinstances", "(): {Instance}", "Every instance in memory"],
  ["getnilinstances", "(): {Instance}", "Instances whose Parent is nil"],
  ["getrendersteppedlist", "(): {table}", "Everything bound with BindToRenderStep"],
  ["getcallbackmember", "(object: Instance, property: string): function?", "Reads a callback property", "volt"],
  ["getinstancecache", "(): table", "The instance cache", "volt"],

  // Signals
  ["getconnections", "(signal: RBXScriptSignal): {table}", "Every connection on a signal"],
  ["firesignal", "(signal: RBXScriptSignal, ...any): ()", "Fires a signal's connections with the given arguments"],
  ["replicatesignal", "(signal: RBXScriptSignal, ...any): ()", "Fires a signal to the server"],
  ["cansignalreplicate", "(signal: RBXScriptSignal): boolean", "True when a signal can be sent to the server"],
  ["getsignalarguments", "(signal: RBXScriptSignal): {string}", "Argument types a signal takes"],
  ["getsignalargumentsinfo", "(signal: RBXScriptSignal): table", "Details about a signal's arguments"],
  ["getsignalwhitelist", "(): table", "Signals that can be sent to the server"],
  ["getconnection", "(signal: RBXScriptSignal, index: number): table?", "One connection on a signal", "potassium"],

  // Actors
  ["getactors", "(): {Actor}", "Every Actor"],
  ["run_on_actor", "(actor: Actor, code: string, ...any): ()", "Runs code inside an Actor"],
  ["create_comm_channel", "(): (number, BindableEvent)", "Makes a channel to talk between actors"],
  ["get_comm_channel", "(id: number): BindableEvent", "Gets a channel made by create_comm_channel"],
  ["get_current_actor", "(): Actor?", "The Actor running this code", "volt"],
  ["getactorstates", "(): {table}", "Every actor's Lua state", "volt"],
  ["getgamestate", "(): table", "The game's main Lua state", "volt"],
  ["getluastate", "(actor: Actor): table", "The Lua state of an Actor", "volt"],
  ["on_actor_added", "", "Signal that fires when an Actor is added", "volt"],
  ["on_actor_state_created", "", "Signal that fires when an actor state is made", "volt"],
  ["LuaStateProxy", "", "A handle to another Lua state", "volt"],
  ["getactorthreads", "(): {thread}", "Threads running in actors", "potassium"],
  ["getdeletedactors", "(): {Actor}", "Actors that were removed", "potassium"],
  ["run_on_thread", "(thread: thread, code: string, ...any): ()", "Runs code on an actor thread", "potassium"],

  // Files
  ["readfile", "(path: string): string", "Reads a file from the workspace folder"],
  ["writefile", "(path: string, data: string): ()", "Writes a file in the workspace folder"],
  ["appendfile", "(path: string, data: string): ()", "Adds text to the end of a file"],
  ["loadfile", "(path: string, chunkname: string?): (function?, string?)", "Compiles a file without running it"],
  ["dofile", "(path: string): ...any", "Runs a file"],
  ["isfile", "(path: string): boolean", "True when a file exists"],
  ["isfolder", "(path: string): boolean", "True when a folder exists"],
  ["makefolder", "(path: string): ()", "Makes a folder"],
  ["listfiles", "(path: string): {string}", "Files and folders inside a folder"],
  ["delfile", "(path: string): ()", "Deletes a file"],
  ["delfolder", "(path: string): ()", "Deletes a folder"],

  // Input
  ["keypress", "(keycode: number): ()", "Holds a key down (Windows key code)"],
  ["keyrelease", "(keycode: number): ()", "Lets go of a key"],
  ["mouse1click", "(): ()", "Left click"],
  ["mouse1press", "(): ()", "Holds the left mouse button"],
  ["mouse1release", "(): ()", "Lets go of the left mouse button"],
  ["mouse2click", "(): ()", "Right click"],
  ["mouse2press", "(): ()", "Holds the right mouse button"],
  ["mouse2release", "(): ()", "Lets go of the right mouse button"],
  ["mousemoveabs", "(x: number, y: number): ()", "Moves the mouse to a screen position"],
  ["mousemoverel", "(x: number, y: number): ()", "Moves the mouse by an amount"],
  ["mousescroll", "(pixels: number): ()", "Scrolls the mouse wheel"],
  ["iswindowactive", "(): boolean", "True when the Roblox window is focused", "volt", "isrbxactive"],
  ["isrbxactive", "(): boolean", "True when the Roblox window is focused", "potassium", "iswindowactive"],
  ["keyclick", "(keycode: number): ()", "Presses and lets go of a key", "volt", "keytap"],
  ["keytap", "(keycode: number): ()", "Presses and lets go of a key", "potassium", "keyclick"],

  // Console
  ["rconsoleprint", "(text: string): ()", "Prints to the executor's console window"],
  ["rconsoleinfo", "(text: string): ()", "Prints an info line to the console"],
  ["rconsolewarn", "(text: string): ()", "Prints a warning to the console"],
  ["rconsoleclear", "(): ()", "Clears the console"],
  ["rconsoleinput", "(): string", "Waits for a line typed in the console"],
  ["rconsoletoggle", "(): ()", "Shows or hides the console", "volt"],
  ["rconsolehidden", "(): boolean", "True when the console is hidden", "volt"],
  ["rconsoletop", "(top: boolean): ()", "Keeps the console on top", "volt"],
  ["rconsoleshow", "(): ()", "Opens the console window", "volt", "rconsolecreate"],
  ["rconsolecreate", "(): ()", "Opens the console window", "potassium", "rconsoleshow"],
  ["rconsolehide", "(): ()", "Closes the console window", "volt", "rconsoledestroy"],
  ["rconsoledestroy", "(): ()", "Closes the console window", "potassium", "rconsolehide"],
  ["rconsoleerr", "(text: string): ()", "Prints an error to the console", "volt", "rconsoleerror"],
  ["rconsoleerror", "(text: string): ()", "Prints an error to the console", "potassium", "rconsoleerr"],
  ["rconsolename", "(title: string): ()", "Sets the console title", "volt", "rconsolesettitle"],
  ["rconsolesettitle", "(title: string): ()", "Sets the console title", "potassium", "rconsolename"],

  // Crypt
  ["crypt", "", "Encryption, hashing and base64"],
  ["crypt.encrypt", "(data: string, key: string, iv: string?, mode: string?): (string, string)", "Encrypts text, returns the result and the IV"],
  ["crypt.decrypt", "(data: string, key: string, iv: string, mode: string): string", "Decrypts text"],
  ["crypt.hash", "(data: string, algorithm: string): string", "Hashes text, e.g. with sha256"],
  ["crypt.hmac", "(data: string, key: string, algorithm: string?): string", "Keyed hash of text"],
  ["crypt.random", "(size: number): string", "Random bytes"],
  ["crypt.generatekey", "(): string", "A random base64 key"],
  ["crypt.generatebytes", "(size: number): string", "Random bytes as base64"],
  ["crypt.base64encode", "(data: string): string", "Encodes text as base64"],
  ["crypt.base64decode", "(data: string): string", "Decodes base64"],
  ["lz4compress", "(data: string): string", "Compresses text with LZ4"],
  ["lz4decompress", "(data: string, size: number): string", "Decompresses LZ4 text"],

  // Drawing
  ["Drawing", "", "Draws lines, shapes and text on top of the game"],
  ["Drawing.new", "(kind: string): Drawing", 'Makes a drawing: "Line", "Circle", "Square", "Triangle", "Quad", "Text" or "Image"'],
  ["Drawing.Fonts", "", "Font numbers for Text drawings: UI, System, Plex, Monospace"],
  ["cleardrawcache", "(): ()", "Removes every drawing"],
  ["getrenderproperty", "(drawing: Drawing, property: string): any", "Reads a drawing property"],
  ["setrenderproperty", "(drawing: Drawing, property: string, value: any): ()", "Sets a drawing property"],
  ["isrenderobj", "(object: any): boolean", "True for a drawing"],
  ["DrawingImmediate", "", "Draws each frame without keeping objects"],
  ["DrawFont", "", "Custom fonts for drawings", "volt"],
  ["DrawFont.Register", "(name: string, data: string): any", "Registers a custom font", "volt"],

  // Misc
  ["request", "(options: { Url: string, Method: string?, Headers: table?, Body: string? }): { StatusCode: number, Body: string, Headers: table, Success: boolean }", "Sends an HTTP request"],
  ["identifyexecutor", "(): (string, string)", "The executor's name and version"],
  ["queueonteleport", "(code: string): ()", "Runs code in the next server after a teleport"],
  ["setclipboard", "(text: string): ()", "Copies text to the clipboard"],
  ["setrbxclipboard", "(data: string): boolean", "Copies Roblox data to the clipboard"],
  ["getfpscap", "(): number", "The FPS cap"],
  ["setfpscap", "(fps: number): ()", "Sets the FPS cap (0 = no cap)"],
  ["getfflag", "(name: string): string", "Reads a fast flag"],
  ["setfflag", "(name: string, value: string): ()", "Sets a fast flag"],
  ["gethwid", "(): string", "This computer's hardware id"],
  ["messagebox", "(text: string, caption: string, flags: number): number", "Shows a Windows message box"],
  ["saveinstance", "(options: table?): ()", "Saves the game to a place file"],
  ["saveplace", "(options: table?): ()", "Saves the game to a place file", "volt"],
  ["get_process_identifier", "(): number", "The Roblox process id", "volt"],
  ["httpget", "(url: string): string", "Downloads text from a URL", "potassium"],
  ["getfflagtype", "(name: string): string", "The type of a fast flag", "potassium"],
  ["getobjects", "(assetId: string): {Instance}", "Loads the instances of an asset", "potassium"],
  ["clearqueueonteleport", "(): ()", "Clears code queued with queueonteleport", "volt", "clearteleportqueue"],
  ["clearteleportqueue", "(): ()", "Clears code queued with queueonteleport", "potassium", "clearqueueonteleport"],
  ["isparallel", "(): boolean", "True when the code runs in parallel", "volt", "is_parallel"],
  ["is_parallel", "(): boolean", "True when the code runs in parallel", "potassium", "isparallel"],
  ["isexecutorthread", "(thread: thread?): boolean", "True for the executor's own thread", "volt", "isourthread"],
  ["isourthread", "(thread: thread?): boolean", "True for the executor's own thread", "potassium", "isexecutorthread"],
  ["VoltSignal", "", "Volt's own signal class", "volt", "PsmSignal"],
  ["PsmSignal", "", "Potassium's own signal class", "potassium", "VoltSignal"],

  // WebSocket
  ["WebSocket", "", "WebSocket client"],
  ["WebSocket.connect", "(url: string): WebSocket", "Opens a WebSocket; use :Send, :Close, .OnMessage and .OnClose"],

  // Thread hooks
  ["oth", "", "Hooks that run on the original thread"],
  ["oth.hook", "(func: function, hook: function): function", "Hooks a function, the hook runs on the original thread"],
  ["oth.unhook", "(func: function): ()", "Removes an oth hook"],
  ["oth.get_root_callback", "(): function", "The function an oth hook replaced"],
  ["oth.is_hook_thread", "(): boolean", "True inside an oth hook"],
  ["oth.get_original_thread", "(): thread", "The thread the hook was called from"],

  // RakNet
  ["raknet", "", "Low-level network packets"],
  ["raknet.add_send_hook", "(hook: function): ()", "Calls a function for every packet sent"],
  ["raknet.remove_send_hook", "(hook: function): ()", "Removes a send hook"],
  ["raknet.send", "(packet: any): ()", "Sends a packet"],
  ["raknet.is_enabled", "(): boolean", "True when RakNet hooks work", "volt"],
  ["raknet.add_receive_hook", "(hook: function): ()", "Calls a function for every packet received", "potassium"],
  ["raknet.remove_receive_hook", "(hook: function): ()", "Removes a receive hook", "potassium"],

  // Extra libraries
  ["bit", "", "Bit operations (turn on in Volt's settings)", "volt"],
  ["Regex", "", "Regular expressions", "potassium"],
  ["Regex.new", "(pattern: string): Regex", "Makes a regular expression", "potassium"],
  ["Regex.Escape", "(text: string): string", "Escapes text for use in a pattern", "potassium"],
]

export const EXECUTOR_FUNCTIONS: ExecutorFn[] = ROWS.map(([name, signature, doc, on, other]) => ({
  name,
  signature,
  doc,
  on: on ?? "both",
  ...(other ? { other } : {}),
}))

const BY_NAME = new Map(EXECUTOR_FUNCTIONS.map((fn) => [fn.name, fn]))

export function findExecutorFunction(name: string): ExecutorFn | undefined {
  return BY_NAME.get(name)
}

/** Whether the chosen executor has this function. "any" has everything. */
export function availableOn(fn: ExecutorFn, executor: ExecutorChoice): boolean {
  return executor === "any" || fn.on === "both" || fn.on === executor
}

/** "Volt", "Potassium" or "Volt + Potassium", for the completion tag. */
export function availabilityLabel(on: Availability): string {
  if (on === "both") return "Volt + Potassium"
  return EXECUTOR_LABELS[on]
}

/** Libraries whose members complete after a dot, e.g. "crypt." */
export const EXECUTOR_LIBRARIES = new Set(
  EXECUTOR_FUNCTIONS.filter((fn) => fn.name.includes(".")).map((fn) => fn.name.split(".")[0]),
)

const EXECUTOR_KEY = "zenx-editor-executor"

export function loadExecutorChoice(): ExecutorChoice {
  try {
    const saved = globalThis.localStorage?.getItem(EXECUTOR_KEY)
    if (saved === "volt" || saved === "potassium" || saved === "any") return saved
  } catch {
    // Storage blocked (private mode): fall back to the default.
  }
  return "any"
}

export function saveExecutorChoice(choice: ExecutorChoice): void {
  try {
    globalThis.localStorage?.setItem(EXECUTOR_KEY, choice)
  } catch {
    // Ignore: the choice just won't be remembered.
  }
}
