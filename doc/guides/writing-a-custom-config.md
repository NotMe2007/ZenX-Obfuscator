# Writing a Custom Config

Prometheus accepts a Lua config file via `--config`.

```bash
prometheus-lua --config ./prometheus.config.lua ./input.lua
```

## File format

The config file must be executable Lua code that returns a table:

```lua
return {
  LuaVersion = "Lua51",
  PrettyPrint = false,
  VarNamePrefix = "",
  NameGenerator = "MangledShuffled",
  Seed = 0,
  Steps = {
    { Name = "EncryptStrings", Settings = {} },
    { Name = "Cff", Settings = {} },
    { Name = "WrapInFunction", Settings = { Iterations = 1 } },
  }
}
```

## Step ordering matters

`Steps` are applied in order. The same step can appear multiple times.

`Cff` performs control flow flattening. `ControlFlowFlattening` is also accepted as an alias for `Cff`. `Vmify` compiles the AST into register instructions and data tables, then emits Lua code with an interpreter for that data.

If an existing config used `Name = "Vmify"` for the former control flow flattening behavior, change it to `Name = "Cff"` to keep that behavior. The same `Vmify` key now selects the register VM. The standalone `Cff` and `Vmify` presets are available with `--preset Cff` and `--preset Vmify`.

## Name generator values

Supported string values (from `src/prometheus/namegenerators.lua`):

- `Mangled`
- `MangledShuffled`
- `Il`
- `Number`
- `Confuse`

## Reproducibility

- `Seed > 0`: deterministic RNG seed
- `Seed <= 0`: randomized seed (OpenSSL if available, else current time)

## Example: RobloxVM with your own error texts

Start from a preset in `src/presets.lua` and change what you need. This is the
`RobloxVM` preset with its own texts for the tamper lock and the deobfuscator
check (`Message`, see [AntiTamper](../reference/steps/anti-tamper.md) and
[AntiDeobfuscator](../reference/steps/antideobfuscator.md)):

```lua
return {
  LuaVersion = "LuaU",
  VarNamePrefix = "",
  NameGenerator = "MangledShuffled",
  PrettyPrint = false,
  Seed = 0,
  Steps = {
    { Name = "AntiDeobfuscator", Settings = { CrashMode = "error", Message = "Get the real copy from our Discord." } },
    { Name = "JunkCode", Settings = { Density = 0.1, MaxPerBlock = 1 } },
    { Name = "Vmify", Settings = { Aliases = 2, Decoys = 8, MaskOpcodes = true } },
    { Name = "EncryptStrings", Settings = { HoistVmStrings = true } },
    { Name = "AntiTamper", Settings = { UseDebug = false, Message = "This copy was changed." } },
    { Name = "ConstantArray", Settings = { Threshold = 1, StringsOnly = true, Shuffle = true, Rotate = true, LocalWrapperThreshold = 0 } },
    { Name = "WrapInFunction", Settings = {} },
  }
}
```

## Common mistakes

- Misspelled step names in `Name`
- wrong setting types (for example string instead of number)
- invalid `VarNamePrefix` for the selected Lua version
