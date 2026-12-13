///|
/// The option a command reads its JSON input from.
fn author_from(what : String) -> @help.Arg {
  @help.Arg::option(
    "from",
    help="A file holding \{what}, or `-` for stdin.",
    default="-",
  )
}

///|
/// The option naming the file a rendered body is written to.
let author_out : @help.Arg = @help.Arg::option(
  "out",
  help="A file to write the body to (with `--write`); without it the body is only answered.",
)

///|
/// The help of this section's op commands: `spec`, `pr`, `design`, `architecture`, `file`, `branch`, `prototype`.
fn author_help() -> Array[(String, @help.CommandHelp)] {
  [
    (
      "spec",
      @help.CommandHelp::new(
        "spec",
        group=by_the_agent,
        text=(
          #|Renders the skill `to-spec`'s `<spec-template>` from the sections you synthesised: step 3, before `tracker publish`.
          #|
          #|`spec assemble [--from <file>|-] [--out <path>] [--write]` reads a JSON object holding each section by its heading, and lays them out in the template's order: Problem Statement, Solution, User Stories (numbered for you), Implementation Decisions, Testing Decisions, Out of Scope, Further Notes. Every section but User Stories is a string; User Stories is a list, each `As a(n) <actor>, I want <feature>, so that <benefit>`.
          #|
          #|`{"Problem Statement": "…", "Solution": "…", "User Stories": ["As a mobile bank customer, I want to see balance on my accounts, so that I can make better informed decisions about my spending"], "Implementation Decisions": "…", "Testing Decisions": "…", "Out of Scope": "…", "Further Notes": "…"}`
          #|
          #|It answers `{"body": "## Problem Statement\n\n…", "sections": ["Problem Statement", …], "then": "…"}`. With `--out` it writes the body there as any write does: a preview without `--write`, then `{"write", "changed", "changes", "undo", "path"}`. Run `paths check` on the body before you publish it.
          #|
          #|## Refusals
          #|
          #|`invalid` for a section missing or empty, a key that is no section, a story not in the shape (each fault at once, exit 3); `bad_input` for input that is no JSON object; `unreadable`; `would_overwrite` when `--out` holds other text.
        ),
        args=[
          verbs([("assemble", "Renders the spec from its sections.")]),
          author_from("the sections, as JSON"),
          author_out,
          write_arg,
        ],
      ),
    ),
    (
      "pr",
      @help.CommandHelp::new(
        "pr",
        group=by_the_agent,
        text=(
          #|Renders the PR body template of the skill `pr`: `## Summary`, `## Evidence` with **Before:** and **After:**, and `## Merge Danger` with **Door:** and **Blast Radius:**.
          #|
          #|`pr assemble [--from <file>|-] [--out <path>] [--write]` reads `{"summary", "before", "after", "door": "one-way|two-way", "door_note"?, "blast_radius": "<one word>", "ramifications"?}` and fills the template; an optional field left out drops its line. Multi-line evidence stays inside its list item.
          #|
          #|It answers `{"body": "## Summary\n\n…", "then": "…"}`; with `--out` a write, previewed without `--write`. The tool never opens the PR: give the body to your own workflow.
          #|
          #|## Refusals
          #|
          #|`invalid` for a field missing, a door other than `one-way` or `two-way`, a blast radius of more than one word (each fault at once, exit 3); `bad_input` for input that is no JSON object; `unreadable`; `would_overwrite`.
        ),
        args=[
          verbs([("assemble", "Renders the PR body.")]),
          author_from("the fields, as JSON"),
          author_out,
          write_arg,
        ],
      ),
    ),
    (
      "design",
      @help.CommandHelp::new(
        "design",
        group=by_the_agent,
        text=(
          #|Assembles the sub-agent prompts of the skill `codebase-design`'s DESIGN-IT-TWICE.md, step 2.
          #|
          #|`design prompts [--brief <file>|-] [--agents 3|4] [--dir <repo>]` reads your technical brief (file paths, coupling, dependency category, what sits behind the seam) and writes nothing. It answers one prompt per sub-agent, each carrying the brief, one design constraint quoted verbatim from Agent 1 to Agent 3 (Agent 4, ports & adapters, with `--agents 4`), the codebase-design glossary, the terms of the repository's GLOSSARY.md (`context find`), and the five outputs each owes.
          #|
          #|`{"prompts": [{"agent": 1, "constraint": "Minimize the interface: …", "prompt": "…"}], "next": "…"}`
          #|
          #|Spawn one sub-agent per prompt, in parallel, each with a fresh context.
          #|
          #|## Refusals
          #|
          #|`invalid` for an empty brief; `usage` for `--agents` other than 3 or 4; `unreadable`.
        ),
        args=[
          verbs([("prompts", "One prompt per design constraint.")]),
          @help.Arg::option(
            "brief",
            help="A file holding the technical brief, or `-` for stdin.",
            default="-",
          ),
          @help.Arg::option(
            "agents",
            help="How many sub-agents: 3, or 4 when ports & adapters apply.",
            default="3",
          ),
          dir_arg,
        ],
      ),
    ),
    (
      "architecture",
      @help.CommandHelp::new(
        "architecture",
        group=by_the_agent,
        text=(
          #|The fixed work of the skill `improve-codebase-architecture`: where to look, and the HTML report of its candidates.
          #|
          #|- `architecture hotspots [--commits N] [--top N] [--dir <repo>]` reads `git log --name-only -n N` (200 by default) and writes nothing. It counts each file's touches (a commit naming it is one) and each directory's (the commits touching a file directly in it, `.` for the top), and answers the top N of each (10 by default) and a scatter score: the share of all touches the 10 most touched files hold.
          #|
          #|  `{"commits": 200, "touches": 812, "files": [{"path", "touches"}], "directories": [{"path", "touches"}], "scatter": {"top": 10, "touches": 300, "share": 0.37}, "command": "git log …", "next": "…"}`
          #|
          #|  A low share with no path standing out means the changes are scattered: widen the net.
          #|- `architecture report [--from <file>|-] [--dir <repo>] [--write]` renders HTML-REPORT.md's scaffold (the Tailwind CDN, the Mermaid ESM import, the header with the legend, the candidates and the top recommendation) into `<tmpdir>/architecture-review-<timestamp>.html`, the temp directory `$TMPDIR`, else `/tmp`, else `%TEMP%`: never in the repository. It reads:
          #|
          #|  `{"repo"?: "shop", "candidates": [{"title": "Collapse the Order intake pipeline", "strength": "Strong|Worth exploring|Speculative", "category": "in-process|local-substitutable|ports & adapters|mock", "files": ["src/order/intake.ts"], "problem": "…", "solution": "…", "wins": ["Tests hit one interface"], "adr"?: "Contradicts ADR-0007, but …", "before": "<div>…</div>", "after": "<pre class=\"mermaid\">…</pre>"}], "top": {"candidate": "Collapse the Order intake pipeline", "why": "…"}}`
          #|
          #|  `before` and `after` are your diagrams, as HTML fragments; the rest is escaped. The repository's name comes from `--dir` when `repo` is left out. It answers the write, previewed without `--write`, and `path`; then open it (`file open`) and give the person its absolute path.
          #|
          #|## Refusals
          #|
          #|`hotspots`: `empty_change` for a repository with no commits; `not_a_repo`; `no_git`; `usage` for a count that is no number. `report`: `invalid` for a field missing, a strength or category not in the badge row, a win past six words, a script in a fragment (the only scripts are the two CDNs), a top recommendation naming no candidate (each fault at once, exit 3); `bad_input`; `no_program` without `date`; `not_configured` with no temp directory.
        ),
        args=[
          verbs([
            ("hotspots", "The files and directories most touched lately."),
            ("report", "Writes the HTML report of the candidates."),
          ]),
          @help.Arg::option(
            "commits",
            help="How many commits of history to read.",
            default="200",
          ),
          @help.Arg::option(
            "top",
            help="How many files and directories to answer.",
            default="10",
          ),
          author_from("the candidates, as JSON"),
          dir_arg,
          write_arg,
        ],
      ),
    ),
    (
      "file",
      @help.CommandHelp::new(
        "file",
        group=by_the_agent,
        text=(
          #|Opens a file for the person: the architecture report, a logic prototype, a lesson.
          #|
          #|`file open <path> [--platform auto|macos|linux|wsl|windows]` runs `open` on macOS, `xdg-open` on Linux, `wslview` under WSL and `start` (through `cmd`) on Windows, and answers the absolute path to tell them. `auto` reads `OS=Windows_NT` as Windows, `WSL_DISTRO_NAME` or `WSL_INTEROP` as WSL, macOS's system folder as macOS, else Linux.
          #|
          #|`{"path": "/tmp/architecture-review-20261213-101500.html", "platform": "macos", "command": "open /tmp/…", "opened": true, "next": "…"}`
          #|
          #|## Refusals
          #|
          #|`unreadable` for a file that is not there; `no_program` without the opener (give the person the path instead); `program_failed` when it fails; `usage` without a path.
        ),
        args=[
          verbs([("open", "Opens the file with the platform's opener.")]),
          @help.Arg::positional(
            "file",
            help="The file to open.",
            required=false,
          ),
          @help.Arg::option(
            "platform",
            help="`auto`, `macos`, `linux`, `wsl` or `windows`.",
            default="auto",
          ),
        ],
      ),
    ),
    (
      "branch",
      @help.CommandHelp::new(
        "branch",
        group=by_the_agent,
        text=(
          #|Captures a prototype or research findings on a throwaway branch, as the skills `prototype` (rule 6, UI step 6) and `wayfinder` (chart step 5) ask: out of main, never merged, with a pointer from the issue.
          #|
          #|`branch capture --branch prototype/<name>|research/<name> --path <path>… [--base main] [--issue <n>] [--message <text>] [--remote origin] [--dir <repo>] [--write]` commits the paths, as the work tree holds them, onto the base's tree and makes the branch point at that commit. It uses a temporary index, `git commit-tree` and `git update-ref`: your branch, index and work tree stay as they are. A preview (no `--write`) writes its objects to a scratch store and makes no commit and no branch.
          #|
          #|It never pushes and never comments: it answers the lines for your own workflow, `git push origin <branch>` and, with `--issue`, `gh issue comment` (GitHub) or `glab issue note` (GitLab) carrying `pointer`, the branch and commit with their links. On a local tracker add `pointer` to the ticket yourself.
          #|
          #|`{"branch": "prototype/checkout-flow", "base": "main", "base_commit", "tree", "paths": […], "state": "new|same", "commit": "…" | null, "write", "changed", "tracker": "github", "pointer": "The prototype captured on …", "commands": ["git push origin prototype/checkout-flow", "gh issue comment 12 --body '…'"], "undo": ["git update-ref -d refs/heads/prototype/checkout-flow <commit>"], "next": "…"}`
          #|
          #|Run again with the same content, it answers `state: same` and changes nothing.
          #|
          #|## Refusals
          #|
          #|`invalid` for a branch other than `prototype/<name>` or `research/<name>` (never main); `conflict` when the branch exists with other content; `empty_change` when the paths add nothing to the base; `bad_ref` for a base that names no commit; `unreadable` for a path that is not there; `usage` without `--branch` or `--path`; `not_a_repo`; `no_git`; `program_failed` (git's message says why, such as no commit identity).
        ),
        args=[
          verbs([("capture", "Commits the paths onto a throwaway branch.")]),
          @help.Arg::option(
            "branch",
            help="`prototype/<name>` or `research/<name>`, the name in dash-case.",
          ),
          many(
            "path",
            help="A file or directory to capture, relative to `--dir`.",
          ),
          @help.Arg::option(
            "base",
            help="The branch the capture is cut from.",
            default="main",
          ),
          @help.Arg::option(
            "issue",
            help="The issue to leave the pointer on: `12` or `#12`.",
          ),
          @help.Arg::option("message", help="The commit's message."),
          @help.Arg::option(
            "remote",
            help="The remote the push line names.",
            default="origin",
          ),
          dir_arg,
          write_arg,
        ],
      ),
    ),
    (
      "prototype",
      @help.CommandHelp::new(
        "prototype",
        group=by_the_agent,
        text=(
          #|Builds the single self-contained HTML shell of the skill `prototype`'s LOGIC.md, step 3, around your pure logic module.
          #|
          #|`prototype shell --module <file> --out <path.html> [--from <file>|-] [--write]` reads the module (plain JavaScript: a reducer, a machine, pure functions or a class) and the shell's inputs:
          #|
          #|`{"title": "Invoice payments", "question": "One paragraph: the state model and the question it answers.", "initial": {"balance": 100, "status": "open"}, "actions": [{"label": "Pay in full", "dispatch": "reduce(state, {type: 'pay', amount: state.balance})"}], "fields": [{"label": "Balance owed", "key": "balance"}], "scenarios": [{"name": "Happy path", "description": "What it sets up and what to watch for.", "steps": ["Pay in full"]}]}`
          #|
          #|`dispatch` is a JavaScript expression of `state`, the next state; a dispatch that throws is shown as not allowed and leaves the state as it was. `key` reads a field by dotted path. The layout is fixed: the title and question as a visible intro, the labelled state panel re-rendered after every dispatch with the changed fields called out, one free-play button per action, and one walkthrough tab per scenario whose steps are buttons pressed in order, each tab starting from the initial state.
          #|
          #|It answers the write, previewed without `--write`, and `path`; then hand it over or open it (`file open`).
          #|
          #|## Refusals
          #|
          #|`invalid` for a module that references the page (`document`, `window`, `addEventListener`, `querySelector`, `getElementById`, `innerHTML`, `onclick`, `HTMLElement`: don't blur the logic and the page), a module holding `</script`, an input missing, a step naming no action (each fault at once, exit 3); `bad_input`; `unreadable`; `usage` without `--module` or `--out`; `would_overwrite`.
        ),
        args=[
          verbs([("shell", "Writes the HTML shell around the module.")]),
          @help.Arg::option(
            "module",
            help="The pure logic module, a JavaScript file.",
          ),
          @help.Arg::option(
            "out",
            help="The HTML file to write, next to what it prototypes.",
          ),
          author_from("the shell's inputs, as JSON"),
          write_arg,
        ],
      ),
    ),
  ]
}
