#!/usr/bin/env bash
# Obfuscates every tests/luau/*.lua script with each preset and checks that the
# obfuscated script prints exactly what the original prints under real Luau.
#
# usage: tests/luau/run.sh [iterations] [presets...]
# needs: lua5.1 (or LUA=...) to run the obfuscator, luau (or LUAU=...) to run scripts
set -u
cd "$(dirname "$0")/../.."
LUA=${LUA:-lua5.1}
LUAU=${LUAU:-luau}
ITER=${1:-1}
shift || true
PRESETS=("$@")
if [ ${#PRESETS[@]} -eq 0 ]; then
	PRESETS=(Minify Roblox RobloxVM Weak Medium Strong Vmify Cff)
fi
OUT=$(mktemp -d)
trap 'rm -rf "$OUT"' EXIT
MOCK=tests/luau/roblox_mock.luau

with_prelude() { # <script> <dest>: Roblox tests run after the mock API
	if [[ "$(basename "$1")" == roblox_* ]]; then
		cat "$MOCK" "$1" > "$2"
	else
		cp "$1" "$2"
	fi
}

failed=0
total=0
for test in tests/luau/*.lua; do
	name=$(basename "$test" .lua)
	[ "$name" == "tamper_check" ] && continue # run by lua directly, see tamper_check.lua
	with_prelude "$test" "$OUT/$name.base.lua"
	expected=$(timeout 30 "$LUAU" "$OUT/$name.base.lua" 2>&1) || {
		echo "SETUP $name: the original script fails under luau"; echo "$expected" | tail -5; failed=$((failed + 1)); continue; }
	for preset in "${PRESETS[@]}"; do
		for i in $(seq 1 "$ITER"); do
			total=$((total + 1))
			obf="$OUT/$name.$preset.$i.lua"
			if ! log=$(timeout 300 "$LUA" cli.lua --nocolors --LuaU --preset "$preset" --out "$obf" "$test" 2>&1); then
				echo "FAIL $name [$preset] obfuscation error:"; echo "$log" | tail -5
				failed=$((failed + 1)); continue
			fi
			with_prelude "$obf" "$obf.run.lua"
			got=$(timeout 60 "$LUAU" "$obf.run.lua" 2>&1)
			if [ "$got" != "$expected" ]; then
				echo "FAIL $name [$preset] output differs:"
				diff <(echo "$expected") <(echo "$got") | head -10
				failed=$((failed + 1))
			fi
		done
	done
done
echo "luau tests: $((total - failed))/$total passed"
[ "$failed" -eq 0 ]
