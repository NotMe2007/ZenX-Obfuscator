---
description: Prometheus is a Lua obfuscator written in pure Lua.
---

# Prometheus Documentation

Prometheus obfuscates Lua source code using AST transforms and a configurable pipeline.

> These docs come from the original [Prometheus](https://github.com/prometheus-lua/Prometheus) project by Elias Oelschner. ZenX Obfuscator is a fork of it, so they apply here too. For the ZenX quick start see the [README](https://github.com/NotMe2007/ZenX-Obfuscator#readme).

Use the [web page](https://notme2007.github.io/ZenX-Obfuscator/) to quickly try out settings and test small snippets. For larger scripts and advanced workflows, use the CLI (`cli.lua`).

This documentation covers:

- CLI usage (`prometheus-lua` and `cli.lua`)
- configuration and presets
- all built-in obfuscation steps
- embedding Prometheus as a library
- [AST binding and transform guidance](advanced/ast-bindings.md)

## Who this is for

- Lua developers shipping scripts where source readability is a concern
- users integrating Prometheus in build pipelines
- developers embedding Prometheus into another Lua application

## Supported language targets

- Lua 5.1 (`Lua51`)
- LuaU (`LuaU`)

## Read in this order

1. Installation
2. Quickstart
3. CLI Usage
4. Presets
5. Custom Config
6. Step Reference
