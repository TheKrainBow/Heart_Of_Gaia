#!/usr/bin/env bash
# Command-line checks: import, script check, format, lint, tests.
# Identical steps to ci/check.ps1, for Linux / CI pipelines.
# Godot executable: $GODOT if set, otherwise godot on PATH.

set -u
cd "$(dirname "$0")/.." || exit 1

GODOT_BIN="${GODOT:-godot}"
failed=0

# Runs a Godot step; fails on non-zero exit or any ERROR/WARNING line in the log.
godot_step() {
    local name="$1"; shift
    echo; echo "== $name"
    local log
    log="$("$GODOT_BIN" --headless --path . "$@" 2>&1)"
    local code=$?
    printf '%s\n' "$log" | grep -v -E '\[[ 0-9]+%\]|\[ DONE \]|Started' || true
    if [ $code -ne 0 ] || printf '%s\n' "$log" | grep -qE '(^|[[:space:]])(WARNING|ERROR):'; then
        echo "FAILED: $name (exit $code)"; failed=1
    else
        echo "OK: $name"
    fi
}

plain_step() {
    local name="$1"; shift
    echo; echo "== $name"
    if "$@"; then echo "OK: $name"; else echo "FAILED: $name"; failed=1; fi
}

godot_step "Godot import" --import
godot_step "Script check (conductor)" --check-only --script res://scripts/core/conductor.gd
plain_step "gdformat --check" gdformat --check scripts tests
plain_step "gdlint" gdlint scripts tests
godot_step "Tests (headless)" -s res://tests/run_tests.gd
# The launcher's manifest and version logic (launcher/Update.hpp), where a C++ compiler exists.
if command -v g++ > /dev/null; then
    launcher_test="$(mktemp)"
    plain_step "Launcher test" sh -c "g++ -std=c++17 -Wall -Wextra -Werror -Ilauncher launcher/test_update.cpp -o '$launcher_test' && '$launcher_test'"
    rm -f "$launcher_test"
fi

echo
if [ $failed -ne 0 ]; then echo "CHECK FAILED"; exit 1; fi
echo "CHECK PASSED"
exit 0
