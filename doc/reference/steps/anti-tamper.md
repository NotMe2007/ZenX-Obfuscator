# Step: AntiTamper

Constructor key: `AntiTamper`

Injects anti-tamper and anti-hook checks. If tamper checks fail, runtime execution is intentionally broken.

## Settings

| Key | Type | Default |
| --- | --- | --- |
| `UseDebug` | boolean | `true` |
| `Message` | string | `"Tamper Detected!"` |

## Behavior notes

- If pipeline `PrettyPrint` is enabled, this step logs a warning and is skipped.
- With `UseDebug = true`, generated code uses debug-library-based checks.
- `Message` is the error text when a check fails, so it can say something that fits your script.
- The `AntiDeobfuscator` step has the same `Message` setting (default `"Access Denied"`), used with `CrashMode = "error"`.

## Example

```lua
{ Name = "AntiTamper", Settings = { UseDebug = false, Message = "This copy was changed. Get the real one from our Discord." } }
```
