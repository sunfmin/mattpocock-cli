///|
/// The help of this section's op commands: `guardrails`, `shoehorn`, `exercises`, `teach`, `quiz`, `doc`, `ground`, `factory`, `skill`.
fn craft_help() -> Array[(String, @help.CommandHelp)] {
  [
    ("guardrails", guardrails_help()),
    ("shoehorn", shoehorn_help()),
    ("exercises", exercises_help()),
    ("teach", teach_help()),
    ("quiz", quiz_help()),
    ("doc", doc_help()),
    ("ground", ground_help()),
    ("factory", factory_help()),
    ("skill", skill_help()),
  ]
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

///|
fn exercises_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "exercises",
    group=by_the_agent,
    text=(
      #|Scaffolds, lints and renumbers course exercises, as the skill `scaffold-exercises` does. Reading the person's plan into sections, exercises and variants is yours (its step 1); fixing what the lint finds is too.
      #|
      #|- `exercises scaffold [--plan <file>|-] [--commit] [--write]` reads the plan as JSON (stdin by default): `{"sections": [{"number": 5, "name": "memory-skill-building", "exercises": [{"number": 1, "name": "introduction-to-memory", "title": "Introduction to Memory", "description": "…", "variants": ["explainer", "problem", "solution"]}]}]}`. It makes `exercises/XX-<section>/XX.YY-<exercise>/<variant>/readme.md` for each variant (`explainer` when `variants` is left out), holding `# <title>` and the description (the title defaults to the name's words, the description to `Description here`). Names must be dash-case; sections number one more than the last; a section's exercises one more than the last, the first at 1 or after those on disk; a variant is `problem`, `solution`, `explainer` or `explainer.N`, never `.gitkeep` or `speaker-notes.md`. A readme already there with the same text is left; run again, it changes nothing. With `--commit` (and `--write`) it runs `git add` on the readmes and `git commit -m "Scaffold exercise stubs"`, and its undo starts with the `git reset` that takes the commit back.
      #|- `exercises lint` runs `pnpm ai-hero-cli internal lint` in `--dir` and answers its exit; when it fails, each line it printed is filed under the rule of the skill's "Lint rules summary" it names (`other` when none).
      #|- `exercises renumber --from <XX.YY> --to <XX.YY> [--shift] [--write]` moves an exercise to a new number with `git mv`, never `mv`, keeping its name: `exercises/01-retrieval/01.03-embeddings` to `01.04-embeddings`, or into another section that exists. When the number is taken, `--shift` first moves it and every later sibling up one (when the exercise moves earlier in its own section, only those between). The gap it leaves is kept. With `--write` it runs the moves, then the lint as `exercises lint` does; without `pnpm` it says so in `lint`.
      #|
      #|`scaffold` answers the write: `{"write", "changed", "changes": [{"path", "action": "create", "text": "# Introduction to Memory\n\nDescription here\n"}], "undo": ["…"], "readmes": ["exercises/05-memory-skill-building/05.01-introduction-to-memory/explainer/readme.md"], "commands": ["git add -- …", "git commit -m 'Scaffold exercise stubs'"]}`.
      #|
      #|`lint` answers `{"command": "pnpm ai-hero-cli internal lint", "exit": 1, "passed": false, "failures": [{"rule": "No `.gitkeep` files", "count": 1, "lines": ["…/problem/.gitkeep: .gitkeep files are not allowed"]}]}`.
      #|
      #|`renumber` answers `{"write": true, "moves": ["git mv exercises/01-retrieval/01.04-rerank exercises/01-retrieval/01.05-rerank", "git mv exercises/01-retrieval/01.03-embeddings exercises/01-retrieval/01.04-embeddings"], "undo": ["git -C /abs mv …"], "lint": {"command", "exit": 0, "passed": true, "failures": []}}`.
      #|
      #|## Refusals
      #|
      #|- `scaffold`: `bad_input` for a plan that is not JSON of that shape; `invalid` for a name not in dash-case, a number out of sequence, a variant the lint refuses; `conflict` for a number on disk under another name; `would_overwrite` for a readme there with other text; `not_a_repo` or `no_git` with `--commit` outside a repository.
      #|- `lint`: `no_program` without `pnpm`; `found`, exit 8, when the lint fails, its failures still answered.
      #|- `renumber`: `usage` without `--from` or `--to` as `XX.YY`; `no_such_id` for an exercise or section not there; `conflict` for a number taken without `--shift`; `invalid` for the number it has; `not_a_repo`, `no_git`; `program_failed` when a `git mv` fails (an untracked exercise); `found` when the lint after it fails.
    ),
    args=[
      verbs([
        ("scaffold", "Makes the stub readmes of a plan."),
        ("lint", "Runs the course's lint, its failures by rule."),
        ("renumber", "Moves an exercise to a new number with `git mv`."),
      ]),
      dir_arg,
      @help.Arg::option(
        "plan",
        help="The plan as JSON: a file, or `-` for stdin.",
        default="-",
      ),
      @help.Arg::flag(
        "commit",
        help="With `--write`, commits the readmes made.",
      ),
      @help.Arg::option("from", help="The exercise to move: `XX.YY`."),
      @help.Arg::option("to", help="Its new number: `XX.YY`."),
      @help.Arg::flag(
        "shift",
        help="Moves the exercise at `--to` and the later siblings up one first.",
      ),
      write_arg,
    ],
  )
}

///|
fn teach_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "teach",
    group=by_the_agent,
    text=(
      #|Reads a teaching workspace, as the skill `teach` lays it out: paths resolve from the directory `/teach` runs in, `--dir`.
      #|
      #|`teach status` reads, and writes nothing. It answers which of the skill's workspace paths exist (`MISSION.md`, `RESOURCES.md`, `NOTES.md`, `reference/`, `learning-records/`, `lessons/`, `assets/`, as its "Teaching Workspace" lists them), whether `MISSION.md` holds anything, the next lesson number (`lessons/NNNN-*.html`) and learning-record number (`learning-records/NNNN-*.md`), and the names in `assets/`: the components to build the next lesson from. Writing a lesson or record is `record new`.
      #|
      #|`{"workspace": "/abs/dir", "present": {"MISSION.md": true, "reference/": false, "RESOURCES.md": true, "learning-records/": true, "lessons/": true, "assets/": true, "NOTES.md": false}, "missing": ["reference/", "NOTES.md"], "mission_written": true, "next_lesson": "0003", "next_record": "0002", "assets": ["quiz.js", "style.css"], "next": "…"}`
      #|
      #|## Refusals
      #|
      #|`unreadable` for a `--dir` that is no directory.
    ),
    args=[
      verbs([("status", "What the workspace holds, and the next numbers.")]),
      dir_arg,
    ],
  )
}

///|
fn quiz_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "quiz",
    group=by_the_agent,
    text=(
      #|Checks a lesson's quiz, as the skill `teach` asks: every answer of a question the same number of words (and characters, where possible), and the correct answer's position varied across questions.
      #|
      #|`quiz check [file|-]` reads the lesson's HTML (stdin by default) and writes nothing. It reads the quiz from its markup: an element marked `data-question` opens a question, each element marked `data-option` after it is an option (its text, tags dropped), and `data-correct` on one option marks the answer:
      #|
      #|```html
      #|<div data-question><p>Which builds storage strength?</p>
      #|  <button data-option>Rereading the notes</button>
      #|  <button data-option data-correct>Recalling from memory</button>
      #|</div>
      #|```
      #|
      #|`{"questions": [{"question": 1, "options": [{"text": "Rereading the notes", "words": 3, "chars": 19, "correct": false}], "same_words": true, "char_spread": 2, "correct_position": 2}]}`
      #|
      #|## Refusals
      #|
      #|- `found`, exit 8, with the questions answered: a question whose options differ in word count, or every question with its correct option in the same position.
      #|- `invalid`: a question with fewer than two options, or not exactly one marked `data-correct`.
      #|- `bad_input`: no `data-question` in the lesson. `unreadable`: no such file.
    ),
    args=[
      verbs([("check", "Holds a lesson's quiz to the skill's rules.")]),
      @help.Arg::positional(
        "file",
        help="The lesson's HTML file, or `-` for stdin.",
        required=false,
      ),
    ],
  )
}

///|
fn doc_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "doc",
    group=by_the_agent,
    text=(
      #|Appends to a document without losing a byte of it, as the skills `writing-fragments`, `writing-beats` and `writing-shape` write: re-read from disk before every write, append only, never overwrite.
      #|
      #|`doc append --file <path> (--text <text> | --block <file>|-) [--title <title>] [--separator=---] [--readonly <pile>]… [--write]` reads the file as it is on disk now, keeps it whole as the start of the new text, and appends the block after a blank line. `--separator=---` (the `=` form: a bare `---` reads as an option) puts the rule on its own line between blocks (writing-fragments' `\n---\n`), never straight after the title. `--title` is for a file not yet there: it is made with `# <title>` and nothing else before the block (or alone, with no block); on a file already there it is ignored, and `title` says so. `--readonly` names the raw-material pile writing-shape reads (any number): a `--file` that is one is refused. Editing or cutting a fragment in place is yours, by hand.
      #|
      #|It writes only with `--write` and answers the write: `{"write", "changed", "changes": [{"path", "action": "create|edit", "text"}], "undo": ["…"], "bytes": 812}`. If the file changes between the read and the write (the person editing it), nothing is written: `edited_since`; run it again, and it appends to their version.
      #|
      #|## Refusals
      #|
      #|- `usage` without `--file`, or with nothing to append (and no `--title` for a new file).
      #|- `invalid` when `--file` is a `--readonly` pile.
      #|- `edited_since` when the file changed while it ran; `would_overwrite` when a new file appeared.
      #|- `unreadable` for a `--block` file that cannot be read.
    ),
    args=[
      verbs([("append", "Appends one block to a document.")]),
      @help.Arg::option("file", help="The document appended to."),
      @help.Arg::option("text", help="The block itself."),
      @help.Arg::option(
        "block",
        help="A file holding the block, or `-` for stdin.",
      ),
      @help.Arg::option(
        "title",
        help="The working title of a file made now: its single H1.",
      ),
      @help.Arg::option(
        "separator",
        help="A line between blocks, such as `---`: give it as `--separator=---`.",
      ),
      many("readonly", help="A raw-material file that must never be written."),
      write_arg,
    ],
  )
}

///|
fn ground_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "ground",
    group=by_the_agent,
    text=(
      #|Keeps the grounding bookkeeping of the skills `writing-beats` and `writing-shape`: which concepts the reader has, and which candidate blocks can lean on them. Which concepts a block requires and grounds is your judgement: you write them in the candidates.
      #|
      #|`ground check [--state grounded.json] [--candidates <file>|-] [--prerequisite <concept>]… [--land <block>] [--write]` reads the state (under `--dir`; none yet is empty) and answers the grounded concepts (the prerequisites, then what each landed block introduced) and, for each candidate, whether it is reachable (all it requires is grounded), what it is missing, what it grounds, and which other candidates picking it unlocks. `--prerequisite` adds a concept the audience walks in with; `--land` records the candidate of that name as landed, adding its grounds. Those two write the state, only with `--write`; a block landed already is not added twice.
      #|
      #|The candidates: `[{"name": "the-crash", "requires": ["deploy"], "grounds": ["rollback"]}]`. The state: `{"kind": "mattpocock-cli.grounded", "version": 1, "prerequisites": ["deploy"], "landed": [{"name", "requires", "grounds"}]}`.
      #|
      #|`{"state": "/abs/grounded.json", "prerequisites": ["deploy"], "grounded": ["deploy", "rollback"], "landed": ["the-crash"], "candidates": [{"name": "the-fix", "reachable": true, "missing": [], "grounds": ["canary"], "unlocks": ["the-payoff"]}]}`, with `write`, `changes` and `undo` when it records.
      #|
      #|## Refusals
      #|
      #|- `not_ready` for `--land` of a block that leans on a concept nothing grounded: ground it first, or make it a prerequisite.
      #|- `no_such_id` for `--land` of a name the candidates do not hold.
      #|- `bad_input` for a state or candidates file of another shape.
    ),
    args=[
      verbs([
        (
          "check", "Answers what is grounded and which candidates are reachable.",
        ),
      ]),
      dir_arg,
      @help.Arg::option(
        "state",
        help="The state file, under `--dir`.",
        default="grounded.json",
      ),
      @help.Arg::option(
        "candidates",
        help="The candidate blocks as JSON: a file, or `-` for stdin.",
      ),
      many("prerequisite", help="A concept the audience walks in with."),
      @help.Arg::option(
        "land",
        help="The candidate that landed: its grounds are added.",
      ),
      write_arg,
    ],
  )
}

///|
fn factory_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "factory",
    group=by_the_agent,
    text=(
      #|Checks a software-factory design is finished, as the skill `software-factory` defines it: every slot names a product (or, for the observability platform alone, a deliberate none), and every task and ticket source answers every question. The answers themselves are the design: yours and the person's.
      #|
      #|`factory check [file|-]` reads the design as JSON (stdin by default) and writes nothing. The slots are the services of the skill's "Fill every slot" table; `tasks[].answers` answer, in order, the five questions of "Question every task"; `sources` answer, for each ticket source the slot names, what stops it filing the same ticket twice:
      #|
      #|```json
      #|{"slots": {"Ticket tracker": "GitHub Issues", "Ticket source": ["feedback button"], "Git host": "GitHub", "Orchestrator": "GitHub Actions", "Runner": "Actions runner", "Observability platform": "none"},
      #| "tasks": [{"name": "triage", "answers": ["a ticket filed", "labels it", "nothing", "a human reads the label", "the label is set once"]}],
      #| "sources": {"feedback button": "a hash of the text"}}
      #|```
      #|
      #|`{"slots": ["Ticket tracker", "Ticket source", "Git host", "Orchestrator", "Runner", "Observability platform"], "gaps": [], "finished": true}`
      #|
      #|## Refusals
      #|
      #|- `found`, exit 8, with the gaps answered: a slot naming no product, `none` in a slot other than the observability platform, a name that is no slot, no task, a task missing an answer, a ticket source missing its duplicate answer.
      #|- `bad_input` for a design that is not a JSON object. `unreadable`: no such file.
    ),
    args=[
      verbs([("check", "Lists the gaps of a factory design.")]),
      @help.Arg::positional(
        "file",
        help="The design as JSON, or `-` for stdin.",
        required=false,
      ),
    ],
  )
}

///|
fn skill_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "skill",
    group=by_the_agent,
    text=(
      #|Checks a skill's frontmatter against its invocation, as `writing-for-agents/SKILL-MECHANICS.md` "Invocation" sets it.
      #|
      #|`skill check <SKILL.md|dir> [--invocation user|model]` reads the frontmatter and writes nothing. It finds each frontmatter line YAML does not parse, by its line, such as a plain value holding `: `: quote it or fold it with `>`, as an installer (rolesmith) refuses the skill. A user-invoked skill sets `disable-model-invocation: true` and keeps a one-line, human-facing description; a model-invoked one omits the flag and keeps a non-empty description. `--invocation` is the invocation you decided on; left out, it is read from the flag. It answers the description's length in characters as its context load: what a model-invoked skill keeps loaded at all times (0 for a user-invoked one).
      #|
      #|`{"path": "skills/teach/SKILL.md", "name": "teach", "invocation": "user", "disable_model_invocation": true, "description": "Teach the user a new skill or concept, within this workspace.", "description_lines": 1, "description_chars": 61, "context_load": 0}`
      #|
      #|## Refusals
      #|
      #|- `found`, exit 8, with the answer: a user-invoked skill without the flag or with a description that is not one line; a model-invoked skill with the flag or without a description.
      #|- `bad_input` for a file with no frontmatter. `unreadable`: no such file.
    ),
    args=[
      verbs([("check", "Holds a skill's frontmatter to its invocation.")]),
      @help.Arg::positional("file", help="The SKILL.md, or its directory."),
      @help.Arg::option(
        "invocation",
        help="`user` or `model`: the invocation decided on.",
      ),
    ],
  )
}
