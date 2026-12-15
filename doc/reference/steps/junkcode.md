# Step: JunkCode

Constructor key: `JunkCode`

Added in ZenX Obfuscator (not part of the original Prometheus).

Adds fake branches before statements. Each one looks like it depends on a
changing whole number, but its condition never holds (or always holds) because
of a math rule, for example `n*(n+1)` is always even. Someone reading the code,
or a tool, has to work out which branches are real.

## Settings

| Key | Type | Default | Notes |
| --- | --- | --- | --- |
| `Density` | number | `0.2` | chance (`0..1`) of junk before each statement |
| `MaxPerBlock` | number | `2` | most junk pieces in one block (`0..16`) |

## Example

```lua
{ Name = "JunkCode", Settings = { Density = 0.25, MaxPerBlock = 2 } }
```

## Notes

- Put it before `Vmify` and `Cff` so the junk is compiled together with the real code.
- It never pushes a function past Lua's 200 local variable limit, and skips
  functions where an added `0` could flip the sign of a `-0` in the script.
- Used by the `Roblox`, `RobloxVM`, `Weak`, `Medium` and `Strong` presets.
