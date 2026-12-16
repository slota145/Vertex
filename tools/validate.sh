#!/usr/bin/env bash
# Walidacja projektu: import + parsowanie wszystkich skryptów + krótki rozruch.
# Użycie: tools/validate.sh [ścieżka_do_godot]
set -uo pipefail
GODOT="${1:-${GODOT:-godot}}"
cd "$(dirname "$0")/.."

log=$(mktemp)
echo "== Import =="
"$GODOT" --headless --import >"$log" 2>&1
echo "== Parsowanie wszystkich skryptów (także tools/ i tests/) =="
"$GODOT" --headless res://tools/check_scripts.tscn >>"$log" 2>&1
echo "== Rozruch (60 klatek) =="
"$GODOT" --headless --quit-after 60 >>"$log" 2>&1

if grep -E "SCRIPT ERROR|Parse Error|ERROR:|Failed to load" "$log"; then
	echo "❌ Walidacja nieudana (pełny log: $log)"
	exit 1
fi
echo "✅ OK"
