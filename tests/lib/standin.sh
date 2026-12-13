# Sourced by each stand-in under tests/standins/ (truefit.toml declares
# them), before its program's own answers: the world a test gives it.
#
# A test links a stand-in into a directory of its own as `<dir>/<name>`, and
# may write beside the link `<dir>/<name>.answers/`. Each call then records
# there `calls` (its words on one line, appended), `argv` (its words, one a
# line) and `pwd` (where it ran), and is answered by the first entry, in name
# order, whose `<n>.when` (a `case` pattern of its words joined by spaces)
# matches: `<n>.out` on stdout, `<n>.err` on stderr, exit `<n>.exit`
# (default 0). With no entry matching, no directory, or a fault asked for
# (TRUEFIT_FAULT, which the stand-in answers as its program fails), the
# stand-in goes on to answer as its program does.
standin_answers="$0.answers"
if [ -d "$standin_answers" ]; then
    printf '%s\n' "$*" >>"$standin_answers/calls"
    printf '%s\n' "$@" >"$standin_answers/argv"
    pwd >"$standin_answers/pwd"
    for standin_when in "$standin_answers"/*.when; do
        [ -z "${TRUEFIT_FAULT:-}" ] || break
        [ -f "$standin_when" ] || continue
        standin_entry=${standin_when%.when}
        # The entry's text, unquoted, is the pattern.
        # shellcheck disable=SC2254
        case "$*" in
        $(cat "$standin_when"))
            if [ -f "$standin_entry.out" ]; then cat "$standin_entry.out"; fi
            if [ -f "$standin_entry.err" ]; then cat "$standin_entry.err" >&2; fi
            exit "$(cat "$standin_entry.exit" 2>/dev/null || echo 0)"
            ;;
        esac
    done
fi

# What a package manager runs in a project: the script `<name>` of
# package.json (`standin_project_script`, its text, empty when it has none),
# run by `standin_project_run` with the rest of the words after it, as npm,
# pnpm and yarn give them; or its bin in node_modules/.bin
# (`standin_project_bin`, returning 1 when there is none).
standin_project_script() {
    [ -f package.json ] || return 1
    sed -n "s/.*\"$1\": *\"\([^\"]*\)\".*/\1/p" package.json | head -n 1
}
standin_project_run() {
    standin_script=$1
    shift
    PATH="$PWD/node_modules/.bin:$PATH" exec sh -c "$standin_script \"\$@\"" sh "$@"
}
standin_project_bin() {
    [ -x "node_modules/.bin/$1" ] || return 1
    standin_bin=$1
    shift
    PATH="$PWD/node_modules/.bin:$PATH" exec "node_modules/.bin/$standin_bin" "$@"
}
