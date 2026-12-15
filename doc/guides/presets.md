# Presets

Prometheus ships with these preset names in `src/presets.lua`:

- `Roblox`
- `RobloxVM`
- `Minify`
- `Weak`
- `Cff` (standalone control flow flattening)
- `Vmify` (standalone register VM)
- `Medium`
- `Strong`

Use a preset with:

```bash
prometheus-lua --preset Medium ./file.lua
```

## Roblox

The default for Roblox (Luau) scripts: light and fast, no VM.

Steps:

1. `JunkCode` (`Density = 0.25`, `MaxPerBlock = 2`)
2. `EncryptStrings`
3. `ConstantArray` (strings only, shuffled and rotated)
4. `NumbersToExpressions`
5. `WrapInFunction`

## Minify

- no step transforms (`Steps = {}`)
- variable renaming still applies through pipeline settings
- best for size reduction and minimal runtime overhead

## Weak

Steps:

1. `JunkCode` (`Density = 0.2`, `MaxPerBlock = 2`)
2. `Cff`
3. `ConstantArray` (strings only)
4. `NumbersToExpressions`
5. `WrapInFunction`

## Cff

This test-oriented preset runs one `Cff` control flow flattening step.

## Vmify

This test-oriented preset compiles the input to the register VM with one `Vmify` step.

## RobloxVM

For Roblox (Luau) scripts that should run inside the VM. Same VM and tamper
lock as `Medium`, without the `Cff` pass around the VM and with less junk
code, so output is smaller and starts faster. VM speed is the same as Medium.

Steps:

1. `AntiDeobfuscator` (`CrashMode = "loop"`)
2. `JunkCode` (`Density = 0.1`, `MaxPerBlock = 1`)
3. `Vmify` (`Aliases = 2`, `Decoys = 8`, `MaskOpcodes = true`)
4. `EncryptStrings` (`HoistVmStrings = true`)
5. `AntiTamper` (`UseDebug = false`)
6. `ConstantArray`
7. `WrapInFunction`

## Medium

Steps:

1. `AntiDeobfuscator` (`CrashMode = "loop"`)
2. `JunkCode` (`Density = 0.15`, `MaxPerBlock = 2`)
3. `Vmify` (`Aliases = 2`, `Decoys = 8`, `MaskOpcodes = true`)
4. `EncryptStrings` (`HoistVmStrings = true`)
5. `AntiTamper` (`UseDebug = false`)
6. `ConstantArray`
7. `WrapInFunction`
8. `Cff` (`ExcludeVm = true`)
9. `NumbersToExpressions` (`SkipVmData = true`)

`HoistVmStrings` moves interpreter string literals into an outer initializer;
that initializer follows the regular encryption and constant array flow,
decodes the strings once at startup, then binds them to native lexical locals
inside the interpreter. This avoids decoder and wrapper calls on the
interpreter's hot paths. Strings in `vmData` remain encrypted normally.

`Cff` runs after the helper-producing steps, so it flattens their surrounding
code, including string decoder, tamper check, constant array, and wrapper
code. The generated VM interpreter and its data decoder remain outside Cff
flattening, so big scripts start fast. `NumbersToExpressions` runs after
Cff because it adds no helper functions and keeps arithmetic constant
expressions from being virtualized by Cff.

## Strong

Steps:

1. `AntiDeobfuscator` (`CrashMode = "memory"`)
2. `JunkCode` (`Density = 0.25`, `MaxPerBlock = 3`)
3. `Vmify` (`Aliases = 3`, `Decoys = 12`, `MaskOpcodes = true`)
4. `EncryptStrings`
5. `AntiTamper` (`UseDebug = false`)
6. `Cff`
7. `ConstantArray`
8. `NumbersToExpressions` (`NumberRepresentationMutation = true`, `SkipVmData = true`)
9. `WrapInFunction`

In `Strong`, `Vmify` compiles the input first, then `Cff` flattens control flow in the generated VM Lua code. It keeps the defaults `HoistVmStrings = false` and `ExcludeVm = false`; the preset is unchanged and contains one VM pass.

## Choosing quickly

- Start with `Medium` (or `Roblox` / `RobloxVM` for Roblox scripts).
- Move to `Strong` only after benchmarking your runtime path.
- Use `Minify` when you want readability reduction only through compression/renaming style behavior.
- Use `Cff` and `Vmify` to exercise either step on its own in a custom pipeline.
