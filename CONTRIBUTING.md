# Contributing to ZenX Obfuscator

Thanks for helping. ZenX Obfuscator is a fork of
[Prometheus](https://github.com/prometheus-lua/Prometheus) by Elias Oelschner,
so most of the engine is theirs; please keep that credit wherever you touch it.

## Ground rules

- Keep pull requests focused and small where you can.
- Follow the existing style and structure: match the indentation of the file
  you edit, and write short comments that say why.
- Don't break existing tests or behavior. Add or update tests when you change
  behavior, and say in the PR what users will notice.
- A new step or feature that might break existing scripts must be documented as
  such, must not go into a preset, and should only be available through a
  custom config, with migration notes and an example.
- Never set globals in `src/` (every module needs its own `local`), and keep
  integers and floats apart on Lua 5.3+ hosts (`math.type`): the web page runs
  the obfuscator on Lua 5.4.

## Running the tests

You need `lua5.1`, `lua5.4`, `luau` (from the
[Luau releases](https://github.com/luau-lang/luau/releases)) and `python3`.
These are the same commands CI runs (`.github/workflows/Test.yml`):

```bash
# Unit tests, on both Lua versions
for lua in lua5.1 lua5.4; do for t in tests/harness/*.lua; do $lua $t || echo "FAIL $lua $t"; done; done
python3 tests/harness/source-maps.py
python3 tests/harness/runner.py

# Every script in tests/*.lua, every preset, compared with the original output
lua5.1 docker-test-runner.lua --iterations=2 --suite=existing --timeout=60

# Luau: every tests/luau/*.lua with every preset, run on real luau
tests/luau/run.sh 2
LUA=lua5.4 tests/luau/run.sh 1      # obfuscated on Lua 5.4, like the web page
tests/luau/run.sh 1 RobloxVM Medium # only some presets

# The tamper lock stops an edited copy
lua5.1 tests/luau/tamper_check.lua
```

`./scripts/run-tests.sh` runs the `tests/*.lua` suite inside Docker instead
(`-b` builds the image first, `-n 5` sets iterations, `-c config.lua` uses a
custom config, `-v` is verbose).

Web page (`web/`):

```bash
pnpm install          # in the repo root (pnpm workspace)
cd web
pnpm build            # type check + build
pnpm test             # unit tests (vitest)
pnpm test:e2e         # browser tests (Playwright starts the preview server)
```

## Adding tests

- **A Lua behavior** (any preset must keep it): add a script to `tests/` that
  prints its results. The runner obfuscates it with every preset and compares
  the output. Metadata comments at the top:

  | Annotation | Effect |
  |-----------|--------|
  | `-- @skip` | Skip this test entirely |
  | `-- @luau-only` | Only run with Luau |
  | `-- @runtime lua51 luajit` | Only run with specified runtimes |
  | `-- @skip-preset Weak` | Skip a specific preset for this test |

- **Luau syntax or a Roblox-style script:** add `tests/luau/<name>.lua`.
  `run.sh` runs it on `luau` before and after obfuscation and compares.
  Files named `roblox_*.lua` get `tests/luau/roblox_mock.luau` (a small fake
  Roblox API) in front.
- **One step or one bug:** add `tests/harness/<name>.lua` that `error`s on a
  failure and prints one line when it passes. It runs on Lua 5.1 and 5.4.

## Reporting bugs

Use the [issue forms](https://github.com/NotMe2007/ZenX-Obfuscator/issues/new/choose)
and include:

- what you expected and what happened, with the full error text
- a small script that shows it (the [web page](https://notme2007.github.io/ZenX-Obfuscator/)
  is the quickest way to make one)
- the preset or your config, and where you ran it (web page, `Obfuscate.bat`,
  `cli.lua`, which executor or Lua version)

Please report problems with this fork here, not to the original Prometheus
project.

## Credit

- When you port a fix or idea from someone else (for example an upstream
  Prometheus PR), write your own code, keep their tests with a note where they
  came from, add a `Co-authored-by: Name <email>` line to the commit, and add
  them to **Credits** in the README.
- Keep `LICENSE` and the README line "Based on Prometheus by Elias Oelschner,
  https://github.com/prometheus-lua/Prometheus".
