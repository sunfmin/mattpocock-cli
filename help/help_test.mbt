///|
/// A tool of one command, as its fixture declares it.
priv struct Probe(@help.CommandHelp)

///|
impl @help.Command for Probe with fn help(self) {
  self.0
}

///|
/// The manual of a tool `probe` whose one request, `note`, takes `args`.
fn probe(args : Array[@help.Arg]) -> @help.Help[Probe] {
  let note = @help.CommandHelp::new(
    "note",
    group="Notes",
    text="Keeps a note.",
    args~,
    request=true,
  )
  @help.Help::new("probe", text="Keeps notes.", commands=[Probe(note)])
}

///|
/// The verbs of `note`, the help of `add` past one line.
fn verbs() -> @help.Arg {
  @help.Arg::positional("verb", help="What to do.", values=[
    (
      "add", "Keeps the text given as a new note, dated today, after every note kept before it.",
    ),
    ("drop", "Forgets a note."),
  ])
}

///|
/// The faults [@help.check] finds in the manual of `args`.
fn faults(args : Array[@help.Arg]) -> Array[String] {
  try {
    @help.check(probe(args))
    []
  } catch {
    @help.Faults(faults) => faults
  }
}

///|
test "a command's page prints a default, and none for an empty one" {
  let page = probe([
    @help.Arg::option("dir", help="Where.", default="notes"),
    @help.Arg::option("tag", help="Which.", default=""),
  ]).command_help("note")
  assert_true(page.contains("  - Default: `notes`\n"), msg=page)
  assert_false(page.contains("Default: ``"), msg=page)
}

///|
test "the fields a command's arguments declare are checked: a verb it lacks, a key twice for one verb" {
  let text = @help.Arg::option("text", help="Its text.", field=Text, verbs=[
    "add",
  ])
  // One key under two verbs is two fields.
  assert_eq(
    faults([
      verbs(),
      text,
      @help.Arg::option("id", help="Which.", field=Text, key="text", verbs=[
        "drop",
      ]),
    ]),
    [],
  )
  assert_eq(
    faults([
      verbs(),
      text,
      @help.Arg::option("body", help="Its body.", field=Text, key="text", verbs=[
        "add",
      ]),
    ]),
    ["`--body <body>` of `probe note`: a second field `text`"],
  )
  assert_eq(
    faults([
      verbs(),
      @help.Arg::option("id", help="Which.", field=Text, verbs=["burn"]),
    ]),
    ["`--id <id>` of `probe note`: no verb `burn`; its verbs are `add`, `drop`"],
  )
}

///|
test "the request's source declares a command's verbs, their help wrapped at 80 columns" {
  let source = probe([
    verbs(),
    @help.Arg::option("text", help="Its text.", field=Text, verbs=["add"]),
  ]).request_source(rewrite="probe source")
  let declared =
    #|pub(all) enum NoteVerb {
    #|  /// `note add`: Keeps the text given as a new note, dated today, after every
    #|  /// note kept before it.
    #|  Add(text~ : String)
    #|  /// `note drop`: Forgets a note.
    #|  Drop
    #|}
  assert_true(source.contains(declared), msg=source)
}

///|
/// A request of one field, read as a generated `FromJson` reads it.
priv struct Note(String)

///|
impl @json.FromJson for Note with fn from_json(json, path) {
  let fields = @help.Fields::new(json, path)
  ignore(fields.command())
  let text : String = fields.need("text")
  fields.end()
  Note(text)
}

///|
test "a request with a key it does not take is refused, the key named" {
  let Note(text) = @json.from_json({ "command": "note", "text": "milk" })
  assert_eq(text, "milk")
  let refused = try {
    let Note(text) = @json.from_json({
      "command": "note",
      "text": "milk",
      "txet": "x",
    })
    "taken: " + text
  } catch {
    @json.JsonDecodeError((_, why)) => why
  }
  assert_eq(refused, "the request has a key it does not take: `txet`")
}
