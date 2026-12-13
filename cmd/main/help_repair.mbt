///|
/// The help of this section's op commands: `diagnose`, `integration`.
fn repair_help() -> Array[(String, @help.CommandHelp)] {
  [("diagnose", diagnose_help()), ("integration", integration_help())]
}

///|
fn diagnose_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "diagnose",
    group=by_the_agent,
    text=(
      #|Does the mechanical steps of the skill `diagnosing-bugs`: the human-in-the-loop script, the repeated loop and its verdicts, the debug-log tags and their cleanup, and the check that a forced mutation landed. Building the loop, the hypotheses and the fix stay the agent's.
      #|
      #|- `diagnose loop <steps> --out <script> [--write]` fills the skill's `scripts/hitl-loop.template.sh` (pinned): `<steps>` (a file, `-` for stdin) holds one `step "<instruction>"` or `capture VAR "<question>"` per line, in order (`#` comments and blank lines skipped; `\"` and `\\` escape inside the quotes). The header, `set -euo pipefail` and both helpers stay byte for byte; only the region between `# --- edit below` and `# --- edit above` is replaced, and the `--- Captured ---` printf lines are generated, one per capture. It runs nothing: the person runs the script (`run`). `{"write", "changed", "changes", "undo", "script", "captures": ["ERRORED"], "run": "bash …", "then"}`.
      #|- `diagnose loop --parse <output>` reads the script's output (a file, `-` for stdin) and answers its trailing `KEY=VALUE` lines: `{"captured": {"ERRORED": "y"}, "order": ["ERRORED"]}`.
      #|- `diagnose repeat --run '<command>' [--runs 10] [--tail 5] [--dir .] [--expect red|green] [--symptom <file> [--write]]` runs that one command (with `/bin/sh -c`, in `--dir`) `--runs` times and nothing else, recording each exit code (0 is `green`, any other `red`), its wall time and its last `--tail` output lines. It answers the verdicts, the reproduction rate (red runs over runs, for a flaky bug), `deterministic` (one verdict every run) and `fast` (the slowest run under 10 s: seconds, not minutes): `{"command", "runs": [{"verdict": "red", "code": 1, "ms": 12, "tail": ["…"], "symptom": true}], "verdicts": {"red": 10, "green": 0}, "reproduction_rate": 1, "deterministic": true, "slowest_ms": 15, "fast": true}`. With `--symptom <file>` absent, the first red run's tail is the captured symptom (Phase 2): it previews writing it there, and writes it with `--write` (the answer then carries `changes` and `undo`). With the file there, each run says whether its output still holds it, and `symptom_runs` counts them (Phases 5 and 6: after the fix, none should). `--expect green` (the bug is gone) or `red` refuses `found`, exit 8, when any run's verdict differs. Whether the command can go red on this bug is the agent's call.
      #|- `diagnose tag [--dir .] [--write]` issues a fresh `[DEBUG-xxxx]` prefix: four hex characters found nowhere in the work tree (`git grep`, untracked files too) and never issued before, the same one in a preview and its `--write`; `--write` records it in the repository's `.git/diagnose-tags`, outside the work tree. `{"tag": "a4f2", "prefix": "[DEBUG-a4f2]", "record": "…/.git/diagnose-tags", "write", "changes", "undo"}`.
      #|- `diagnose cleanup [--dir .]` greps the work tree for `[DEBUG-` and every recorded tag, and lists what is left; it never deletes. `{"tags": ["a4f2"], "leftovers": [{"path", "line", "text", "tag", "recorded"}], "clean": true}`; with any leftover, `found`, exit 8.
      #|- `diagnose mutation <file> (--pristine <copy> | --ref <rev>) [--dir .]` diffs the mutated file against the pristine copy you saved (`git diff --no-index`) or the commit before the mutation (`git diff <rev>`), and refuses an empty diff: the mutation never landed, so a red against it proves nothing. `{"file", "against", "landed": true, "diff": "…"}`.
      #|
      #|## Refusals
      #|
      #|`usage` for a missing or wrong argument; `bad_input` for a steps line of neither shape, or output with no `KEY=VALUE` line; `invalid` for a capture name that is no shell identifier, one of the helper's own locals (`var`, `question`, `answer`, `_`), or captured twice; `found` (leftovers, or runs off `--expect`); `empty_change` (the mutation never landed); `bad_ref`; `unreadable`; `would_overwrite` (the script or symptom file is there with other text); `not_a_repo`, `no_git`.
    ),
    args=[
      verbs([
        ("loop", "Fills the HITL script, or `--parse` reads its output."),
        ("repeat", "Runs one command N times: its verdicts."),
        ("tag", "Issues a fresh `[DEBUG-xxxx]` prefix."),
        ("cleanup", "Lists the debug lines left."),
        ("mutation", "Refuses a forced mutation that never landed."),
      ]),
      @help.Arg::positional(
        "file",
        help="`loop`: the steps' file, or `-` for stdin; `mutation`: the mutated file.",
        required=false,
      ),
      dir_arg,
      @help.Arg::option("out", help="`loop`: where the script goes."),
      @help.Arg::option(
        "parse",
        help="`loop`: the script's output to read the captured values of.",
      ),
      @help.Arg::option("run", help="`repeat`: the one command to run."),
      @help.Arg::option("runs", help="`repeat`: how many times.", default="10"),
      @help.Arg::option(
        "tail",
        help="`repeat`: how many last output lines to keep of each run.",
        default="5",
      ),
      @help.Arg::option(
        "expect",
        help="`repeat`: `red` or `green`; refused when a run differs.",
      ),
      @help.Arg::option(
        "symptom",
        help="`repeat`: the captured symptom's file: saved from the first red run, else compared with.",
      ),
      @help.Arg::option(
        "pristine",
        help="`mutation`: the copy saved before the mutation.",
      ),
      @help.Arg::option(
        "ref",
        help="`mutation`: the commit holding the code before the mutation.",
      ),
      write_arg,
    ],
  )
}

///|
fn integration_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "integration",
    group=by_the_agent,
    text=(
      #|Does the git steps of the skill `implement-spec` on the caller's machine: the integration branch, an implementer's worktree, the merges both ways, and the lines that open and finish the draft PR. Every write previews without `--write` and answers its `undo`; nothing is pushed, and no PR or MR is made or edited by this tool.
      #|
      #|- `integration branch --branch <name> [--from <ref>] [--write]` (step 3) makes the integration branch at the default branch's tip, `git symbolic-ref refs/remotes/origin/HEAD` (or `--from`), with `git branch`; it does not switch to it. `{"branch", "from": "origin/main", "commit", "write", "commands", "undo"}`.
      #|- `integration worktree create --branch <integration> --ticket <id> [--write]` (step 4) makes the ticket's worktree with `git worktree add -b <integration>-<id>`, based on the integration branch's tip, under the repository's `.git/mattpocock-cli-worktrees/`, and records it in `.git/mattpocock-cli-worktrees.json`. `{"ticket", "branch", "path", "base", "write", "commands", "manifest", "undo"}`.
      #|- `integration worktree check --branch <integration> [--dir <worktree>] [--write]` (step 4, first bullet) confirms the worktree's merge base with the integration branch is its tip: `{"worktree", "branch", "tip", "head", "merge_base", "based": true}`. When it is not, it answers `found`, exit 8, with the reset in `commands`; `--write` resets onto the tip (`git reset --keep`, which refuses to lose uncommitted changes) and answers `"reset": true` and its `undo`.
      #|- `integration worktree remove --all|--ticket <id> [--write]` (step 9) removes the worktrees the manifest records with `git worktree remove`, and their manifest entries; the branches stay. It refuses `conflict`, removing none, while any holds uncommitted changes. `{"removed": [{"ticket", "branch", "path", "base"}], "write", "commands", "undo", "kept_branches"}`.
      #|- `integration merge --from <branch> [--into <branch>] [--dir .] [--write]` merges `--from` into the branch checked out at `--dir`: the integration tip into an implementer's branch (step 4, third bullet), or an implementer's branch into the integration branch (step 5, the merger). `--into` checks which branch that is. The preview names the conflicts a merge would meet (`git merge-tree`, touching nothing): `{"from", "into", "head", "write": false, "commands", "conflicts": []}`; `--write` merges: `{"changed": true, "merged", "undo"}`. On a conflict it aborts the merge and refuses `conflict`, naming the files: resolving them is an agent's work. Already merged: `{"changed": false, "up_to_date": true}`.
      #|- `integration pr open --branch <integration> --spec <n> [--ticket <n>]… [--base <branch>] [--title <t>] [--host github|gitlab]` (step 3, after the first merge) answers the `git push -u origin` and `gh pr create --draft` (or `glab mr create --draft`) lines, its body a `Closes #n` line for the spec and each ticket. It refuses `empty_change` while the branch has no commit ahead of the base. `{"host", "branch", "base", "ahead": 2, "closes": ["#12", "#13"], "commands": ["…"], "next"}`.
      #|- `integration pr ready --pr <n> [--report <file>]… [--host github|gitlab]` (step 8) answers `gh pr comment <n> --body-file <report>` for each code-review report and `gh pr ready <n>` (`glab mr note`, `glab mr update --ready`). Rewriting the PR's body, keeping its closing lines, is the agent's. `{"host", "pr", "commands", "next"}`.
      #|
      #|The host is `--host`, else `origin`'s. Run the `commands` of `pr` in the person's own workflow: this tool runs none of them.
      #|
      #|## Refusals
      #|
      #|`usage`; `conflict` (the branch or worktree exists, uncommitted changes, a merge conflict, another branch checked out); `bad_ref` (no such branch); `invalid` (a branch name git refuses, an issue reference that is no number); `empty_change` (nothing ahead to open a PR with); `not_configured` (no `origin/HEAD`, or no GitHub or GitLab `origin`, and no option given); `no_such_id` (no worktree for that ticket); `found` (a worktree not based on the tip); `bad_input` (a manifest this tool did not write); `edited_since`; `not_a_repo`, `no_git`, `program_failed`.
    ),
    args=[
      verbs([
        ("branch", "Step 3: makes the integration branch."),
        ("worktree", "Steps 4 and 9: `create`, `check` or `remove` a worktree."),
        ("merge", "Steps 4 and 5: merges, refusing on conflict."),
        ("pr", "Steps 3 and 8: the draft PR's lines, `open` or `ready`."),
      ]),
      @help.Arg::positional(
        "action",
        help="`worktree`: `create`, `check` or `remove`; `pr`: `open` or `ready`.",
        required=false,
        values=[
          ("create", "`worktree`: makes a ticket's worktree."),
          ("check", "`worktree`: confirms it is based on the tip."),
          ("remove", "`worktree`: removes those it made."),
          ("open", "`pr`: the lines that open the draft PR."),
          (
            "ready", "`pr`: the lines that comment the review and mark it ready.",
          ),
        ],
      ),
      dir_arg,
      @help.Arg::option("branch", help="The integration branch."),
      @help.Arg::option(
        "from",
        help="`branch`: its start (default `origin/HEAD`); `merge`: the branch to merge.",
      ),
      @help.Arg::option(
        "into",
        help="`merge`: the branch `--dir` must have checked out.",
      ),
      many(
        "ticket",
        help="`worktree`: the ticket's id; `pr open`: a ticket's issue number.",
      ),
      @help.Arg::flag("all", help="`worktree remove`: every one it made."),
      @help.Arg::option("spec", help="`pr open`: the spec's issue number."),
      @help.Arg::option(
        "base",
        help="`pr open`: the PR's base (default `origin/HEAD`'s branch).",
      ),
      @help.Arg::option("title", help="`pr open`: the PR's title."),
      @help.Arg::option(
        "host",
        help="`pr`: `github` or `gitlab` (default `origin`'s).",
      ),
      @help.Arg::option("pr", help="`pr ready`: the PR's or MR's number."),
      many("report", help="`pr ready`: a code-review report's file."),
      write_arg,
    ],
  )
}
