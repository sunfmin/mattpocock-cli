#!/bin/sh
# Runs the command it is given, then fails naming each temporary directory
# of this tool's (/tmp/<module name>-*, the user's) that the run left
# behind: one there after and not before, whose process (the pid
# `@fs.tmpdir` names it by) has ended. One whose process still runs is a
# concurrent run's, not yet done, and is no leak of this one.
set -eu
cd "$(dirname "$0")/.."
name=$(sed -n 's/^name = "\(.*\)"$/\1/p' moon.mod)
list() {
    find /tmp/ -maxdepth 1 -user "$(id -u)" -name "$name-*" 2>/dev/null | sort
}
before=$(list)
"$@"
# Twice before and once after: the lines only after are the ones uniq keeps.
new=$(printf '%s\n%s\n%s\n' "$before" "$before" "$(list)" | sed '/^$/d' | sort | uniq -u)
leaked=""
for dir in $new; do
    pid=$(printf '%s\n' "$dir" | sed -n 's/.*\.\([0-9][0-9]*\)\.[^.]*$/\1/p')
    [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && continue
    leaked="$leaked
$dir"
done
if [ -n "$leaked" ]; then
    echo "tmp-leaks: \`$*\` left these temporary directories behind; whatever made each must remove it when it ends, pass or fail (tests: @scratch.hold() and defer @scratch.release()):$leaked" >&2
    exit 1
fi
