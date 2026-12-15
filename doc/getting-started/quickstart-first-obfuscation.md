# Quickstart: First Obfuscation

You can quickly try it on the [web page](https://notme2007.github.io/ZenX-Obfuscator/), which also checks your script for errors and has autocomplete. For large scripts or advanced use cases, prefer the CLI workflow below.

Create a simple Lua file:

```lua
print("Hello, World")
```

Run Prometheus from the repository root:

```bash
lua ./cli.lua --preset Medium ./hello.lua
```

Prometheus will write:

- `hello.obfuscated.lua` (default output path)

Run the result with your Lua runtime to validate behavior.

## Important default behavior

- If you do not pass `--preset` or `--config`, Prometheus uses `Minify`.
- `Minify` performs minification only (no obfuscation steps).

For a Roblox (Luau) script, add `--LuaU`:

```bash
lua ./cli.lua --preset Roblox --LuaU ./script.lua
```

## Choosing a preset quickly

- `Roblox`: Roblox scripts, light and fast, no VM
- `RobloxVM`: Roblox scripts in the VM with the tamper lock, lighter than Medium
- `Weak`: low overhead
- `Medium`: practical default for heavier protection
- `Strong`: strongest built-in preset, highest overhead

See [Presets](../guides/presets.md) for the steps in each one.
