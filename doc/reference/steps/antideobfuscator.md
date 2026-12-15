# Step: AntiDeobfuscator

Constructor key: `AntiDeobfuscator`

Added in ZenX Obfuscator (not part of the original Prometheus).

Checks at startup for the fake environment that common Roblox deobfuscator
sandboxes run scripts in (fixed fake `PlaceId`, `JobId`, `UserId`, executor
name, a mocked `debug` library) and stops the script there.

## Settings

| Key | Type | Default | Notes |
| --- | --- | --- | --- |
| `CrashMode` | enum | `"loop"` | `"loop"` (hang), `"memory"` (allocate until it stops) or `"error"` (throw `Message`) |
| `Message` | string | `"Access Denied"` | error text for `CrashMode = "error"` |
| `CheckPlaceId` | boolean | `true` | fake `PlaceId` 123456 |
| `CheckJobId` | boolean | `true` | fake `JobId` starting with `deadbeef` |
| `CheckExecutor` | boolean | `true` | `identifyexecutor` returning the fake `Synapse X`, `2.0.0` pair |
| `CheckEnvProxy` | boolean | `true` | `getgenv()` printing as `EnvProxy` |
| `CheckHttpPayload` | boolean | `false` | fake HTTP payload; off because it makes every run send a web request |
| `CheckUserId` | boolean | `true` | fake `UserId` 1 |
| `CheckDebugMock` | boolean | `true` | `debug.getinfo` reporting a `mock` source |
| `CheckSandbox` | boolean | `false` | behaviour checks against mock environments and env loggers, see below. Off until it has been tested on more executors |
| `Obfuscate` | boolean | `true` | hide the detection strings |

## CheckSandbox

Tests what core functions do, never whether a function is hooked (executors
hook functions on purpose and keep their hooks native). It stops the script when:

- `pcall`, `xpcall`, `error`, `select`, `type`, `rawget`, `setmetatable`,
  `string.byte`, `string.char`, `string.sub`, `table.concat` or `math.floor`
  is a plain Lua function instead of a built-in (checked with `debug.info`
  on Luau, `debug.getinfo` elsewhere; with no `debug` library this check is skipped).
- `pcall`, `xpcall` and `error` do not hand back the exact error object, the
  `xpcall` handler is not called exactly once, `select("#", ...)` miscounts
  nils, or `pcall` never calls its function.
- `setfenv` then `getfenv` on a new function does not give back the same table
  (Lua 5.1 and Luau; it never touches the script's own environment, so Luau
  keeps its fast paths).
- `game` exists but is not a real Roblox Instance (not userdata, no `typeof`,
  or `typeof(game) ~= "Instance"`), or reading a made-up member of it does
  not error.

Any check that errors is skipped, so it can only miss, never stop a real run.
It catches the common env loggers and mock-environment dumpers, not a person
who rebuilds a full Roblox environment. Cost: no measurable speed change. It
is about 1 KB of Lua, which comes out at about 20 KB in a `RobloxVM` build
(a fixed amount, not per script size).

## Example

```lua
{ Name = "AntiDeobfuscator", Settings = { CrashMode = "error", Message = "Get the real copy from our Discord." } }
```

## Notes

- Put it first, so the check runs before anything else and is compiled into the VM with the rest.
- Used by the `RobloxVM` and `Medium` presets (`"loop"`) and `Strong` (`"memory"`).
