///|
/// The option a command's files are read under.
let dir_arg : @help.Arg = @help.Arg::option(
  "dir",
  help="The project it reads and writes under.",
  default=".",
)

///|
/// The flag every op that writes takes: without it, it previews.
let write_arg : @help.Arg = @help.Arg::flag(
  "write",
  help="Writes. Without it the command previews: it answers each file it would make, edit or remove and its `undo`, and writes nothing.",
)

///|
/// The verb positional of an op, its values each verb and what it does.
fn verbs(values : Array[(String, String)]) -> @help.Arg {
  @help.Arg::positional("verb", help="What to do.", values~)
}

///|
/// A repeatable option.
fn many(name : String, help~ : String) -> @help.Arg {
  @help.Arg::option(name, help~, repeatable=true)
}

///|
/// Every op command, by its name: the commands that do the steps the skills
/// planned, each with its help.
fn op_commands() -> Array[(String, @help.CommandHelp)] {
  [("setup", setup_help())] +
  domain_help() +
  repair_help() +
  tracker_help() +
  triage_help() +
  author_help() +
  session_help() +
  project_help() +
  craft_help()
}

///|
/// The op `args` asks for: each value and flag given, by name.
fn op_of(command : String, verb : String, args : @argparse.Matches) -> @core.Op {
  let given = []
  let names = args.values.keys().collect()
  names.sort()
  for name in names {
    if name != "verb" {
      given.push((name, FixedArray::from_array(args.values[name])))
    }
  }
  let flags = args.flags.keys().collect()
  flags.sort()
  for name in flags {
    if args.flags[name] {
      given.push((name, ["true"]))
    }
  }
  { command, verb, given: FixedArray::from_array(given), }
}

///|
fn setup_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "setup",
    group=by_the_agent,
    text=(
      #|Reads and writes the per-repo configuration the engineering skills assume, as the skill `setup-matt-pocock-skills` does: the issue tracker, the triage labels and the domain docs.
      #|
      #|- `setup check [--need tracker|labels]… [--default local]` reads `docs/agents/issue-tracker.md`, `triage-labels.md`, `domain.md` and the `## Agent skills` block of `CLAUDE.md` or `AGENTS.md`, and writes nothing. It answers `{"tracker": "github|gitlab|local|other", "tracker_doc": true, "pr_surface": false, "labels": {"needs-triage": "…"} | null, "layout": "single|multi", "domain_doc": true, "agent_skills": "CLAUDE.md" | null}`. Without the tracker doc it refuses `not_configured`: run /setup-matt-pocock-skills. `--need labels` refuses without `triage-labels.md` too (to-spec and to-tickets need both, triage needs labels). `--default local` reads a missing tracker as local markdown, as wayfinder does.
      #|- `setup explore [--contexts N]` is the skill's step 1, read-only: `git remote -v` and each remote's host (`github`, `gitlab`, `other`), which of `CLAUDE.md` and `AGENTS.md` exist and which holds `## Agent skills`, `GLOSSARY.md`, `GLOSSARY-MAP.md`, the legacy `CONTEXT.md` and `CONTEXT-MAP.md` (`legacy`), `docs/adr/` and `src/*/docs/adr/`, `docs/agents/`, `.scratch/`, and whether a `triage` skill folder is installed (`.claude/skills`, `.agents/skills`, here or under `HOME`). `recommend` derives step 2: the tracker from the remote, else the four-option menu; section B only when triage is installed; the layout, multi only when `--contexts` (your count of bounded contexts) is over 1. Without git it answers `"git": false` and no remote.
      #|- `setup remote --url <url> [--write]` makes the repository reachable (section A): `git init` when it is no repository, `git remote add origin <url>` when there is no `origin`, then `gh repo view` (or `glab repo view` for GitLab) must print the project. It refuses `conflict` when `origin` points elsewhere, `invalid` for a URL that is neither GitHub nor GitLab, `no_program` without `gh` or `glab`, `program_failed` when the view fails (a login, access: the message says). Without `--write` it answers the commands it would run.
      #|- `setup migrate [--write]` moves the legacy `CONTEXT.md` and `CONTEXT-MAP.md` to their `GLOSSARY` names with `git mv` and rewrites the names in `docs/agents/domain.md`, once the person accepts the offer. It refuses `conflict` when a target exists.
      #|- `setup write --tracker github|gitlab|local|other [--labels default|<role>=<label>,…] [--layout single|multi] [--file CLAUDE.md|AGENTS.md] [--write]` does steps 3 to 5: upserts the `## Agent skills` block in `CLAUDE.md`, else `AGENTS.md` (it never creates one beside the other; `--file` only when neither exists, after asking the person), and renders `docs/agents/issue-tracker.md` from the pinned seed with the PR-surface flag off, `triage-labels.md` with the overrides (only with `--labels`: give it when triage is installed and section B ran), and `domain.md` as seeded. On GitLab the block says to write MR descriptions with the `pr` skill. Without `--write` it answers the drafts to show the person (step 3). `--tracker other` refuses `invalid`: that doc is prose you write from the person's description.
      #|- `setup labels` lists the tracker's labels (`gh label list`, `glab label list`) and answers the configured ones it lacks with the `gh label create` or `glab label create` lines that create them: it never writes to the tracker itself, so run them. Refused `invalid` on a local tracker, `not_configured` without the docs, `no_program` without `gh` or `glab`.
      #|
      #|A write answers `{"write", "changed", "changes": [{"path", "action": "create|edit|delete", "text"}], "undo": ["…"]}`; run `undo`'s lines, in order, to take it back.
    ),
    args=[
      verbs([
        ("check", "Reads the configuration: refused when it is missing."),
        ("explore", "Step 1: what the repository has, read-only."),
        ("remote", "Wires `origin` and checks the tracker sees it."),
        ("migrate", "Moves the legacy CONTEXT files to their GLOSSARY names."),
        ("write", "Steps 3 to 5: the block and the three docs."),
        ("labels", "The configured labels the tracker lacks."),
      ]),
      dir_arg,
      many(
        "need",
        help="What the caller needs configured: `tracker` or `labels`.",
      ),
      @help.Arg::option(
        "default",
        help="`local`: read a missing tracker as local markdown.",
      ),
      @help.Arg::option(
        "contexts",
        help="Your count of the repository's bounded contexts.",
      ),
      @help.Arg::option("url", help="The repository's GitHub or GitLab URL."),
      @help.Arg::option(
        "tracker",
        help="`github`, `gitlab`, `local` or `other`.",
      ),
      @help.Arg::option(
        "labels",
        help="`default`, or `<role>=<label>` pairs joined by commas.",
      ),
      @help.Arg::option("layout", help="`single` or `multi`.", default="single"),
      @help.Arg::option(
        "file",
        help="`CLAUDE.md` or `AGENTS.md`: which to create when neither exists.",
      ),
      write_arg,
    ],
  )
}

///|
fn domain_help() -> Array[(String, @help.CommandHelp)] {
  [
    (
      "context",
      @help.CommandHelp::new(
        "context",
        group=by_the_agent,
        text=(
          #|Finds the domain docs to read before exploring, as `docs/agents/domain.md` and the skill `domain-modeling` lay them out: the glossaries and the ADRs.
          #|
          #|`context find [--area <path>]` reads, and writes nothing. When `GLOSSARY-MAP.md` exists it answers its contexts and their `GLOSSARY.md` paths (`layout: multi`); otherwise the root `GLOSSARY.md` (`single`), or `none`, with `next` saying to create one lazily. It lists each ADR under `docs/adr/` and `src/<context>/docs/adr/` with its H1. With `--area`, `relevant` ranks the glossaries and ADR directories whose context holds that path first, then the rest. Absent files are left out of the answer: domain.md says to proceed silently.
          #|
          #|`{"layout": "single", "contexts": [{"name", "glossary", "what", "exists"}], "adrs": [{"path", "title"}], "relevant": ["…"]}`
          #|
          #|## Refusals
          #|
          #|`usage` for a verb it does not have.
        ),
        args=[
          verbs([("find", "Answers the glossaries and ADRs to read.")]),
          dir_arg,
          @help.Arg::option(
            "area",
            help="A path the work is in, to rank the contexts by.",
          ),
        ],
      ),
    ),
    (
      "vocab",
      @help.CommandHelp::new(
        "vocab",
        group=by_the_agent,
        text=(
          #|Lints a text against the banned synonyms of the design vocabulary and the repository's glossary, as the skills `codebase-design`, `improve-codebase-architecture`, `pr`, `perfect-docs`, `software-factory` and `wait-what` ask.
          #|
          #|`vocab check <file|-> [--text <text>] [--terms software-factory]…` reads the text and writes nothing. It flags each whole word that is an _Avoid_ word of the codebase-design glossary or its report's "Never substitute" line (component, service, unit, API, signature, boundary, layer, wrapper), of each `GLOSSARY.md` the repository has (`context find`), and of a skill's vocabulary `--terms` names; and each use of a glossary term cased other than as the glossary writes it, past its first letter. Fenced code is skipped.
          #|
          #|`{"hits": [{"line", "word", "canonical", "source", "kind": "synonym|casing"}], "banned": 14}`
          #|
          #|The hits are advisory: it never rewrites. With any hit it answers them with `found`, exit 8; say the canonical term where the hit means it.
          #|
          #|## Refusals
          #|
          #|`found` with the hits; `unreadable`; `usage` for an unknown `--terms`.
        ),
        args=[
          verbs([("check", "Answers the hits of a text.")]),
          @help.Arg::positional(
            "file",
            help="The text's file, or `-` for stdin.",
            required=false,
          ),
          dir_arg,
          @help.Arg::option("text", help="The text itself, in place of a file."),
          many(
            "terms",
            help="A skill's vocabulary to hold it to as well: `software-factory`.",
          ),
        ],
      ),
    ),
    (
      "glossary",
      @help.CommandHelp::new(
        "glossary",
        group=by_the_agent,
        text=(
          #|Writes and checks `GLOSSARY.md`, as the skill `domain-modeling` and its GLOSSARY-FORMAT.md say.
          #|
          #|- `glossary add --term <Term> --definition <text> [--avoid a,b] [--context <name>] [--write]` upserts the term under `## Language` of the right glossary (the context's under `GLOSSARY-MAP.md`, which `--context` names; else the root's) as `**Term**:`, its definition, and `_Avoid_: a, b`. A term already there is replaced in place. Other glossary terms the definition names are bolded. A missing glossary is created lazily: give `--title` (the context's name) and `--description`. It refuses `invalid` for a definition past two sentences and `conflict` for a term already there under another spelling or as another term's _Avoid_ word.
          #|- `glossary check [--file <path>]` holds every glossary (or one) to the format: one H1, a description, `## Language`, each `**Term**:` with a definition of one or two sentences, `_Avoid_` lines well formed, no term twice, each bolded reference a defined term, and each `GLOSSARY-MAP.md` link resolving. Each fault is `found`, exit 8.
          #|
          #|A write previews without `--write` and answers its `undo`.
        ),
        args=[
          verbs([
            ("add", "Upserts one term."),
            ("check", "Holds the glossaries to the format."),
          ]),
          dir_arg,
          @help.Arg::option("term", help="The term, as it should be written."),
          @help.Arg::option(
            "definition",
            help="What it IS, in one or two sentences.",
          ),
          @help.Arg::option(
            "avoid",
            help="The words to avoid for it, joined by commas.",
          ),
          @help.Arg::option(
            "context",
            help="The context it belongs to, in a multi-context repo.",
          ),
          @help.Arg::option(
            "title",
            help="The context's name, for a glossary created now.",
          ),
          @help.Arg::option(
            "description",
            help="What the context is, for a glossary created now.",
          ),
          @help.Arg::option("file", help="One glossary to check."),
          write_arg,
        ],
      ),
    ),
    (
      "record",
      @help.CommandHelp::new(
        "record",
        group=by_the_agent,
        text=(
          #|Writes numbered records: ADRs (domain-modeling's ADR-FORMAT.md), learning records and lessons (the skill `teach`).
          #|
          #|- `record new --kind adr|learning|lesson --slug <dash-case> [--title <title>] [--body <file>|-] [--in <dir>] [--write]` scans the directory (`docs/adr`, `learning-records` or `lessons` under `--dir`, or `--in`) for the highest `NNNN-` prefix, adds one, pads it to four digits, and creates `NNNN-<slug>.md` holding `# <title>` and the body (read from `--body`, stdin by default), or for a lesson `NNNN-<slug>.html` holding the body as given. The directory is made lazily. It refuses `invalid` for a slug not in dash-case and `conflict` for a slug already used. Answers the write and `path`, `number`.
          #|- `record supersede --old <NNNN> --by <NNNN> [--in <dir>] [--write]` sets the old learning record's frontmatter `Status: superseded by LR-NNNN`; it never deletes. It refuses `no_such_id` when either record is missing. ADRs are not superseded: ADR-FORMAT.md says to delete the old one.
          #|
          #|A write previews without `--write` and answers its `undo`.
        ),
        args=[
          verbs([
            ("new", "Creates the next numbered record."),
            ("supersede", "Marks a learning record superseded."),
          ]),
          dir_arg,
          @help.Arg::option("kind", help="`adr`, `learning` or `lesson`."),
          @help.Arg::option("slug", help="The record's dash-case slug."),
          @help.Arg::option(
            "title",
            help="Its H1: the decision, or what was learned.",
          ),
          @help.Arg::option(
            "body",
            help="A file holding its body, or `-` for stdin.",
            default="-",
          ),
          @help.Arg::option(
            "in",
            help="Its directory, in place of the kind's default.",
          ),
          @help.Arg::option("old", help="The number of the record superseded."),
          @help.Arg::option(
            "by",
            help="The number of the record that replaces it.",
          ),
          write_arg,
        ],
      ),
    ),
  ]
}
