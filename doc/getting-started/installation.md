# Installation

> This page was changed for ZenX Obfuscator. The rest of these docs come from the original
> [Prometheus](https://github.com/prometheus-lua/Prometheus) project by Elias Oelschner and apply here too.

## In the browser

Open https://notme2007.github.io/ZenX-Obfuscator/, paste a script, press **Obfuscate**, copy the result.

## Windows

Download the zip from the [latest release](https://github.com/NotMe2007/ZenX-Obfuscator/releases/latest),
extract it and drag your `.lua` file onto `Obfuscate.bat`. No Lua install needed.

## From source (Windows, Linux, macOS)

```bash
git clone https://github.com/NotMe2007/ZenX-Obfuscator.git
cd ZenX-Obfuscator
lua ./cli.lua --version
```

Then run obfuscation:

```bash
lua ./cli.lua --preset Roblox --LuaU ./your_file.lua
```

From source you need a Lua runtime: LuaJIT, `lua5.1` or `lua5.4` all work.
