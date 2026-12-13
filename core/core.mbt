///|
/// The binary's name, as its messages write it.
pub let binary : String = "mattpocock-cli"

///|
/// What `doctor` found, and the line that fixes it.
#derive(Eq, Debug)
pub(all) struct Finding {
  finding : String
  fix : String
}

///|
/// Why `mattpocock-cli` refused a command.
#derive(Eq, Debug)
pub(all) enum Refusal {
  /// The arguments do not parse.
  Usage
  /// The input is not JSON, or not shaped as its kind says.
  BadInput
  /// The input names a kind the command does not read.
  UnknownKind
  /// The input names a version of its kind this build does not read.
  UnknownVersion
  /// The input holds a field its kind does not have.
  UnknownField
  /// An item has no id.
  NoId
  /// Two items share an id.
  DuplicateId
  /// An item waits on an id no item has.
  MissingDependency
  /// An item waits on itself.
  SelfDependency
  /// Items wait on each other in a ring.
  Cycle
  /// The id names no item.
  NoSuchId
  /// The decision waits on decisions still open.
  NotReady
  /// Settled decisions depend on the one to reopen.
  SettledDependants
  /// A ticket lacks what its file needs.
  Unwritten
  /// The feature is not a slug.
  BadFeature
  /// A write needs the input as a file, not stdin.
  NeedsFile
  /// A file cannot be read.
  Unreadable
  /// A file the write would make is there with other text.
  WouldOverwrite
  /// A file to remove was edited since it was written.
  EditedSince
  /// `git` is not on `PATH`.
  NoGit
  /// The directory is not in a git repository.
  NotARepo
  /// The fixed point does not resolve to a commit.
  BadRef
  /// There is nothing to review since the fixed point.
  EmptyChange
  /// The inventory does not cover the pinned upstream whole.
  CoverageGap
  /// The repository lacks the configuration the command reads.
  NotConfigured
  /// A value breaks a rule the skill sets for it.
  Invalid
  /// What the command would do clashes with what is there.
  Conflict
  /// A program the command runs is not on `PATH`.
  NoProgram
  /// A program the command runs failed.
  ProgramFailed
  /// A check found what it looks for.
  Found
}

///|
/// Every refusal, in the order the manual lists them.
pub fn Refusal::all() -> Array[Refusal] {
  [
    Usage,
    BadInput,
    UnknownKind,
    UnknownVersion,
    UnknownField,
    NoId,
    DuplicateId,
    MissingDependency,
    SelfDependency,
    Cycle,
    NoSuchId,
    NotReady,
    SettledDependants,
    Unwritten,
    BadFeature,
    NeedsFile,
    Unreadable,
    WouldOverwrite,
    EditedSince,
    NoGit,
    NotARepo,
    BadRef,
    EmptyChange,
    CoverageGap,
    NotConfigured,
    Invalid,
    Conflict,
    NoProgram,
    ProgramFailed,
    Found,
  ]
}

///|
/// Each refusal's code, as the tool prints it, and its help: the one table of
/// both.
fn Refusal::entry(self : Refusal) -> (String, String) {
  match self {
    Usage =>
      (
        "usage", "The arguments do not parse: the message names what is wrong, and the command's `--help` says what it takes.",
      )
    BadInput =>
      (
        "bad_input", "The input is not JSON, or a field is not of its type: the message names the field. Exit 3.",
      )
    UnknownKind =>
      (
        "unknown_kind", "The input's `kind` is not the one the command reads, such as `mattpocock-cli.tree` for `grill`: the fix names it. Exit 3.",
      )
    UnknownVersion =>
      (
        "unknown_version", "The input's `version` is not one this build reads: write it as the command's `--help` shows. Exit 3.",
      )
    UnknownField =>
      (
        "unknown_field", "The input holds a field its kind does not have; nothing unknown is ignored. Exit 3.",
      )
    NoId => ("no_id", "An item has an empty `id`. Exit 4.")
    DuplicateId =>
      (
        "duplicate_id", "Two items share an `id`: each item's id is its own. Exit 4.",
      )
    MissingDependency =>
      (
        "missing_dependency", "An item waits on an id no item has: add that item or drop the dependency. Exit 4.",
      )
    SelfDependency => ("self_dependency", "An item waits on itself. Exit 4.")
    Cycle =>
      (
        "cycle", "Items wait on each other in a ring, so none of them can ever start: the message names the ring; drop one of its dependencies. Exit 4.",
      )
    NoSuchId => ("no_such_id", "The `--id` names no item of the input. Exit 5.")
    NotReady =>
      (
        "not_ready", "The decision waits on decisions still open, so it is not on the frontier: settle those first, or fix its `depends_on`. Exit 5.",
      )
    SettledDependants =>
      (
        "settled_dependants", "Settled decisions depend on the one to reopen: reopen them first, so no settled decision rests on an open one. Exit 5.",
      )
    Unwritten =>
      (
        "unwritten", "A ticket lacks `what` or `acceptance`, which its file needs: the agent writes them. Exit 5.",
      )
    BadFeature =>
      (
        "bad_feature", "`--feature` is not a slug: lowercase letters, digits and single `-` between them. Exit 2.",
      )
    NeedsFile =>
      (
        "needs_file", "A write reads its input from a file, not `-`, so its `undo` can read it again. Exit 2.",
      )
    Unreadable =>
      (
        "unreadable", "A file cannot be read: the message names it and why. Exit 6.",
      )
    WouldOverwrite =>
      (
        "would_overwrite", "A file the write would make is already there with other text; nothing was written. Move it, or plan under another feature. Exit 6.",
      )
    EditedSince =>
      (
        "edited_since", "A file to remove no longer holds the text written there: it was edited, so it is not removed; nothing was removed. Exit 6.",
      )
    NoGit =>
      (
        "no_git", "`git` is not on `PATH`; the command reads the repository through it. Exit 7.",
      )
    NotARepo =>
      ("not_a_repo", "The directory is not inside a git repository. Exit 7.")
    BadRef =>
      (
        "bad_ref", "The fixed point does not resolve to a commit (`git rev-parse` refused it): ask for one that does. Exit 7.",
      )
    EmptyChange =>
      (
        "empty_change", "Nothing changed since the fixed point: no diff against its merge base and no untracked file, so there is nothing to review. Exit 7.",
      )
    CoverageGap =>
      (
        "coverage_gap", "The inventory does not cover the pinned upstream whole: a skill missing, twice, stale, dangling, a step still planned, or a command untested. Each fault names it. Exit 9.",
      )
    NotConfigured =>
      (
        "not_configured", "The repository lacks the configuration the command reads, such as `docs/agents/issue-tracker.md`: run the skill `setup-matt-pocock-skills` (`mattpocock-cli setup write`). Exit 5.",
      )
    Invalid =>
      (
        "invalid", "A value breaks a rule the skill sets for it, such as a name that is not kebab-case or a definition longer than two sentences: the message names the rule. Exit 3.",
      )
    Conflict =>
      (
        "conflict", "What the command would do clashes with what is there, such as a branch or a record that already exists, or a ticket already claimed: nothing was changed. Exit 5.",
      )
    NoProgram =>
      (
        "no_program", "A program the command runs is not on `PATH`, such as `gh`, `glab`, `jq` or `shellcheck`: the message names it; `mattpocock-cli doctor` lists which commands need which. Exit 7.",
      )
    ProgramFailed =>
      (
        "program_failed", "A program the command runs exited non-zero: the message holds what it printed. Exit 7.",
      )
    Found =>
      (
        "found", "A check found what it looks for, such as a leftover debug log or a broken link: the answer lists each, and the agent decides. Exit 8.",
      )
  }
}

///|
pub impl @help.Table for Refusal with fn code(self) {
  self.entry().0
}

///|
pub impl @help.Table for Refusal with fn help(self) {
  self.entry().1
}

///|
/// One reason a command was refused: its code, what happened, its fix.
#derive(Eq, Debug)
pub(all) struct Fault {
  code : Refusal
  message : String
  fix : String
}

///|
/// An exit code: 0 for an answer, 1 to 125 for a refusal, so it never reads
/// as a signal or a shell's own code. Its one constructor checks the bound.
#derive(Eq, Debug)
pub struct ExitCode {
  code : Int32
}

///|
/// The only way to make an exit code: `moon prove` refuses one past 125.
pub fn ExitCode::new(
  code : Int32,
) -> ExitCode where {
  proof_require: 0 <= code && code <= 125,
} {
  { code, }
}

///|
/// The code, for the process to exit with.
pub fn ExitCode::get(self : ExitCode) -> Int32 {
  self.code
}

///|
/// The exit code a command refused for this reason exits with.
pub fn Refusal::exit_code(
  self : Refusal,
) -> ExitCode where {
  proof_ensure: result => 2 <= result.code && result.code <= 9,
} {
  match self {
    Usage | BadFeature | NeedsFile => ExitCode::new(2)
    BadInput | UnknownKind | UnknownVersion | UnknownField => ExitCode::new(3)
    NoId | DuplicateId | MissingDependency | SelfDependency | Cycle =>
      ExitCode::new(4)
    NoSuchId | NotReady | SettledDependants | Unwritten => ExitCode::new(5)
    Unreadable | WouldOverwrite | EditedSince => ExitCode::new(6)
    NoGit | NotARepo | BadRef | EmptyChange | NoProgram | ProgramFailed =>
      ExitCode::new(7)
    NotConfigured | Conflict => ExitCode::new(5)
    Invalid => ExitCode::new(3)
    Found => ExitCode::new(8)
    CoverageGap => ExitCode::new(9)
  }
}
