///|
/// Who runs a command: the agent.
let by_the_agent : String = "Run by the agent"

///|
/// The binary's commands, each answering its help.
enum Command {
  Doctor
  Help
  Grill
  Tickets
  Review
  Coverage
  Upstream
  /// A command doing steps the skills name, by its name and help.
  Op(String, @help.CommandHelp)
}

///|
/// Every command, in the order the manual lists them.
let commands : Array[Command] = [Grill, Tickets, Review] +
  op_commands().map(c => Command::Op(c.0, c.1)) +
  [Coverage, Upstream, Doctor, Help]

///|
/// The option every write takes.
let dry_run : @help.Arg = @help.Arg::flag(
  "dry-run",
  help="Writes nothing: decides as the command would, and answers what it would write and its `undo`.",
)

///|
/// The positional input of `grill` and `tickets`.
fn input(kind : String) -> @help.Arg {
  @help.Arg::positional(
    "file",
    help="The `\{kind}` as a JSON file, or `-` for stdin (reads only; a write needs the file).",
  )
}

///|
impl @help.Command for Command with fn help(self) {
  match self {
    Op(_, help) => help
    Doctor =>
      @help.CommandHelp::new(
        "doctor",
        group=by_the_agent,
        text=(
          #|Says whether this machine can run `mattpocock-cli`: reads everything, changes nothing.
          #|
          #|It asks `git --version`, and looks on PATH (`command -v`) for each other program a command runs: `gh`, `glab`, `bash`, `shellcheck`, `jq`, `claude`, `npx`, `pnpm`, `npm`. Each one missing is a finding naming the commands that refuse `no_git` or `no_program` without it; every other command works.
          #|
          #|Answers `{"findings": [{"finding": "…", "fix": "…"}]}`, empty when there is nothing to fix. Exit 0 whatever it finds.
        ),
      )
    Help =>
      @help.CommandHelp::new(
        "help",
        group=by_the_agent,
        text=(
          #|Shows one topic of this manual, or all of it: each upstream skill is a topic named as the skill is.
          #|
          #|`help <skill>`, such as `help grilling` or `help code-review`, answers the skill's description, where it comes from, each of its steps as this tool carries it (the command that does it, or what needs judgement and why), its supporting files, and its original guidance. `help <skill>/<file>` answers a supporting file, such as `help setup-matt-pocock-skills/triage-labels.md`. It reads nothing and writes nothing: every text is in the binary.
          #|
          #|It answers Markdown, not JSON. A topic that does not exist is refused, `usage`, exit 2, naming the topics there are.
        ),
        args=[
          @help.Arg::positional(
            "topic",
            help="The topic, or `all` for the whole manual; none answers the index.",
            required=false,
          ),
        ],
      )
    Grill =>
      @help.CommandHelp::new(
        "grill",
        group=by_the_agent,
        text=(
          #|Works a design tree in rounds, as the skill `grilling` does: what to ask now, and the person's answers recorded.
          #|
          #|The agent writes the tree and words every question; the person answers; this command keeps the order honest. It reads the tree's file on the caller's machine.
          #|
          #|## The tree
          #|
          #|```json
          #|{"kind": "mattpocock-cli.tree", "version": 1, "decisions": [
          #|  {"id": "store", "title": "Where state lives", "question": "Keep state in SQLite?", "recommendation": "Yes: one file, no server.", "depends_on": [], "answer": null},
          #|  {"id": "sync", "title": "How devices sync", "depends_on": ["store"], "answer": null}
          #|]}
          #|```
          #|
          #|`id` and `title` are required; `depends_on` lists the decisions that must be settled before this one can be asked. A decision is settled when it has an `answer`, open when `answer` is null or missing. `question` and `recommendation` are the agent's wording: word `question` so that "yes" accepts the recommendation. Any other field is refused.
          #|
          #|## Verbs
          #|
          #|- `grill next <file>` answers the frontier, every open decision whose prerequisites are all settled, in the tree's order, numbered `Q1`, `Q2`, …; the round to ask in the skill's format when each is worded; the open decisions waiting, with what each waits on; and `done` when none is open:
          #|
          #|  `{"done": false, "frontier": [{"q": "Q1", "id": "store", "title": "…"}], "unworded": [], "waiting": [{"id": "sync", "title": "…", "waits_on": ["store"]}], "settled": 0, "open": 2, "round": "❓ **Q1** - **Where state lives**: Keep state in SQLite?\n\n➡️ Yes: one file, no server.", "next": "…"}`
          #|
          #|  `round` is null while a frontier decision is unworded (`unworded` names it) or when nothing is open.
          #|- `grill settle <file> --id <id> --answer <text>` records the person's answer, only for a decision on the frontier, and writes the tree back (whole, in its canonical form). Answers `{"file", "id", "answer", "changed", "dry_run", "frontier": [ids], "undo": ["mattpocock-cli grill reopen <file> --id <id>"]}`; `undo` is there only when it changed something. The same answer again changes nothing.
          #|- `grill reopen <file> --id <id>` takes an answer back, refused while a settled decision depends on it. Its `undo` settles it again with the answer it had.
          #|
          #|Settle and reopen take `--dry-run`. Run one write at a time on a tree: they take no lock.
          #|
          #|## Refusals
          #|
          #|`bad_input`, `unknown_kind`, `unknown_version`, `unknown_field` for the file; `no_id`, `duplicate_id`, `missing_dependency`, `self_dependency`, `cycle` for its graph, every fault at once; `no_such_id`, `not_ready`, `settled_dependants` for a write; `needs_file` for a write from `-`; `unreadable`.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("next", "Answers the frontier and the round to ask."),
            (
              "settle", "Records the person's answer: takes `--id` and `--answer`.",
            ),
            ("reopen", "Takes an answer back: takes `--id`."),
          ]),
          input("mattpocock-cli.tree"),
          @help.Arg::option("id", help="The decision's id."),
          @help.Arg::option(
            "answer",
            help="The person's answer, in their words: never the agent's.",
          ),
          dry_run,
        ],
      )
    Tickets =>
      @help.CommandHelp::new(
        "tickets",
        group=by_the_agent,
        text=(
          #|Works a list of tickets with blocking edges, as the skills `to-tickets` and `wayfinder` do: what can start now, and local ticket files in dependency order.
          #|
          #|The agent drafts the tickets and their edges, and the person approves the breakdown; this command orders, checks and writes them. It reads and writes on the caller's machine only, and publishes nothing to any tracker.
          #|
          #|## The list
          #|
          #|```json
          #|{"kind": "mattpocock-cli.tickets", "version": 1, "tickets": [
          #|  {"id": "schema", "title": "Store carts", "what": "A cart survives a reload.", "acceptance": ["a reload keeps the cart"], "blocked_by": [], "status": "open"},
          #|  {"id": "checkout", "title": "Pay for a cart", "what": "…", "acceptance": ["…"], "blocked_by": ["schema"], "status": "open"}
          #|]}
          #|```
          #|
          #|A ticket's `status` is `open` (the default), `claimed` (someone works it) or `done`; unlike a decision, which is only open or settled. `what` and `acceptance` are needed to plan files. Any other field is refused.
          #|
          #|## Verbs
          #|
          #|- `tickets ready <file>` answers the tickets free to start (open, unclaimed, every blocker done) in list order, those claimed, those waiting with the blockers still open, and whether all are done: `{"ready": [{"id", "title"}], "claimed": […], "waiting": [{"id", "title", "waits_on": […]}], "done": 0, "open": 2, "all_done": false}`.
          #|- `tickets plan <file> --feature <slug>` previews, writing nothing, the to-tickets skill's local files: one per ticket at `.scratch/<feature>/issues/<NN>-<slug>.md` under `--dir`, numbered from `01` so each comes after its blockers (otherwise in list order), each filled from the skill's template with `**Status:**` set to `--label`. Answers `{"feature", "dir", "files": [{"path", "number", "id", "title", "state", "text"}], "next"}`; `state` is `new`, `same` (already there with this text) or `differs`.
          #|- `tickets write <file> --feature <slug>` writes the files that are `new`, once the person approved the breakdown; it is refused `would_overwrite`, writing nothing, when any `differs`. Answers `{"dry_run", "changed", "paths", "undo": ["mattpocock-cli tickets remove …"]}`. Run again, it writes nothing.
          #|- `tickets remove <file> --feature <slug>` removes exactly the files `write` would write that still hold that text, then their directories once empty; refused `edited_since`, removing nothing, when one was edited. Its `undo` writes them again.
          #|
          #|- `tickets mark <file> --id <id> --status open|claimed|done` sets one ticket's status in the list and writes the list back (implement-spec step 5: done once its work is merged); the write half `ready` lacks. It answers `{"file", "id", "status", "before": "open", "changed": true, "dry_run": false, "undo": ["mattpocock-cli tickets mark … --status open"], "board": {…}}`, `board` being what `ready` would answer now. `no_such_id` for an id the list lacks; marked again, it changes nothing.
          #|
          #|`write`, `remove` and `mark` take `--dry-run`, and need the list as a file. Run one at a time.
          #|
          #|## Refusals
          #|
          #|The input's and its graph's, as `grill` names them; `unwritten` for a ticket with no `what` or `acceptance`; `bad_feature`; `needs_file`; `no_such_id` and `usage` (no `--id`, or a `--status` of none of the three) for `mark`; `would_overwrite`; `edited_since`; `unreadable`.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("ready", "Answers what can start now."),
            ("plan", "Previews the local ticket files: takes `--feature`."),
            ("write", "Writes them: takes `--feature`."),
            ("remove", "Removes what `write` wrote: takes `--feature`."),
            ("mark", "Sets a ticket's status: takes `--id` and `--status`."),
          ]),
          input("mattpocock-cli.tickets"),
          @help.Arg::option(
            "feature",
            help="The feature's slug: the directory under `.scratch/`.",
          ),
          @help.Arg::option(
            "dir",
            help="The project the files go in.",
            default=".",
          ),
          @help.Arg::option(
            "label",
            help="Each file's `**Status:**`: the triage label for an agent to take it.",
            default="ready-for-agent",
          ),
          @help.Arg::option("id", help="`mark`: the ticket's id."),
          @help.Arg::option("status", help="`mark`: its new status.", values=[
            ("open", "Not started."),
            ("claimed", "Someone works it."),
            ("done", "Its work is merged."),
          ]),
          dry_run,
        ],
      )
    Review =>
      @help.CommandHelp::new(
        "review",
        group=by_the_agent,
        text=(
          #|Prepares a two-axis review of the changes since a fixed point, as the skill `code-review` does before it runs its sub-agents.
          #|
          #|`review prepare --base <ref>` reads the git repository at `--dir` on the caller's machine and writes nothing. It resolves the fixed point (`git rev-parse`), reads the change against its merge base (`git diff --merge-base`), the untracked files (`git ls-files --others --exclude-standard`) and the commits since (`git log <base>..HEAD`); finds the issue references in the commit messages (`#123`, `!67`), the spec candidates (files under `docs/`, `specs/` or `.scratch/` sharing a word with the branch's name) and the documented standards (`CODING_STANDARDS.md` and `CONTRIBUTING.md` first, then `AGENTS.md`, `CLAUDE.md`, style guides and `docs/` named for standards); and assembles the two sub-agent prompts with the smell baseline in full.
          #|
          #|It answers `{"base", "commit", "merge_base", "head", "branch", "commands": ["git diff --merge-base main", …], "changed": [{"path", "status", "added", "deleted"}], "untracked": […], "commits": [{"sha", "subject"}], "issue_refs": ["#12"], "spec_candidates": […], "standards": […], "smells": [{"name", "what", "fix"}], "standards_prompt": "…", "spec_prompt": "…", "next": […]}`. `added` and `deleted` are null for a binary file.
          #|
          #|The agent then picks the spec (an issue it fetches, a candidate, or the person's word), runs both reviews in parallel and reports them apart: `next` says so.
          #|
          #|## Refusals
          #|
          #|`review aggregate --standards <file>|- [--spec <file>|-]` is step 5: it takes the two sub-agents' reports and answers them verbatim under `## Standards` and `## Spec`, never merged or reranked. Without `--spec` (the Spec sub-agent skipped: there is no spec) it puts "no spec available" under `## Spec`. It writes nothing. `{"text": "## Standards\n\n…\n\n## Spec\n\n…\n", "spec": true, "next": "…"}`: present `text` as it is, then end with your one-line summary.
          #|
          #|A bad ref or an empty change fails here, not inside two sub-agents: `bad_ref`, `empty_change` (no diff and no untracked file); `not_a_repo`; `no_git`; `usage` without `--base`: ask the person for the fixed point. `review aggregate` refuses `usage` without `--standards`, `invalid` for an empty report, `unreadable` for a file it cannot read.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("prepare", "Reads the change and assembles both reviews' prompts."),
            ("aggregate", "Answers both reports under their headings."),
          ]),
          @help.Arg::option(
            "base",
            help="The fixed point: a commit, branch, tag, `main`, `HEAD~5`.",
          ),
          @help.Arg::option(
            "dir",
            help="A directory in the repository to review.",
            default=".",
          ),
          @help.Arg::option(
            "standards",
            help="The Standards sub-agent's report: a file, or `-` for stdin.",
          ),
          @help.Arg::option(
            "spec",
            help="The Spec sub-agent's report: a file, or `-` for stdin; leave it out when there is no spec.",
          ),
        ],
      )
    Coverage =>
      @help.CommandHelp::new(
        "coverage",
        group=by_the_agent,
        text=(
          #|Answers how this tool carries every step of every pinned upstream skill, and refuses where the inventory falls short.
          #|
          #|It reads nothing outside the binary. For each of the upstream's skills it answers its path, the pinned revision, its group and maturity, the digest of its files, and each step in order: `run` with the command that does it and the tests of the real binary that hold that command; `planned`, fixed work with the command planned for it, done meanwhile by the original guidance; or `judgement`, with exactly what needs it.
          #|
          #|`{"revision": "…", "counts": {"skills": 40, "run": 0, "planned": 0, "judgement": 0}, "planned": [{"command", "steps"}], "skills": [{"name", "path", "revision", "group", "maturity", "digest", "steps": [{"title", "kind", "command", "tests"}]}]}`
          #|
          #|## Refusals
          #|
          #|When the inventory does not cover the pin whole, it answers the same report with `error` and `faults`, each `coverage_gap`, and exits 9: a skill `missing` from the inventory or audited twice (`duplicate`); `stale`, its files changed since its audit; `dangling`, an entry with no skill or a step naming no command; `empty`, a skill with no step or a judgement with no reason; `planned`, a step whose command is not built yet; `untested`, a command a step runs with no test of the binary answering (`<command> answers …`) and refusing (`<command> refuses …`).
        ),
      )
    Upstream =>
      @help.CommandHelp::new(
        "upstream",
        group=by_the_agent,
        text=(
          #|Answers how another revision of mattpocock/skills differs from the one this build pins: files added, edited and removed, references and scripts among them.
          #|
          #|`upstream diff --checkout <dir> --rev <rev>` reads a checkout of mattpocock/skills that the caller chose, through `git ls-tree`, and writes nothing; it fetches nothing, so fetch first for a newer revision. It compares the git blob id of every file under `skills/`, `LICENSE` and `.claude-plugin/plugin.json` with the pin's.
          #|
          #|`{"pinned": "<sha>", "revision": "<sha>", "added": ["skills/…"], "edited": […], "removed": […], "skills": ["grilling"], "same": false, "next": "…"}`
          #|
          #|It never moves the pin: that is a change of its own, made by hand, after which `coverage` names each skill whose files moved as `stale` until it is audited again.
          #|
          #|## Refusals
          #|
          #|`bad_ref` when the revision does not resolve in the checkout or the checkout is not a repository; `no_git`.
        ),
        args=[
          @help.Arg::positional("verb", help="What to do.", values=[
            ("diff", "Compares a revision with the pin."),
          ]),
          @help.Arg::option(
            "checkout",
            help="A checkout of mattpocock/skills.",
            default=".",
          ),
          @help.Arg::option(
            "rev",
            help="The revision to compare: a commit, branch or tag of that checkout.",
            default="HEAD",
          ),
        ],
      )
  }
}

///|
/// The binary's manual, assembled from the help written on each type.
fn manual() -> @help.Help[Command] {
  let manual = @help.Help::new(
    @core.binary,
    text=(
      #|An unofficial CLI for agents working with Matt Pocock's skills: each of the upstream's skills as a topic of this manual, and the steps of them a program can do as commands.
      #|
      #|Start from a skill: `mattpocock-cli help <skill>`, such as `help grilling`, `help to-tickets` or `help code-review`, answers its guidance and each of its steps, with the command that does it or what needs your judgement. `mattpocock-cli help upstream` lists every skill. Run `mattpocock-cli <command> --help` before a command's first run, and `mattpocock-cli doctor` first on a new host.
      #|
      #|The commands do the fixed work: the frontier of a design tree, the tickets free to start, local ticket files in dependency order, the material of a code review. The reasoning stays the agent's (wording, choosing dependencies, reading code) and the decisions the person's. Nothing runs a model, nothing reaches the network, and nothing is written but by a write command, which takes `--dry-run` and answers its `undo`.
      #|
      #|Every command answers one JSON object on stdout, with `--json` or without: none answers in words yet, so a script that parses an answer passes `--json`. `help` answers Markdown. A refusal is `{"error": "…", "faults": [{"code": "…", "message": "…", "fix": "…"}]}`, its exit code the first fault's; each code is one of:
      #|
      #|{table:refusal}
    ),
    commands~,
  ).table("refusal", @core.Refusal::all())
  for topic in @inventory.topics(@core.binary) {
    manual.topic(topic) |> ignore
  }
  manual
}

///|
/// Every command's name as a step names it: `grill next`, `coverage`.
fn command_names(manual : @help.Help[Command]) -> Array[String] {
  manual
  .paths(served=_ => true)
  .map(path => {
    path.1.trim_start(chars="/").to_owned().replace_all(old="/", new=" ")
  })
}

///|
/// Prints `answer` and exits with its code.
fn finish(answer : @core.Answer) -> Unit {
  @output.answer(ToJson::to_json(answer))
  exit(answer)
}

///|
/// Exits with `answer`'s code, once it is printed.
fn exit(answer : @core.Answer) -> Unit {
  let code = answer.exit_code().get()
  if code != 0 {
    @env.exit(code)
  }
}

///|
/// Answers `help`: the index with no topic, else the topic, `all` the whole
/// manual.
fn help(manual : @help.Help[Command], args : @argparse.Matches) -> Unit {
  let topic = value(args, "topic")
  let answer = try {
    if topic == "" {
      manual.index()
    } else {
      manual.topic_help(topic)
    }
  } catch {
    Faults(faults) => return finish(@core.Answer::usage(faults.join("; ")))
  }
  @output.markdown(answer)
}

///|
/// The `Request` of a command with verbs, or a `usage` refusal's message.
fn request(
  command : Command,
  args : @argparse.Matches,
) -> Result[@core.Request, String] {
  let verb = value(args, "verb")
  let file = value(args, "file")
  let id = value(args, "id")
  let dry_run = flag(args, "dry-run")
  let feature = value(args, "feature")
  let needs = fn(
    name : String,
    what : String,
  ) -> Result[@core.Request, String] {
    Err("`\{verb}` takes `--\{name} <\{what}>`")
  }
  match (command, verb) {
    (Grill, "next") => Ok(Grill(Next(file~)))
    (Grill, "settle") if id == "" => needs("id", "id")
    (Grill, "settle") if !args.values.contains("answer") =>
      needs("answer", "the person's answer")
    (Grill, "settle") =>
      Ok(Grill(Settle(file~, id~, answer=value(args, "answer"), dry_run~)))
    (Grill, "reopen") if id == "" => needs("id", "id")
    (Grill, "reopen") => Ok(Grill(Reopen(file~, id~, dry_run~)))
    (Tickets, "ready") => Ok(Tickets(Ready(file~)))
    (Tickets, "mark") => Ok(Op(op_of("tickets", "mark", args)))
    (Tickets, _) if feature == "" => needs("feature", "slug")
    (Tickets, verb) => {
      let dir = value(args, "dir")
      let label = value(args, "label")
      match verb {
        "plan" => Ok(Tickets(Plan(file~, feature~, dir~, label~)))
        "write" => Ok(Tickets(Write(file~, feature~, dir~, label~, dry_run~)))
        _ => Ok(Tickets(Remove(file~, feature~, dir~, label~, dry_run~)))
      }
    }
    (Review, "aggregate") => Ok(Op(op_of("review", "aggregate", args)))
    (Review, _) if value(args, "base") == "" =>
      Err(
        "`review prepare` takes `--base <ref>`, the fixed point: ask the person for it",
      )
    (Review, _) => Ok(Review(base=value(args, "base"), dir=value(args, "dir")))
    (Upstream, _) =>
      Ok(Upstream(checkout=value(args, "checkout"), rev=value(args, "rev")))
    (Op(name, _), verb) => Ok(Op(op_of(name, verb, args)))
    (Coverage, _) => Ok(Coverage)
    (Doctor, _) => Ok(Doctor)
    _ => Err("no verb `\{verb}`")
  }
}

///|
/// Entry point: parse argv into a `Request`, carry it to `handle`, print its
/// `Answer` with the exit code it derives.
async fn main {
  let argv = @env.args()[1:].to_owned()
  if argv == ["--version"] {
    @output.markdown("\{@core.binary} \{version}")
    return
  }
  let manual = manual()
  match manual.parse(argv, env=@env.get_env_vars()) {
    Answer(text) => @output.markdown(text)
    Refused(why) => finish(@core.Answer::usage(why))
    Run(Help, args) => help(manual, args)
    Run(command, args) =>
      match request(command, args) {
        Err(why) => finish(@core.Answer::usage(why))
        Ok(request) =>
          finish(
            @service.handle(
              request,
              commands=command_names(manual),
              tests=test_names,
            ),
          )
      }
  }
}

///|
/// The one value an argument was given; empty when it was given none.
fn value(args : @argparse.Matches, name : String) -> String {
  match args.values.get(name) {
    Some([value, ..]) => value
    _ => ""
  }
}

///|
/// Whether a flag was given.
fn flag(args : @argparse.Matches, name : String) -> Bool {
  args.flags.get(name).unwrap_or(false)
}
