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
| `Obfuscate` | boolean | `true` | hide the detection strings |

## Example

```lua
{ Name = "AntiDeobfuscator", Settings = { CrashMode = "error", Message = "Get the real copy from our Discord." } }
```

## Notes

- Put it first, so the check runs before anything else and is compiled into the VM with the rest.
- Used by the `RobloxVM` and `Medium` presets (`"loop"`) and `Strong` (`"memory"`).
