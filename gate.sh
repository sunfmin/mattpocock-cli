#!/bin/sh
# The director runs this once before pushing the default branch.
set -eu
cd "$(dirname "$0")"
start=$(date +%s)
# The toolchain MoonBit's default channel offers now, whatever the PATH of
# the shell that started it: scripts/moon-path finds or installs it, and
# fails unless it prints exactly the pair the channel names. Every step
# below runs on that one pair, which the gate names first.
. scripts/moon-path
echo "gate: $TIDE_CLI_MOON, moonc $TIDE_CLI_MOONC" >&2

moon fmt --check
# A warning is an error: a table's missing variant fails here.
moon check --deny-warn --target native
# The pure packages' contracts, alone, before the tests.
moon prove
# Slimfit runs the tests, including the real binary's, and checks the
# baseline. Fail on any temporary directory the tool leaves behind.
scripts/tmp-leaks.sh slimfit check
# Check the build and formula in a temporary directory first so the
# following build can reuse cmd/main's refreshed version stamp.
scripts/require-version.sh sendoff 0.1.0
sendoff check
packaging/release.sh dry
moon build --target native --release
# The documents, each under its kind and within its budget.
docfit check
# Check stand-ins and the tests behind ADR promises. Truefit 0.1.44
# introduced `check`.
truefit_said=$(truefit --version 2>&1) || truefit_said="no truefit: $truefit_said"
truefit_has=$(printf '%s\n' "$truefit_said" | sed -n 's/^truefit \([0-9]*\.[0-9]*\.[0-9]*\).*/\1/p')
if [ "$(printf '%s\n' 0.1.44 "$truefit_has" | sort -t. -k1,1n -k2,2n -k3,3n | sed -n 1p)" != 0.1.44 ]; then
    echo "gate: the step that judges truefit.toml needs truefit 0.1.44 or newer, and this is: $truefit_said. Upgrade it: brew upgrade sunfmin/tap/truefit (or brew install sunfmin/tap/truefit)." >&2
    exit 1
fi
truefit check
# Check every declared model and its traces in this gate.
if grep -q '^[[:space:]]*\[\[model\]\]' truefit.toml; then
    truefit model >/dev/null
fi
echo "gate: green in $(( $(date +%s) - start ))s" >&2
