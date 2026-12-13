///|
/// The help of this section's op commands: `guardrails`, `shoehorn`, `exercises`, `teach`, `quiz`, `doc`, `ground`, `factory`, `skill`.
fn craft_help() -> Array[(String, @help.CommandHelp)] {
  [("guardrails", guardrails_help())]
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
