# ZenX Obfuscator

A free Lua and Roblox (Luau) obfuscator that's easy to use. Drag your script onto a file, pick a protection level, and you get a protected copy.

> **Based on Prometheus by Elias Oelschner, https://github.com/prometheus-lua/Prometheus**
>
> This is a modified fork of [Prometheus](https://github.com/prometheus-lua/Prometheus). All the core obfuscation work is theirs. See [Credits](#credits) and [What's different from Prometheus](#whats-different-from-prometheus).

[![Test](https://github.com/NotMe2007/ZenX-Obfuscator/actions/workflows/Test.yml/badge.svg)](https://github.com/NotMe2007/ZenX-Obfuscator/actions/workflows/Test.yml)

---

## What does it do?

Obfuscating makes your script very hard for other people to read or copy, but it still runs the same way.

Before:

```lua
local message = "hello world"
print(message)
```

After (the start of it):

```lua
return(function(...)local o,P do local K=math.floor local a=math.random local Y=table.remove ...
```

---

## Quick start (Windows, no install)

1. Go to the [**Releases**](https://github.com/NotMe2007/ZenX-Obfuscator/releases/latest) page and download the `.zip` file.
2. Right-click the zip, pick **Extract All...**, and open the extracted folder.
3. **Drag your `.lua` file onto `Obfuscate.bat`.**
4. Answer the two questions (press a number or a letter key).
5. Done. Your protected script is saved next to the original as **`yourscript.obfuscated.lua`**.

> You can also double-click `Obfuscate.bat`, then drag your file into the black window and press Enter.

If Windows shows a blue "Windows protected your PC" box, click **More info** then **Run anyway**. It shows up because the file is new and not signed, not because something is wrong.

---

## Run it from the source code (Windows)

Use this if there's no release zip yet, or you want the newest code.

**Step 1. Download the code.** Click the green **Code** button at the top of this page, then **Download ZIP**, and extract it. (Or, if you have git: `git clone https://github.com/NotMe2007/ZenX-Obfuscator.git`)

**Step 2. Get Lua.** The obfuscator is written in Lua, so it needs a Lua program to run. Already have Lua 5.1, 5.4 or LuaJIT? Skip this step. Otherwise pick **one** way:

- **With winget:** open Command Prompt and run `winget install --id DEVCOM.LuaJIT`. Close and reopen Command Prompt afterwards.
- **No install:** download [Lua 5.1 for Windows 64-bit](https://sourceforge.net/projects/luabinaries/files/5.1.5/Tools%20Executables/lua5_1_5_Win64_bin.zip/download), open the zip, and copy everything inside it (`lua5.1.exe`, `lua51.dll`, ...) **into the obfuscator folder**, next to `Obfuscate.bat`.

**Step 3. Drag your `.lua` file onto `Obfuscate.bat`.** That's it. `Obfuscate.bat` finds Lua by itself (in the folder first, then on your PATH).

---

## Mac / Linux

Install Lua (5.1, 5.4 or LuaJIT all work):

```bash
# Ubuntu / Debian
sudo apt install luajit        # or: sudo apt install lua5.4

# Mac (Homebrew)
brew install luajit
```

Then, in the obfuscator folder:

```bash
luajit ./cli.lua --preset Roblox --LuaU ./myscript.lua
```

---

## Which protection level should I pick?

| Preset | What it does | When to use it |
|---|---|---|
| **Roblox** | Encrypts all strings and wraps the script. Fast, small. | **Roblox scripts.** Works in executors. Start here. |
| **Minify** | Renames variables and removes spaces. No real protection. | You only want a smaller file. |
| **Weak** | Turns your code into a custom VM + hides strings. | Normal Lua, light protection. |
| **Medium** | Weak + string encryption, anti-tamper, anti-deobfuscator, number tricks. | Normal Lua, good protection. |
| **Strong** | Everything, twice. Biggest and slowest output. | When size and speed don't matter. |

**Tip for Roblox:** if a script errors in game after Weak, Medium or Strong, use **Roblox**. The heavier presets use a VM that can hit Roblox limits (like "too many local variables") or crash in some executors.

---

## Command line (for people who want more control)

From the obfuscator folder:

```bat
:: Roblox script, recommended preset
luajit cli.lua --preset Roblox myscript.lua

:: Normal Lua script, medium protection
luajit cli.lua --preset Medium --Lua51 myscript.lua

:: Choose the output file name
luajit cli.lua --preset Roblox myscript.lua --out protected.lua
```

Use `lua` (or `lua5.1`, `lua5.4`) instead of `luajit` if that's what you installed, or `prometheus.exe` if you're in the release folder.

| Option | What it does |
|---|---|
| `--preset <name>` | `Roblox`, `Minify`, `Weak`, `Medium` or `Strong`. Without it, `Minify` is used. |
| `--LuaU` | Your script is Roblox Luau (allows `continue`, `+=`, and so on). |
| `--Lua51` | Your script is normal Lua 5.1. |
| `--out <file>` | Where to save the result. Default: `<name>.obfuscated.lua` next to the original. |
| `--config <file>` | Use your own settings file instead of a preset. See the [docs](https://levno-710.gitbook.io/prometheus/getting-started/writing-a-custom-config-file). |
| `--pretty` | Keep line breaks and indentation in the output (easier to debug). |
| `--nocolors` | Turn off colors in the console (for old consoles that show weird `[0m` codes). |
| `--saveerrors` | If it fails, save the error to `<name>.error.txt`. |

---

## Troubleshooting

**"lua is not recognized" / "No Lua found"**: Lua isn't installed, or Command Prompt was opened before you installed it. Do Step 2 again, then close and reopen the window. Or use the [release zip](https://github.com/NotMe2007/ZenX-Obfuscator/releases/latest), which needs nothing installed.

**`Parsing Error at Position X:Y`**: the obfuscator couldn't read your script at line X, column Y. Check that the script runs without errors first. Known things it can't read yet:
- Luau type annotations, like `local x: number = 5` or `function f(a: string)`. Remove the types first.
- Luau string interpolation with backticks, like `` `hi {name}` ``. Use `"hi " .. name` instead.

**The obfuscated script errors in Roblox**: use the **Roblox** preset (see the tip above).

**Strong output errors in plain Lua 5.1 (`bad argument #1 ... number expected, got function`)**: this is a bug from the original Prometheus version this fork is based on. Run it with LuaJIT, or use Medium.

**My problem isn't here**: open an [issue](https://github.com/NotMe2007/ZenX-Obfuscator/issues) and include your script (or a small piece that shows the problem), the preset you used, and the full error text. Please report problems with this fork **here**, not to the original Prometheus project.

---

## What's different from Prometheus

This fork is based on Prometheus `v0.2` as of [commit c8f13f6](https://github.com/prometheus-lua/Prometheus/tree/c8f13f660366855d3093a11743ccc12088d481a9) (October 2025). Changes made in this fork:

- **Drag-and-drop `Obfuscate.bat`** for Windows that finds Lua by itself and asks simple questions.
- **Also runs on newer Lua (tested on 5.4)**, not only Lua 5.1 / LuaJIT (`src/cli.lua` adds `loadstring` / `setfenv` back when they're missing).
- **New `Roblox` preset** (EncryptStrings + WrapInFunction, Luau): the light combo that runs reliably in Roblox executors.
- **New `AntiDeobfuscator` step** (`src/prometheus/steps/AntiDeobfuscator.lua`), added to the Medium and Strong presets. It detects the fake environment used by common Roblox deobfuscator sandboxes and stops the script there.
- **Fix:** `(f())` and `(...)` in parentheses now keep exactly one value, like real Lua. Before, the parentheses were dropped, so code like `tonumber((s:gsub("a", "")))` broke ("base out of range"). Fixed in the parser, the unparser and the Vmify compiler. Test: `tests/parens.lua`.
- New beginner README, and a release workflow that builds the Windows zip.

The original Prometheus has kept improving since this fork was made. Check it out for newer features: https://github.com/prometheus-lua/Prometheus

---

## Credits

- **Prometheus** by **Elias Oelschner** ([levno-710](https://github.com/levno-710)): the obfuscator this project is built on. Original repository: https://github.com/prometheus-lua/Prometheus. Original docs: https://levno-710.gitbook.io/prometheus/
- Everyone who [contributed to Prometheus](https://github.com/prometheus-lua/Prometheus/graphs/contributors).
- `src/prometheus/bit.lua` comes from [lua-bit-numberlua](https://github.com/davidm/lua-bit-numberlua) by David Manura (MIT license).
- Prometheus was inspired by [javascript-obfuscator](https://github.com/javascript-obfuscator/javascript-obfuscator).
- Fork changes by [ZenX Studio](https://github.com/NotMe2007).

## License

This project uses the **Prometheus License** (a modified MIT-style license). See [LICENSE](LICENSE) for the full text. The original copyright notice is kept unchanged.

In short:
- You can use, change and share it for free, including commercially.
- **Scripts you obfuscate with it do NOT need any license or credit inside them.**
- If you make your own tool, fork, website or service based on this, you must show this credit in its README, about screen, help text or website:

```
Based on Prometheus by Elias Oelschner, https://github.com/prometheus-lua/Prometheus
```

"Prometheus" is the name of the original project. This fork isn't made or endorsed by the original author.

> Obfuscation makes code much harder to read, but nothing is impossible to crack. Don't put passwords, API keys or webhook URLs in scripts you share, even obfuscated ones.
