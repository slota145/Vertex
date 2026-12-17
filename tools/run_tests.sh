#!/usr/bin/env bash
# Uruchamia wszystkie testy-sceny tests/test_*.tscn w trybie headless.
# Użycie: tools/run_tests.sh [ścieżka_do_godot]
set -uo pipefail
GODOT="${1:-${GODOT:-godot}}"
cd "$(dirname "$0")/.."

failed=0
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
for scene in tests/test_*.tscn; do
	echo "== $scene"
	if ! timeout 120 "$GODOT" --headless "res://$scene" 2>&1 | tee "$log" | grep -vE "^Godot Engine|^\[Platform\]|^$"; then :; fi
	if ! grep -q "TESTS PASSED" "$log" || grep -qE "SCRIPT ERROR|Parse Error" "$log"; then
		failed=1
	fi
done
if [ $failed -ne 0 ]; then
	echo "❌ Testy nieudane"
	exit 1
fi
echo "✅ Wszystkie testy przeszły"
