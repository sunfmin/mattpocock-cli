///|
/// A command, as data: what the binary parsed.
#derive(Eq, Debug)
pub(all) enum Request {
  /// `mattpocock-cli doctor`.
  Doctor
  /// `mattpocock-cli grill <verb>`: a design tree.
  Grill(GrillVerb)
  /// `mattpocock-cli tickets <verb>`: a ticket list.
  Tickets(TicketsVerb)
  /// `mattpocock-cli review prepare`.
  Review(base~ : String, dir~ : String)
  /// `mattpocock-cli coverage`.
  Coverage
  /// `mattpocock-cli upstream diff`.
  Upstream(checkout~ : String, rev~ : String)
  /// Any other command: a step the skills name.
  Op(Op)
}

///|
/// What `grill` does with a design tree.
#derive(Eq, Debug)
pub(all) enum GrillVerb {
  Next(file~ : String)
  Settle(file~ : String, id~ : String, answer~ : String, dry_run~ : Bool)
  Reopen(file~ : String, id~ : String, dry_run~ : Bool)
}

///|
/// What `tickets` does with a ticket list.
#derive(Eq, Debug)
pub(all) enum TicketsVerb {
  Ready(file~ : String)
  Plan(file~ : String, feature~ : String, dir~ : String, label~ : String)
  Write(
    file~ : String,
    feature~ : String,
    dir~ : String,
    label~ : String,
    dry_run~ : Bool,
  )
  Remove(
    file~ : String,
    feature~ : String,
    dir~ : String,
    label~ : String,
    dry_run~ : Bool,
  )
}

///|
/// What `grill settle` and `grill reopen` answer.
#derive(Eq, Debug)
pub(all) struct Settled {
  file : String
  id : String
  /// The decision's answer now: `None` when open.
  answer : String?
  changed : Bool
  dry_run : Bool
  /// The lines that put the file back, when it changed.
  undo : FixedArray[String]?
  /// The frontier's ids after the write.
  frontier : FixedArray[String]
}

///|
/// One file of a ticket plan, and how it stands on disk.
#derive(Eq, Debug)
pub(all) struct PlanFile {
  file : Planned
  /// `new` when missing, `same` when it holds this text, `differs` when it
  /// holds another.
  state : String
}

///|
/// What `tickets plan` answers.
#derive(Eq, Debug)
pub(all) struct PlanAnswer {
  feature : String
  dir : String
  files : FixedArray[PlanFile]
  next : String
}

///|
/// What `tickets write` and `tickets remove` answer.
#derive(Eq, Debug)
pub(all) struct Wrote {
  dry_run : Bool
  changed : Bool
  /// The files written or removed (or that would be, on a dry run).
  paths : FixedArray[String]
  undo : FixedArray[String]?
}

///|
/// What a command answers: the one JSON object it prints. Its lists are
/// `FixedArray`s: `moon prove` 0.1.20261207 cannot read an `Array` in an
/// enum's payload.
#derive(Eq, Debug)
pub(all) enum Answer {
  /// `doctor`'s answer: each finding with its fix.
  Doctor(findings~ : FixedArray[Finding])
  /// A refusal, naming every fault at once.
  Refused(error~ : String, faults~ : FixedArray[Fault])
  Frontier(Frontier)
  Settled(Settled)
  Board(Board)
  Plan(PlanAnswer)
  Wrote(Wrote)
  Review(Review)
  Coverage(@inventory.Coverage)
  Diff(Diff)
  /// An op's answer, its fields as JSON text (`moon prove` cannot read a
  /// `Json` in an enum's payload); with faults, a refusal that still answers
  /// what it found, exiting with the first fault's code.
  Data(json~ : String, faults~ : FixedArray[Fault])
}

///|
/// The answer when the arguments did not parse: `message` says why.
pub fn Answer::usage(message : String) -> Answer {
  Answer::refuse(
    Usage,
    message,
    "run `\{binary} --help`, then the command with what it takes",
  )
}

///|
/// The answer refusing for `code`: `message` says what happened, `fix` what
/// to do.
pub fn Answer::refuse(code : Refusal, message : String, fix : String) -> Answer {
  Refused(error=message, faults=[{ code, message, fix, }])
}

///|
/// The answer refusing for every fault in `faults`, the first one's summary
/// its error.
pub fn Answer::faults(faults : FixedArray[Fault]) -> Answer {
  let error = if faults.length() == 1 {
    faults[0].message
  } else if faults.length() > 1 {
    "\{faults[0].message}, and \{faults.length() - 1} more"
  } else {
    "refused"
  }
  Refused(error~, faults~)
}

///|
/// The exit code: derived here, from the first fault's refusal.
pub fn Answer::exit_code(
  self : Answer,
) -> ExitCode where {
  proof_ensure: result => 0 <= result.code && result.code <= 125,
} {
  match self {
    Refused(faults~, ..) =>
      if faults.length() > 0 {
        faults[0].code.exit_code()
      } else {
        ExitCode::new(1)
      }
    Data(faults~, ..) =>
      if faults.length() > 0 {
        faults[0].code.exit_code()
      } else {
        ExitCode::new(0)
      }
    Coverage(coverage) =>
      if coverage.gaps.length() > 0 {
        let gap : Refusal = CoverageGap
        gap.exit_code()
      } else {
        ExitCode::new(0)
      }
    _ => ExitCode::new(0)
  }
}

///|
/// `word` as one shell word: as it is when it needs no quoting, else in
/// single quotes.
pub fn shell_word(word : String) -> String {
  let plain = word != "" &&
    word
    .iter()
    .all(c => {
      (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      "-_./=:@+,".contains_char(c)
    })
  if plain {
    word
  } else {
    "'" + word.replace_all(old="'", new="'\\''") + "'"
  }
}

///|
/// The command line running `binary` with `words`, each quoted for a shell.
pub fn command_line(words : Array[String]) -> String {
  ([binary] + words.map(shell_word)).join(" ")
}

///|
/// An op's answer: `json`, refused with `faults` when there are any.
pub fn Answer::data(json : Json, faults~ : Array[Fault] = []) -> Answer {
  Data(json=json.stringify(), faults=FixedArray::from_array(faults))
}
