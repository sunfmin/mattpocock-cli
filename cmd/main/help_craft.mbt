///|
/// The help of this section's op commands: `guardrails`, `shoehorn`, `exercises`, `teach`, `quiz`, `doc`, `ground`, `factory`, `skill`.
fn craft_help() -> Array[(String, @help.CommandHelp)] {
  [("guardrails", guardrails_help()), ("shoehorn", shoehorn_help())]
}

///|
fn guardrails_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "guardrails",
    group=by_the_agent,
    text=(
      #|Installs and checks the hook that blocks dangerous git commands, as the skill `git-guardrails-claude-code` does. Which scope is the person's answer (its step 1); so is which patterns to add or remove (step 4).
      #|
      #|- `guardrails install --scope project|global [--block <pattern>]… [--unblock <pattern>]… [--write]` does steps 2, 3 and 5 of the skill. It copies the pinned `scripts/block-dangerous-git.sh` to `.claude/hooks/` under `--dir` (project) or `$HOME/.claude/hooks/` (global) and makes it executable, and merges the `PreToolUse` entry matching `Bash` that runs it into `.claude/settings.json` or `$HOME/.claude/settings.json`: every other key is kept, and an entry already there is not added twice. A script already installed is kept as it is, only its `DANGEROUS_PATTERNS` edited: `--block` adds a pattern (an extended regular expression, as `grep -E` reads it) when it is not there, `--unblock` removes one written exactly so; one it does not hold is answered in `absent`. Run again, it changes nothing.
      #|- `guardrails verify --scope project|global` is step 5: it pipes `{"tool_input":{"command":"git push origin main"}}` into the installed script and expects exit 2 and `BLOCKED` on stderr. It needs `jq` on PATH, as the script does: without it the script lets every command through. `registered` says whether the settings file runs the script.
      #|
      #|`install` answers the write: `{"write", "changed", "changes": [{"path", "action", "text"}], "undo": ["…"], "scope": "project", "script": "/abs/.claude/hooks/block-dangerous-git.sh", "settings": "/abs/.claude/settings.json", "command": "\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/block-dangerous-git.sh", "patterns": ["git push", "…"], "absent": []}`. Without `--write` it writes nothing.
      #|
      #|`verify` answers `{"script": "/abs/…/block-dangerous-git.sh", "jq": "jq-1.7.1", "exit": 2, "stderr": "BLOCKED: …", "blocked": true, "registered": true}`.
      #|
      #|## Refusals
      #|
      #|- `usage` without `--scope`.
      #|- `bad_input` when the settings file is not a JSON object (or its `hooks` or `hooks.PreToolUse` is of another shape): fix it by hand, nothing is written.
      #|- `invalid` for a pattern holding a quote, `$`, a backtick or a line end, or a script with no `DANGEROUS_PATTERNS` array.
      #|- `not_configured` for the global scope without `HOME`.
      #|- `would_overwrite`, `edited_since`: a file changed while it ran.
      #|- `verify`: `not_ready` with no script installed or one not executable; `no_program` without `jq`; `program_failed` when the script did not block the push.
    ),
    args=[
      verbs([
        ("install", "Copies the hook, edits its patterns, registers it."),
        ("verify", "Pipes a `git push` into it: it must block."),
      ]),
      dir_arg,
      @help.Arg::option(
        "scope",
        help="`project` (`.claude/` under `--dir`) or `global` (`$HOME/.claude/`): the person's answer.",
      ),
      many("block", help="A pattern to add to `DANGEROUS_PATTERNS`."),
      many("unblock", help="A pattern to remove from `DANGEROUS_PATTERNS`."),
      write_arg,
    ],
  )
}

///|
fn shoehorn_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "shoehorn",
    group=by_the_agent,
    text=(
      #|Finds and rewrites the `as` assertions of test files to `@total-typescript/shoehorn`, as the skill `migrate-to-shoehorn` does. Which files cause trouble is the person's answer (its step 1); installing the package is `pm add @total-typescript/shoehorn`, and the type check afterwards `checks run`.
      #|
      #|- `shoehorn find` searches the `*.test.ts` and `*.spec.ts` files under `--dir` (not `node_modules`, not hidden directories) for the lines `grep -r " as [A-Z]" --include="*.test.ts" --include="*.spec.ts"` matches, and writes nothing. It searches in the tool itself, so it needs no `grep`.
      #|- `shoehorn migrate [--file <test file>]… [--write]` rewrites each `e as unknown as T` to `fromAny(e)` and each `e as T` to `fromPartial(e)`, and adds `import { fromPartial, fromAny } from "@total-typescript/shoehorn";` (only the names it used) before the first import, or merges them into the shoehorn import already there. `as const` is kept. Without `--file` it migrates every test file `find` lists. It touches test files only.
      #|
      #|The rewrite reads text, not a syntax tree. It finds the expression before `as` by reading back over one chain of names, calls, indexes, `!`, `?.`, a bracketed literal (`{…}`, `[…]`, `(…)`, across lines) or a string, with `new` or `await` before it. It leaves, in `skipped` with why: a type that is not capitalised (`as any`, `as string`), a union or intersection type, and an `as` with no such expression before it. It cannot see operators: `a + b as T` becomes `a + fromPartial(b)`, which the type check then names; renames in `import`/`export { a as B }` and `as` in `//` comments are not assertions and are kept. Read `rewrites` before writing.
      #|
      #|`find` answers `{"files": [{"path": "src/user.test.ts", "lines": [{"line": 12, "text": "getUser({ body: { id: \"123\" } } as Request);"}]}], "count": 1}`.
      #|
      #|`migrate` answers the write with `{"rewrites": [{"path", "line": 12, "before": "{ body: { id: \"123\" } } as Request", "after": "fromPartial({ body: { id: \"123\" } })"}], "skipped": [{"path", "line", "before", "why"}], "then": "…"}` beside `write`, `changes` and `undo`. Without `--write` it writes nothing.
      #|
      #|## Refusals
      #|
      #|- `invalid` for a `--file` that is not a test file: shoehorn is for test code only.
      #|- `unreadable` for a file that cannot be read, or a `--dir` that is no directory.
      #|- `edited_since` when a file changed while it ran.
    ),
    args=[
      verbs([
        ("find", "The test files' lines with an `as` assertion."),
        ("migrate", "Rewrites them to `fromPartial` and `fromAny`."),
      ]),
      dir_arg,
      many("file", help="A test file to migrate, under `--dir`."),
      write_arg,
    ],
  )
}
