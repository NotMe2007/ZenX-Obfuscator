// Luau's standard library and base functions, for autocomplete and hover.
// The Roblox type file covers task, debug, utf8 and the Roblox data types;
// this file covers the rest. Doc lines are our own words.

export interface StdEntry {
  name: string
  signature: string
  doc: string
}

type Row = [string, string, string]

const BASE: Row[] = [
  ["print", "(...any): ()", "Prints to the output"],
  ["warn", "(...any): ()", "Prints a yellow warning"],
  ["error", "(message: any, level: number?): never", "Stops with an error"],
  ["assert", "<T>(value: T, message: string?): T", "Errors when value is false or nil"],
  ["pairs", "(t: table): iterator", "Loops over every key of a table"],
  ["ipairs", "(t: table): iterator", "Loops over a list in order, stops at the first nil"],
  ["next", "(t: table, key: any?): (any, any)", "The next key and value of a table"],
  ["select", '(index: number | "#", ...any): ...any', 'Picks arguments from index on, or counts them with "#"'],
  ["type", "(value: any): string", "The Lua type name, e.g. \"table\""],
  ["typeof", "(value: any): string", "The Roblox type name, e.g. \"Instance\" or \"Vector3\""],
  ["tostring", "(value: any): string", "Turns a value into text"],
  ["tonumber", "(value: any, base: number?): number?", "Turns text into a number, or nil"],
  ["pcall", "(func: function, ...any): (boolean, ...any)", "Calls a function and catches errors"],
  ["xpcall", "(func: function, handler: function, ...any): (boolean, ...any)", "Calls a function, sends errors to handler"],
  ["rawget", "(t: table, key: any): any", "Reads a table without metamethods"],
  ["rawset", "(t: table, key: any, value: any): table", "Writes a table without metamethods"],
  ["rawequal", "(a: any, b: any): boolean", "Compares without metamethods"],
  ["rawlen", "(t: table | string): number", "Length without metamethods"],
  ["setmetatable", "<T>(t: T, mt: table?): T", "Gives a table a metatable"],
  ["getmetatable", "(value: any): table?", "A value's metatable"],
  ["unpack", "(list: table, i: number?, j: number?): ...any", "Returns the items of a list (same as table.unpack)"],
  ["require", "(module: ModuleScript | number): any", "Runs a ModuleScript once and returns its result"],
  ["collectgarbage", '(option: "count"): number', "Memory used, in KB"],
  ["newproxy", "(addMetatable: boolean?): userdata", "An empty userdata"],
  ["gcinfo", "(): number", "Memory used, in KB"],
  ["getfenv", "(target: function | number?): table", "A function's environment (old Lua)"],
  ["setfenv", "(target: function | number, env: table): ()", "Sets a function's environment (old Lua)"],
  ["loadstring", "(source: string, chunkname: string?): (function?, string?)", "Compiles text into a function"],
  ["tick", "(): number", "Seconds since 1970 (old, use os.clock or time)"],
  ["time", "(): number", "Seconds since the game started"],
  ["elapsedTime", "(): number", "Seconds since Roblox started"],
  ["wait", "(seconds: number?): number", "Old wait, use task.wait"],
  ["spawn", "(func: function): ()", "Old spawn, use task.spawn"],
  ["delay", "(seconds: number, func: function): ()", "Old delay, use task.delay"],
  ["game", "", "The DataModel: the whole game"],
  ["workspace", "", "The Workspace service"],
  ["script", "", "The script that is running"],
  ["shared", "", "A table every script can see"],
  ["_G", "", "The global table"],
  ["_VERSION", "", 'The Lua version, "Luau"'],
]

const LIBRARIES: Record<string, Row[]> = {
  math: [
    ["abs", "(x: number): number", "Distance from zero"],
    ["ceil", "(x: number): number", "Rounds up"],
    ["floor", "(x: number): number", "Rounds down"],
    ["round", "(x: number): number", "Rounds to the nearest whole number"],
    ["clamp", "(x: number, min: number, max: number): number", "Keeps x between min and max"],
    ["min", "(...number): number", "The smallest number"],
    ["max", "(...number): number", "The biggest number"],
    ["random", "(m: number?, n: number?): number", "A random number; with m, n a whole number from m to n"],
    ["randomseed", "(seed: number): ()", "Seeds math.random"],
    ["sqrt", "(x: number): number", "Square root"],
    ["pow", "(x: number, y: number): number", "x to the power y"],
    ["exp", "(x: number): number", "e to the power x"],
    ["log", "(x: number, base: number?): number", "Logarithm"],
    ["log10", "(x: number): number", "Base-10 logarithm"],
    ["sin", "(x: number): number", "Sine (radians)"],
    ["cos", "(x: number): number", "Cosine (radians)"],
    ["tan", "(x: number): number", "Tangent (radians)"],
    ["asin", "(x: number): number", "Arc sine"],
    ["acos", "(x: number): number", "Arc cosine"],
    ["atan", "(x: number): number", "Arc tangent"],
    ["atan2", "(y: number, x: number): number", "Angle of the point (x, y)"],
    ["rad", "(degrees: number): number", "Degrees to radians"],
    ["deg", "(radians: number): number", "Radians to degrees"],
    ["sign", "(x: number): number", "-1, 0 or 1"],
    ["fmod", "(x: number, y: number): number", "Remainder of x / y"],
    ["modf", "(x: number): (number, number)", "Whole and fraction parts"],
    ["noise", "(x: number, y: number?, z: number?): number", "Perlin noise"],
    ["lerp", "(a: number, b: number, t: number): number", "The point t of the way from a to b"],
    ["map", "(x: number, inMin: number, inMax: number, outMin: number, outMax: number): number", "Maps x from one range to another"],
    ["huge", "", "Infinity"],
    ["pi", "", "3.14159..."],
  ],
  string: [
    ["format", "(format: string, ...any): string", 'Builds text from a pattern, e.g. "%d coins"'],
    ["sub", "(s: string, i: number, j: number?): string", "Part of the text from i to j"],
    ["len", "(s: string): number", "Length of the text"],
    ["lower", "(s: string): string", "Lowercase"],
    ["upper", "(s: string): string", "Uppercase"],
    ["find", "(s: string, pattern: string, init: number?, plain: boolean?): (number?, number?)", "Where a pattern is in the text"],
    ["match", "(s: string, pattern: string, init: number?): ...string?", "The part of the text a pattern matches"],
    ["gmatch", "(s: string, pattern: string): iterator", "Loops over every match"],
    ["gsub", "(s: string, pattern: string, repl: string | table | function, n: number?): (string, number)", "Replaces matches"],
    ["split", "(s: string, separator: string?): {string}", "Splits text into a list"],
    ["rep", "(s: string, n: number, sep: string?): string", "Repeats text"],
    ["reverse", "(s: string): string", "Reverses text"],
    ["byte", "(s: string, i: number?, j: number?): ...number", "Character codes"],
    ["char", "(...number): string", "Text from character codes"],
    ["pack", "(format: string, ...any): string", "Packs values into binary text"],
    ["unpack", "(format: string, s: string, pos: number?): ...any", "Reads values from binary text"],
    ["packsize", "(format: string): number", "Size of a pack format"],
  ],
  table: [
    ["insert", "(t: table, value: any) | (t: table, pos: number, value: any)", "Adds an item to a list"],
    ["remove", "(t: table, pos: number?): any", "Removes an item from a list and returns it"],
    ["find", "(t: table, value: any, init: number?): number?", "Index of a value in a list"],
    ["clear", "(t: table): ()", "Empties a table but keeps it"],
    ["clone", "<T>(t: T): T", "A shallow copy of a table"],
    ["concat", "(t: table, sep: string?, i: number?, j: number?): string", "Joins a list of text"],
    ["sort", "(t: table, comp: function?): ()", "Sorts a list in place"],
    ["unpack", "(t: table, i: number?, j: number?): ...any", "Returns the items of a list"],
    ["pack", "(...any): table", "Puts the arguments in a table with n"],
    ["create", "(count: number, value: any?): table", "A list of count copies of value"],
    ["freeze", "<T>(t: T): T", "Makes a table read-only"],
    ["isfrozen", "(t: table): boolean", "True when a table is read-only"],
    ["move", "(a: table, f: number, e: number, t: number, b: table?): table", "Copies a range of a list"],
    ["maxn", "(t: table): number", "The biggest number key"],
    ["getn", "(t: table): number", "Old length, use #t"],
    ["foreach", "(t: table, f: function): ()", "Old loop, use pairs"],
    ["foreachi", "(t: table, f: function): ()", "Old loop, use ipairs"],
  ],
  coroutine: [
    ["create", "(f: function): thread", "Makes a coroutine"],
    ["resume", "(co: thread, ...any): (boolean, ...any)", "Starts or continues a coroutine"],
    ["yield", "(...any): ...any", "Pauses the running coroutine"],
    ["wrap", "(f: function): function", "A function that resumes a new coroutine"],
    ["status", "(co: thread): string", '"running", "suspended", "normal" or "dead"'],
    ["running", "(): thread", "The running coroutine"],
    ["isyieldable", "(): boolean", "True when the code can yield"],
    ["close", "(co: thread): (boolean, any?)", "Stops a coroutine"],
  ],
  bit32: [
    ["band", "(...number): number", "Bitwise and"],
    ["bor", "(...number): number", "Bitwise or"],
    ["bxor", "(...number): number", "Bitwise xor"],
    ["bnot", "(x: number): number", "Bitwise not"],
    ["btest", "(...number): boolean", "True when the bitwise and is not 0"],
    ["lshift", "(x: number, disp: number): number", "Shifts left"],
    ["rshift", "(x: number, disp: number): number", "Shifts right"],
    ["arshift", "(x: number, disp: number): number", "Shifts right, keeping the sign"],
    ["lrotate", "(x: number, disp: number): number", "Rotates left"],
    ["rrotate", "(x: number, disp: number): number", "Rotates right"],
    ["extract", "(n: number, field: number, width: number?): number", "Reads some bits"],
    ["replace", "(n: number, v: number, field: number, width: number?): number", "Writes some bits"],
    ["countlz", "(n: number): number", "Leading zero bits"],
    ["countrz", "(n: number): number", "Trailing zero bits"],
    ["byteswap", "(n: number): number", "Swaps byte order"],
  ],
  os: [
    ["time", "(t: table?): number", "Seconds since 1970"],
    ["clock", "(): number", "High-precision timer, for measuring time"],
    ["date", "(format: string?, time: number?): string | table", "Formats a date"],
    ["difftime", "(t2: number, t1: number): number", "Seconds between two times"],
  ],
  buffer: [
    ["create", "(size: number): buffer", "A block of bytes"],
    ["fromstring", "(s: string): buffer", "A buffer from text"],
    ["tostring", "(b: buffer): string", "Text from a buffer"],
    ["len", "(b: buffer): number", "Size in bytes"],
    ["copy", "(target: buffer, offset: number, source: buffer, sourceOffset: number?, count: number?): ()", "Copies bytes"],
    ["fill", "(b: buffer, offset: number, value: number, count: number?): ()", "Fills bytes"],
    ["readu8", "(b: buffer, offset: number): number", "Reads an unsigned byte"],
    ["writeu8", "(b: buffer, offset: number, value: number): ()", "Writes an unsigned byte"],
    ["readi32", "(b: buffer, offset: number): number", "Reads a 32-bit integer"],
    ["writei32", "(b: buffer, offset: number, value: number): ()", "Writes a 32-bit integer"],
    ["readf64", "(b: buffer, offset: number): number", "Reads a 64-bit float"],
    ["writef64", "(b: buffer, offset: number, value: number): ()", "Writes a 64-bit float"],
    ["readstring", "(b: buffer, offset: number, count: number): string", "Reads text"],
    ["writestring", "(b: buffer, offset: number, value: string, count: number?): ()", "Writes text"],
  ],
}

function toEntries(rows: Row[]): StdEntry[] {
  return rows.map(([name, signature, doc]) => ({ name, signature, doc }))
}

export const BASE_FUNCTIONS: StdEntry[] = toEntries(BASE)

export const STD_LIBRARIES: Record<string, StdEntry[]> = Object.fromEntries(
  Object.entries(LIBRARIES).map(([lib, rows]) => [lib, toEntries(rows)]),
)

const BASE_BY_NAME = new Map(BASE_FUNCTIONS.map((entry) => [entry.name, entry]))

export function findBaseFunction(name: string): StdEntry | undefined {
  return BASE_BY_NAME.get(name)
}
