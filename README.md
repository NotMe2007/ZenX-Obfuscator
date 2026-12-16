# ZenX Obfuscator

A free Lua and Roblox (Luau) obfuscator that's easy to use. Paste your script into the web page, or drag it onto a file on Windows, pick a protection level, and you get a protected copy.

It reads modern Luau as it is: types, backtick strings, `//`, `const`, `continue`, `+=` and the rest. You don't have to strip anything out first.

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

## Try it in your browser (nothing to install)

**https://notme2007.github.io/ZenX-Obfuscator/**

1. Paste your script on the left.
2. Keep the preset on **Roblox** (or pick another) and press **Obfuscate**.
3. Press the **copy** button and paste the result wherever you need it.

Everything runs on your own computer inside the browser. Your script is never uploaded anywhere, and the page is free (it's hosted by GitHub Pages).

The **Share link** button is different: the link holds your **original** script (encoded, not encrypted), so anyone who gets it can read your source. The page warns you before it copies one. To give someone the protected script, copy or download the output instead.

### The editor helps you write the script

- **Autocomplete and snippets.** Type `loadstring` and press **Enter** or **Tab**: you get `loadstring(game:HttpGet("URL"))()` with the cursor on `URL`. **Tab** jumps to the next blank. There are 78 snippets (services, `char`/`hum`/`hrp`, loops, remotes, UI, tweens, teleport, a hub skeleton and more), plus Roblox services in `GetService("...")`, class names in `Instance.new("...")`, `Enum` items, methods, and executor functions. **Ctrl+Space** opens the list, **Esc** closes it.
- **Auto `end`.** Press Enter after `then`, `do` or `function(...)` and the matching `end` is added.
- **Errors explained.** Mistakes get a red underline. Point at it for a card that says what's wrong and how to fix it, with a **Fix** button when the fix is safe. Common slips from other languages (`!=`, `&&`, `++`, `//` comments, `let`, `console.log`) are explained too. The problem count at the top of the editor opens a list of all of them.
- **Executor.** Pick **Any executor**, **Volt** or **Potassium** next to the preset. Functions your executor doesn't have get a warning, and **Fix** swaps in its name for it when it has one.
- **Checked before obfuscating.** If the script has errors, **Obfuscate** shows them first: **Go to line**, **Fix it**, or **Obfuscate anyway**. Warnings never stop you.
- On a phone or tablet, a key bar under the editor has Tab, `(` `)` `"` `.` `:` `=` `end`, Undo and Redo.

### Get a loadstring (optional)

Want one line like `loadstring(game:HttpGet("..."))()` instead of a huge script? Press **Loadstring** next to Copy on the output side.

1. The first time, press **Make a token on GitHub**. GitHub opens with only the **Gists** permission ticked. Press **Generate token** and copy it.
2. Paste the token, press **Upload and get loadstring**, then **Copy loadstring**.

The page saves the **obfuscated** script (never your source) as a secret gist on **your own** GitHub account. The token only goes from your browser to GitHub. There's no ZenX server. Tick **Remember until I close this tab** if you upload more than once; the token is never saved for good. Anyone who has the loadstring can run the script, so delete the gist on GitHub to turn it off.

> The page is a quick way to test. For big scripts the Windows tool below is faster.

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
| **Roblox** | Adds fake code paths, encrypts all strings into a shuffled list, writes numbers as math and wraps the script. Fast, small. | **Start here** for Roblox scripts. |
| **RobloxVM** | Turns your code into our custom VM (different every time) with the tamper lock, encrypted strings and anti-deobfuscator, but without the flattened code and extra junk Medium adds. Roblox can't load real bytecode, so this is the "bytecode" option. | VM protection for Roblox hubs: smaller and starts faster than Medium. |
| **Minify** | Renames variables and removes spaces. No real protection. | You only want a smaller file. |
| **Weak** | Adds fake code paths, then scrambles the order your code runs in (control flow flattening), hides strings and writes numbers as math. | Light protection. |
| **Medium** | Turns your code (with fake code paths mixed in) into a custom VM that's different every time, with the tamper lock, plus string encryption, anti-tamper, anti-deobfuscator, flattened code and number tricks. | Good protection. |
| **Strong** | Everything, with more fake code, a more scrambled VM, and the whole VM flattened too. Biggest and slowest output. | When size and speed don't matter. |

Every preset is tested on real Luau (the language Roblox uses) with Roblox-style scripts: UI code with events, classes with types, `task.spawn`, backtick strings, functions with close to 200 local variables, and more. The heavier presets are slower at runtime, so use them for code that doesn't run every frame.

### What makes it hard to crack

- **Fake code paths (all presets except Minify).** Every function gets extra branches that look like they depend on a changing number, but they never run (or always run) because of math rules. Someone reading the code, or a tool, has to work out which parts are real.
- **A different VM every time (RobloxVM, Medium, Strong).** Every build writes each handler one of several equal ways, splits the dispatch at random points, numbers each function's registers in its own order and picks its own set of combined instructions, so even the instruction set changes. Opcode numbers are picked at random from 1 to 4095, each instruction type gets several of them (each reading its operands in a different order), and there are handlers for numbers that are never used. Opcodes are also mixed with their position and a key of their own function, so the same instruction looks different every time it appears. Tools made for the original Prometheus VM, or for one build of this one, don't fit the next build.
- **No straight-line code inside the VM (RobloxVM, Medium, Strong).** Each function's code blocks are in a random order and every jump goes through a table of hidden targets, so a decompiler sees a state machine instead of if/else.
- **Only what runs gets unpacked (RobloxVM, Medium, Strong).** Each function's code and strings are decrypted the first time it is called, so a memory dump only finds the parts that already ran. Big scripts also start much faster.
- **Strings locked with the VM (RobloxVM, Medium, Strong).** The script's strings are encrypted with the tamper key of the function that uses them, so they can't be decrypted without rebuilding the VM's whole unpacker first.
- **Tamper lock (RobloxVM, Medium, Strong).** See below.

### Tamper lock (RobloxVM, Medium, Strong)

The protected code checks itself: the main part when it starts, and every function the first time it runs. If someone edits it, or cuts out a piece (like a key check), the script stops instead of running without that piece, even if the damaged function was called inside a `pcall`. The check is not a single `if` that can be deleted: each part of the program only decodes correctly when nothing in it was changed.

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
| `--preset <name>` | `Roblox`, `RobloxVM`, `Minify`, `Weak`, `Medium` or `Strong`. Without it, `Minify` is used. |
| `--LuaU` | Your script is Roblox Luau (types, backtick strings, `continue`, `+=`, `//` and so on). |
| `--Lua51` | Your script is normal Lua 5.1. |
| `--out <file>` | Where to save the result. Default: `<name>.obfuscated.lua` next to the original. |
| `--config <file>` | Use your own settings file instead of a preset. See [writing a custom config](doc/guides/writing-a-custom-config.md). |
| `--pretty` | Keep line breaks and indentation in the output (easier to debug). |
| `--nocolors` | Turn off colors in the console (for old consoles that show weird `[0m` codes). |
| `--saveerrors` | If it fails, save the error to `<name>.error.txt`. |

### Your own error text

The tamper lock says `Tamper Detected!` and the deobfuscator check (with `CrashMode = "error"`) says `Access Denied`. Both have a `Message` setting if you want your own text. Copy a preset into a config file and add it, see [the RobloxVM example](doc/guides/writing-a-custom-config.md#example-robloxvm-with-your-own-error-texts), then run it with `--config yourconfig.lua`.

Full docs for every step and setting are in [`doc/`](doc/README.md).

---

## Troubleshooting

**"lua is not recognized" / "No Lua found"**: Lua isn't installed, or Command Prompt was opened before you installed it. Do Step 2 again, then close and reopen the window. Or use the [release zip](https://github.com/NotMe2007/ZenX-Obfuscator/releases/latest), which needs nothing installed.

**`Parsing Error at Position X:Y`**: the obfuscator couldn't read your script at line X, column Y. Check that the script runs without errors first. If it's a Roblox script, make sure you answered **Y** to "Is this a Roblox script?" (or used `--LuaU`), because normal Lua can't read Luau syntax like types.

**The web page says my script has an error, but it runs fine**: press **Obfuscate anyway**, and please open an issue with the line it complained about so we can fix the check.

**It looks stuck on a big script**: heavy presets (Medium, Strong, RobloxVM) on a big script can take a while. Every few seconds it prints a "still running" line that says what it is doing, so as long as those keep coming it is working. Roblox is the fastest preset if you are in a hurry.

**The obfuscated script errors in Roblox**: try the **Roblox** preset first. If only a heavier preset breaks, please open an issue (see below) with the error, that's a bug we want to fix.

**A RobloxVM/Medium/Strong script errors right at the start or says `VM data damaged`** (or something like `attempt to index nil` or `attempt to compare nil with number`): the protected code was changed after obfuscating (the tamper lock stopped it). Use the original output file again, and make sure nothing (like an editor or a paste site) changed it.

**My problem isn't here**: open an [issue](https://github.com/NotMe2007/ZenX-Obfuscator/issues) and include your script (or a small piece that shows the problem), the preset you used, and the full error text. Please report problems with this fork **here**, not to the original Prometheus project.

---

## What's different from Prometheus

This fork is based on Prometheus as of [commit a98c501](https://github.com/prometheus-lua/Prometheus/tree/a98c501) (November 2026), with its register VM and control flow flattening. Changes made in this fork:

- **Full Luau syntax.** Type annotations, generics, `type` / `export type` / `type function`, `::` casts, backtick strings (`` `hi {name}` ``), floor division `//` and `//=`, `const`, function attributes like `@native`, and generalized iteration (`for k, v in someTable do`). Types are dropped, everything else keeps working the same. Tests: `tests/luau/`.
- **Tamper lock** in the VM (RobloxVM, Medium, Strong, and the Vmify step): see [Tamper lock](#tamper-lock-robloxvm-medium-strong). Test: `tests/luau/tamper_check.lua`.
- **New `JunkCode` step** (`src/prometheus/steps/JunkCode.lua`): fake branches behind conditions that never (or always) hold, in every preset except Minify. Settings `Density` and `MaxPerBlock`. Test: `tests/harness/junk-code.lua`.
- **Scrambled VM:** the Vmify step has new settings `Aliases` (several opcode numbers per instruction type, each with its own operand order, picked from 1..4095), `Decoys` (handlers that are never used) and `MaskOpcodes` (opcodes mixed with their position and a key per function). Test: `tests/harness/vm-polymorph.lua`.
- **A new VM every build** (Vmify setting `Mutate`, on by default): handler variants, a random dispatch tree, registers renumbered per function and 6 to 12 random instruction pairs combined into one instruction. Usually a little faster than before. Test: `tests/harness/vm-mutate.lua`.
- **Light control flow flattening inside the VM** (Vmify setting `ShuffleBlocks`, on by default): blocks in random order, a two-way branch instruction, jumps through a per-function table. About 5% slower and 4% bigger than without it.
- **Staged unpacking:** each function is unpacked and its strings decrypted on its first call, with a chained tamper lock (a function's key is locked inside its parent). A 600-function script starts in 0.03 s instead of 0.43 s; PS99 (1.4 MB) in 0.3 s instead of 2.8 s. A damaged part stops the whole script, even inside a `pcall`. Test: `tests/harness/vm-data.lua`.
- **VM string lock:** the VM's strings are encrypted with their chunk's tamper key (a per-build cipher), not by EncryptStrings, whose seed sits next to each call. A static EncryptStrings decoder now gets 16 runtime strings from a Strong build of the web page example instead of 56 (all of the script's strings). No speed or size cost. Test: `tests/harness/vm-strings.lua`.
- **Better random seeds:** `Seed = 0` reads the system's random source, so the Windows tool no longer falls back to the clock alone.
- **AntiDeobfuscator `CheckSandbox`** (off by default for now): stops env loggers and mock environments by testing what core functions do (never whether they are hooked). See `doc/reference/steps/antideobfuscator.md`. Test: `tests/harness/anti-deob-sandbox.lua`.
- **Packed VM data:** the VM's data is stored as one string of digits (with a shuffled alphabet) instead of thousands of small tables, and small numbers use a smaller lock. A 15-line script on Medium went from about 285 KB to about 130 KB. The decoder is not flattened by the Cff step in Medium, so big scripts start fast (a 300-button hub: about 0.7 s instead of 2.7 s).
- **A different decoder every build:** the data format (digit base, hash constants, which number means which kind of value) and the order of the VM's runtime code change per build, so the decoder and VM text aren't the same in every output.
- **NumbersToExpressions `SkipVmData`** (used by Medium and Strong): leaves the VM's data alone. Those numbers are already scrambled by the tamper lock.
- **Fixes:** Strong (and any NumbersToExpressions with scientific numbers) failed to build on Lua 5.3+ because `math.log10` is gone there, which also affected the web page. NumbersToExpressions turned `-0` into `0`, and could change a decimal number in its last digits (about 1 in 100,000). Big scripts no longer stop with `too many results to unpack` on the Windows tool. JunkCode no longer pushes a function past the 200 local variable limit. Files saved as "UTF-8 with BOM" (Notepad) obfuscate normally.
- **Same numbers on Lua 5.3/5.4:** output run on plain Lua 5.3/5.4 prints numbers exactly like the original script there (`1` stays `1`, `8.0` stays `8.0`, `-0.0` keeps its sign). Roblox (Luau) never had this problem. The unit tests now run on Lua 5.1 and Lua 5.4.
- **Fix for Lua 5.3+ hosts:** NumbersToExpressions could write numbers too big for Luau when the obfuscator itself ran on Lua 5.4 (like the web page does), which broke some Medium/Strong output.
- **Web page** (`web/`, from the Prometheus playground) set up for this fork: Luau and the Roblox preset by default, published with GitHub Pages.
- **Editor on the web page:** autocomplete, 78 snippets, auto `end`, explained errors with Fix buttons, an Executor picker (Volt / Potassium), and a check before obfuscating. Roblox API names come from [luau-lsp](https://github.com/JohnnyMorganz/luau-lsp) (MIT, notice in `web/src/editor/data/`).
- **Drag-and-drop `Obfuscate.bat`** for Windows that finds Lua by itself and asks simple questions.
- **New `Roblox` preset** (JunkCode + EncryptStrings + ConstantArray + NumbersToExpressions + WrapInFunction, Luau): a light combo without a VM that runs reliably in Roblox executors.
- **New `RobloxVM` preset:** the VM and tamper lock for Roblox, without Medium's flattened code. Smaller and starts faster than Medium (test hub: 131 KB and 21 ms vs 195 KB and 106 ms), same VM speed.
- **`Message` setting** for AntiTamper and AntiDeobfuscator (upstream issue #72): the "Tamper Detected!" / "Access Denied" texts can be your own.
- **No more doubled brackets** like `((a+b))` in the output (upstream issue #85), so output is a bit smaller.
- **More Luau, checked against the tests from upstream PR #251 (by tlredz):** `continue` works as a normal name too (`local continue`, `t.continue`, `obj:continue()`), `type function` no longer fails, `f() :: T`, `f()<<T>>` and `{f()}` inside backtick strings are one value like in Luau, `0_x_FF` style numbers work, and hex numbers above 2^63 no longer turn negative on the web page.
- **Same order of reads as Lua in the VM and Cff:** in `x + f()`, `x[f()]`, `t[k] = f()` or `x += f()` a change `f` makes to the local `x` is now seen, like in Lua and Luau. Weak (Cff) also had `x += x` leave `x` unchanged, and stopped a `for ... in` loop when the first value was `false`. Fixed.
- **New `AntiDeobfuscator` step** (`src/prometheus/steps/AntiDeobfuscator.lua`), added to the Medium and Strong presets. It detects the fake environment used by common Roblox deobfuscator sandboxes and stops the script there.
- New beginner README, and a release workflow that builds the Windows zip.

Check out the original Prometheus too: https://github.com/prometheus-lua/Prometheus

---

## Credits

- **Prometheus** by **Elias Oelschner** ([levno-710](https://github.com/levno-710)): the obfuscator this project is built on. Original repository: https://github.com/prometheus-lua/Prometheus. The docs in [`doc/`](doc/README.md) are theirs too.
- Everyone who [contributed to Prometheus](https://github.com/prometheus-lua/Prometheus/graphs/contributors).
- **tlredz** ([upstream PR #251](https://github.com/prometheus-lua/Prometheus/pull/251)): the Luau test scripts in `tests/luau/upstream_*.lua` that found the Luau and evaluation order gaps fixed here.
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
