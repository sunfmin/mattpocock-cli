///|
/// The help of this section's op commands: `session`, `checks`, `steering`, `handoff`, `questionnaire`, `wizard`, `wiki`.
fn session_help() -> Array[(String, @help.CommandHelp)] {
  [
    (
      "session",
      @help.CommandHelp::new(
        "session",
        group=by_the_agent,
        text=(
          #|Reads an agent's session logs on this machine, as the skill `retro` does in step 2 and in its Tool economy category. For Claude Code they are `~/.claude/projects/<slug>/*.jsonl`, the slug the working directory with every character but a letter or digit written `-`. Both verbs only read.
          #|
          #|- `session find [--dir <cwd>] [--id <id>|--date YYYY-MM-DD]` lists the session logs of the directory the session ran in, each with its time span, and picks the one `--id` starts (its file name), those that ran on `--date`, or by default the current one: the one that ended last.
          #|
          #|  `{"agent": "claude-code", "dir": "/home/me/.claude/projects/-home-me-app", "sessions": [{"id": "5f1c…", "path": "…/5f1c….jsonl", "start": "2026-12-13T06:00:00.000Z", "end": "2026-12-13T07:10:00.000Z", "entries": 412}], "picked": [{"id": "5f1c…", …}]}`
          #|
          #|- `session costs [--id <id>|--date YYYY-MM-DD|--file <log.jsonl>] [--top N]` ranks the session's tool calls by the size of what each returned, in characters and estimated tokens (one per four characters), grouped by tool, largest first, with the `--top` (10) largest calls.
          #|
          #|  `{"session": "5f1c…", "path": "…", "calls": 120, "chars": 480000, "tokens": 120000, "by_tool": [{"tool": "Read", "calls": 40, "chars": 300000, "tokens": 75000}], "top": [{"tool": "Bash", "id": "toolu_…", "input": "{\"command\":\"cat big.log\"}", "chars": 90000, "tokens": 22500}]}`
          #|
          #|Which call was wasteful is your judgement: this only measures.
          #|
          #|## Refusals
          #|
          #|`not_configured` (exit 5) when the directory has no session logs, or `HOME` is unset; `no_such_id` (5) when `--id` or `--date` picks none; `usage` (2) for a date not written YYYY-MM-DD; `unreadable` (6) for a `--file` that is not there.
        ),
        args=[
          verbs([
            ("find", "The session logs and their spans; the one picked."),
            ("costs", "A session's tool calls ranked by result size."),
          ]),
          @help.Arg::option(
            "dir",
            help="The directory the session ran in.",
            default=".",
          ),
          @help.Arg::option("id", help="The session's id, or its start."),
          @help.Arg::option(
            "date",
            help="The day it ran, YYYY-MM-DD: those sessions.",
          ),
          @help.Arg::option("file", help="A session log to read, by its path."),
          @help.Arg::option(
            "top",
            help="How many of the largest calls to list.",
            default="10",
          ),
        ],
      ),
    ),
    (
      "checks",
      @help.CommandHelp::new(
        "checks",
        group=by_the_agent,
        text=(
          #|Finds and runs a repository's own check commands, as the skills `retro` (Automated checks), `implement-spec`, `tdd` (red before green) and `migrate-to-shoehorn` ask.
          #|
          #|- `checks inventory [--dir <repo>]` reads, and writes nothing. It lists the `package.json` scripts named `lint`, `check`, `typecheck`, `test`, `ci` or `validate` (or `<name>:…`), run with the package manager the lock file names (`pnpm`, `yarn`, `bun`, else `npm`); a `Makefile`'s targets of those names; and the checks `Cargo.toml` (`cargo check`, `clippy`, `test`), `go.mod` (`go vet`, `go test`) and `moon.mod.json` (`moon check`, `moon test`) imply. It lists the pre-commit hooks (`.husky/`, `.pre-commit-config.yaml`, `lefthook.yml`) and the CI workflows (`.github/workflows/`, `.gitlab-ci.yml`) with the kinds of check each runs: a declared check it invokes, or a lint, type check or test program it calls directly (`eslint`, `tsc`, `vitest`, `jest`, `cargo test`…). `guardrail` is false, and `findings` says "no guardrail", when neither a hook nor a CI job runs any; `unwired` names the checks none runs. A finding is the answer, exit 0.
          #|
          #|  `{"checks": [{"name": "typecheck", "kind": "typecheck", "command": "pnpm run typecheck", "source": "package.json"}], "hooks": [{"path": ".husky/pre-commit", "kind": "husky", "runs": ["lint"]}], "ci": [{"path": ".github/workflows/ci.yml", "runs": ["test"]}], "guardrail": true, "unwired": ["typecheck"], "findings": []}`
          #|
          #|- `checks run --kind typecheck|test|lint|… | --name <check> [--file <test file>] [--expect pass|fail] [--dir <repo>]` runs one check `checks inventory` finds: the first of `--kind`, or the one `--name` names; with `--file`, the test check on that file alone (a script gets the file as its argument, `cargo test --test <stem>`, `go test ./<dir>`). It answers how it went with the last 40 lines it printed. Without `--expect`, or with `--expect pass`, a failing check refuses `program_failed`; with `--expect fail` (tdd's red step) a passing check refuses `invalid`, and a failing one answers, exit 0.
          #|
          #|  `{"check": "test", "kind": "test", "command": "pnpm run test src/cart.test.ts", "exit": 1, "passed": false, "expect": "fail", "output": "…"}`
          #|
          #|## Refusals
          #|
          #|`usage` (exit 2) without `--kind` or `--name`, or for an `--expect` other than `pass` or `fail`; `bad_input` (3) for a `package.json` that is not JSON; `invalid` (3) for `--file` with a check that takes none, or a check expected to fail that passed; `not_configured` (5) when the repository has no such check; `unreadable` (6) for a `--dir` that is no directory; `no_program` (7) when the package manager or build tool is not on PATH; `program_failed` (7) when the check fails and was not expected to, its answer still printed.
        ),
        args=[
          verbs([
            ("inventory", "The check commands, hooks and CI jobs."),
            ("run", "Runs one check, held to `--expect`."),
          ]),
          dir_arg,
          @help.Arg::option(
            "kind",
            help="`typecheck`, `test`, `lint`, `check`, `ci` or `validate`: the first check of it.",
          ),
          @help.Arg::option("name", help="The check to run, by its name."),
          @help.Arg::option("file", help="One test file to run alone."),
          @help.Arg::option(
            "expect",
            help="`pass` or `fail`: the outcome to hold it to.",
          ),
        ],
      ),
    ),
    (
      "steering",
      @help.CommandHelp::new(
        "steering",
        group=by_the_agent,
        text=(
          #|Measures and edits the steering files an agent reads, as the skills `retro` (Global AGENTS.md, Files) and `setup-ts-deep-modules` (its context pointer) ask.
          #|
          #|- `steering measure [--dir <repo>]` reads, and writes nothing. It answers the lines, characters and estimated tokens (one per four characters) of the repo's `CLAUDE.md`, `AGENTS.md` and `CODING_STANDARDS.md` and the global `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md`, and flags a `CODING_STANDARDS.md` over 1,000 lines. Sizes only: whether a file is particularly large is your call.
          #|
          #|  `{"files": [{"path": "/repo/CLAUDE.md", "scope": "repo", "exists": true, "lines": 40, "chars": 2400, "tokens": 600}, {"path": "/home/me/.codex/AGENTS.md", "scope": "global", "exists": false}], "flags": [], "next": "…"}`
          #|
          #|- `steering pointer --line <text> [--dir <repo>] [--write]` appends the one pointer line to `CLAUDE.md` when it exists, else to `AGENTS.md`, creating `AGENTS.md` when neither does. It previews without `--write`.
          #|
          #|  `{"write": true, "changed": true, "changes": [{"path": "/repo/AGENTS.md", "action": "create", "text": "Packages are deep modules: see [src/packages/README.md](./src/packages/README.md) before adding or importing one.\n"}], "undo": ["rm -- /repo/AGENTS.md"], "file": "/repo/AGENTS.md"}`
          #|
          #|## Refusals
          #|
          #|`usage` (exit 2) without `--line`; `invalid` (3) for a line that is empty or holds a line break; `conflict` (5) when the file already holds the line: it is idempotent; `unreadable` (6) for a `--dir` that is no directory; `edited_since` (6) when the file changed while it ran.
        ),
        args=[
          verbs([
            ("measure", "The sizes of the steering files."),
            ("pointer", "Appends one pointer line."),
          ]),
          dir_arg,
          @help.Arg::option("line", help="The pointer line to append."),
          write_arg,
        ],
      ),
    ),
    (
      "handoff",
      @help.CommandHelp::new(
        "handoff",
        group=by_the_agent,
        text=(
          #|Writes a handoff document and starts a background agent from it, as the skills `handoff` and `claude-handoff` ask. The summary itself is yours to write; redacting secrets and personal information from it is yours too: this tool does not.
          #|
          #|- `handoff assemble [--summary <file>|-] [--skill <name>]… [--name <topic>] [--write]` writes `handoff-<topic>-<YYYYMMDD-HHMMSS>.md` to the OS temp directory (`$TMPDIR`, else `%TEMP%`, else `/tmp`), never the workspace. It starts with the date and time written (UTC) and the warning that every claim was true then but may have moved on, then the summary (read from stdin by default). It keeps the summary's `## Suggested skills` section, filling it from `--skill` when empty, or appends one from `--skill`. It previews without `--write`.
          #|
          #|  `{"write": true, "changed": true, "changes": [{"path": "/tmp/handoff-login-bug-20261213-070500.md", "action": "create", "text": "Written 2026-12-13 07:05 UTC. Every claim below was true then …"}], "undo": ["rm -- /tmp/handoff-login-bug-20261213-070500.md"], "path": "…", "written_at": "2026-12-13 07:05 UTC", "launch": "mattpocock-cli handoff launch --file … --name '<descriptive name>' --write"}`
          #|
          #|- `handoff launch --file <summary> --name <descriptive name> [--dir <cwd>] [--write]` runs `claude --bg --name "<name>" -- "$(cat <file>)"` from `--dir`, the file's text passed as one argument so no shell expands it. Without `--write` it answers the command and runs nothing. Manage the agent with `claude agents`.
          #|
          #|  `{"write": true, "command": "claude --bg --name 'Fix login bug' -- \"$(cat /tmp/handoff.md)\"", "dir": "/repo", "out": "…", "next": "…"}`
          #|
          #|## Refusals
          #|
          #|`usage` (exit 2) for `handoff launch` without `--name` or `--file`; `invalid` (3) when the summary's `## Suggested skills` section is empty, or missing with no `--skill`, or the file to launch is empty; `unreadable` (6) for a summary that cannot be read; `no_program` (7) when `claude` is not on PATH; `program_failed` (7) when it fails.
        ),
        args=[
          verbs([
            ("assemble", "Writes the handoff document to the temp directory."),
            ("launch", "Starts a background agent with it as the prompt."),
          ]),
          @help.Arg::option(
            "dir",
            help="The directory the agent starts in.",
            default=".",
          ),
          @help.Arg::option(
            "summary",
            help="A file holding your summary, or `-` for stdin.",
            default="-",
          ),
          many(
            "skill",
            help="A skill the next agent should call, for the suggested skills section.",
          ),
          @help.Arg::option(
            "name",
            help="assemble: the topic, for the file name; launch: the agent's descriptive name.",
          ),
          @help.Arg::option("file", help="The handoff document to launch from."),
          write_arg,
        ],
      ),
    ),
    (
      "questionnaire",
      @help.CommandHelp::new(
        "questionnaire",
        group=by_the_agent,
        text=(
          #|Writes a questionnaire in the template of the skill `to-questionnaire` (its step 3). The questions are yours to draft, most important first.
          #|
          #|`questionnaire assemble [--spec <file>|-] [--slug <slug>] [--dir <dir>] [--write]` reads the questionnaire as JSON (stdin by default):
          #|
          #|`{"title": "Launch capacity", "purpose": "…", "from": "Ana", "to": "Sam, SRE lead", "use": "…", "context": "…", "how_to_answer": "…", "themes": [{"heading": "Load", "questions": [{"question": "What load is the system expected to handle at launch?", "why": "it decides whether we provision for burst traffic now"}, "Which region serves most users?"]}]}`
          #|
          #|and renders `to-questionnaire-<slug>.md` in `--dir` (slug from the title): the title, Purpose, From/To/use, Context, How to answer, one `##` per theme with each question a `###` followed by its _Why this matters_ line when given and an empty `>` answer stub, and Anything else?. It previews without `--write`.
          #|
          #|`{"write": true, "changed": true, "changes": [{"path": "/dir/to-questionnaire-launch-capacity.md", "action": "create", "text": "## Launch capacity\n\n**Purpose:** …"}], "undo": ["rm -- /dir/to-questionnaire-launch-capacity.md"], "path": "/dir/to-questionnaire-launch-capacity.md"}`
          #|
          #|## Refusals
          #|
          #|`bad_input` (exit 3) for a spec that is not JSON or lacks a field; `invalid` (3) for a compound question (clauses joined by " and " with two question marks: split it) or a slug that is not one; `would_overwrite` (6) when the file is there with other text; `unreadable` (6) for a spec that cannot be read.
        ),
        args=[
          verbs([("assemble", "Renders the questionnaire file.")]),
          dir_arg,
          @help.Arg::option(
            "spec",
            help="A file holding the questionnaire as JSON, or `-` for stdin.",
            default="-",
          ),
          @help.Arg::option(
            "slug",
            help="The file's slug, in place of the title's.",
          ),
          write_arg,
        ],
      ),
    ),
    (
      "wizard",
      @help.CommandHelp::new(
        "wizard",
        group=by_the_agent,
        text=(
          #|Scaffolds and checks a wizard script from the pinned `wizard/template.sh`, as the skill `wizard` (steps 3 and 4) asks, without its secret handling: this tool never reads or writes `.env`, never sets a secret and never traces `set_secret` names to CI. Authoring the stages is yours.
          #|
          #|- `wizard scaffold --to <path> [--title <banner title>] [--write]` copies the template to `--to`, the library above the STAGES marker untouched, the example stage inside `run_wizard` replaced by one empty stage to author, and the banner titled `--title` (`Setup`). It previews without `--write`.
          #|
          #|  `{"write": true, "changed": true, "changes": [{"path": "/repo/scripts/setup.sh", "action": "create", "text": "#!/usr/bin/env bash\n…"}], "undo": ["rm -- /repo/scripts/setup.sh"], "path": "/repo/scripts/setup.sh", "then": "…"}`
          #|
          #|- `wizard check --file <script> [--write]` runs `bash -n`, then `shellcheck` when it is installed, checks the library above the STAGES marker is byte-identical to the template and `TOTAL_STAGES` equals the number of `stage` calls, and with `--write`, once all of that passes, runs `chmod +x`.
          #|
          #|  `{"file": "/repo/scripts/setup.sh", "bash_n": "ok", "shellcheck": "absent|clean|findings", "shellcheck_output": "", "library": "identical|differs|no marker", "total_stages": 3, "stage_calls": 3, "executable": true, "write": true, "changed": true, "undo": ["chmod -x /repo/scripts/setup.sh"]}`
          #|
          #|## Refusals
          #|
          #|`usage` (exit 2) without `--to` or `--file`; `invalid` (3) when `bash -n` fails, the library differs or has no marker, or `TOTAL_STAGES` is not the number of stages, the answer still printed; `found` (8) when `shellcheck` finds issues; `conflict` (5) when the scaffold's target is there; `unreadable` (6) for a script that cannot be read; `no_program` (7) without `bash`.
        ),
        args=[
          verbs([
            ("scaffold", "Copies the template to a new script."),
            (
              "check", "Holds a script to the template, then makes it executable.",
            ),
          ]),
          @help.Arg::option("to", help="The new script's path."),
          @help.Arg::option("title", help="The wizard's banner title."),
          @help.Arg::option("file", help="The script to check."),
          write_arg,
        ],
      ),
    ),
    (
      "wiki",
      @help.CommandHelp::new(
        "wiki",
        group=by_the_agent,
        text=(
          #|Lints a wiki, the chief-of-staff's memory, as its Remember section asks. It reads, and writes nothing.
          #|
          #|`wiki lint [--dir <wiki>]` reads every markdown page under `--dir` and answers: the pages `index.md` does not link; the orphans, pages no page but the index links; the links (`[text](path)`, `[[name]]`) that resolve to no file; and the undated claims ("Write history, not the present"): each sentence saying "currently" or "now", or holding inline code in a bare present tense (is, are, has, uses, returns, runs…), with no date `YYYY-MM-DD` and no `repo@sha` in the same sentence. Headings and fenced code are skipped; links climbing out of the wiki are not checked. Contradictions and claims newer sources overtook are yours to judge.
          #|
          #|`{"pages": 6, "index": true, "missing_from_index": ["auth.md"], "orphans": ["billing.md"], "broken": [{"page": "index.md", "link": "gone.md"}], "undated": [{"page": "auth.md", "line": 3, "sentence": "The `login` handler currently retries twice."}]}`
          #|
          #|Each kind found refuses `found`, exit 8, with that answer.
          #|
          #|## Refusals
          #|
          #|`found` (exit 8) with the findings; `not_configured` (5) when there are no markdown pages; `unreadable` (6) for a `--dir` that is no directory.
        ),
        args=[
          verbs([("lint", "Holds the wiki to the index, links and dates.")]),
          @help.Arg::option("dir", help="The wiki's folder.", default="."),
        ],
      ),
    ),
  ]
}
