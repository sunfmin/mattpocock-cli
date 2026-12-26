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

///|
/// What `argv` asks of `probe`, whose `note` takes a verb, a text and tags:
/// the help it answers, the values it runs with, or the refusal.
fn asked(argv : Array[String], env~ : Map[String, String] = {}) -> String {
  let args = [
    verbs(),
    @help.Arg::option("text", help="Its text.", env="PROBE_TEXT"),
    @help.Arg::option("tag", help="Its tags.", repeatable=true),
  ]
  match probe(args).parse(argv, env~) {
    Answer(page) => "help: " + page.split("\n").next().unwrap_or("").to_owned()
    Run(_, matches) =>
      ["verb", "text", "tag"]
      .map(name => matches.values.get(name).unwrap_or([]).join("+"))
      .join(" | ")
    Refused(why) => "refused: " + why
  }
}

///|
test "arguments run their command, an option read from the environment when not given" {
  assert_eq(
    asked(["note", "add", "--text", "milk", "--tag", "a", "--tag", "b"], env={
      "PROBE_TEXT": "eggs",
    }),
    "add | milk | a+b",
  )
  assert_eq(
    asked(["note", "add"], env={ "PROBE_TEXT": "eggs" }),
    "add | eggs | ",
  )
}

///|
test "a refusal points at the help of the command named, the tool's when none is" {
  assert_eq(
    asked(["note", "burn"]),
    "refused: `<verb>` takes `add`, `drop`, not `burn`; run `probe note --help`",
  )
  let unknown = asked(["note", "add", "--txet", "x"])
  assert_true(unknown.has_prefix("refused: "), msg=unknown)
  assert_true(unknown.contains("--txet"), msg=unknown)
  assert_true(unknown.has_suffix("; run `probe note --help`"), msg=unknown)
  // A command's name after `--` names no command.
  let none = asked(["--", "note"])
  assert_true(none.has_suffix("run `probe --help`"), msg=none)
  let tool = probe([verbs()])
  assert_eq(tool.command_named(["--quiet", "note", "add"]), Some("note"))
  assert_eq(tool.command_named(["--quiet", "--", "note"]), None)
}

///|
test "--help answers the page of the command named, the index when none is" {
  let page = asked(["note", "add", "-h"])
  assert_true(page.has_prefix("help: "), msg=page)
  assert_true(page.contains("probe note"), msg=page)
  let index = asked(["--help"])
  assert_true(index.has_prefix("help: "), msg=index)
  assert_false(index.contains("note"), msg=index)
}

///|
/// The request `argv` asks of `probe`, whose `note` declares a field of each
/// type, as JSON; or why it cannot be one.
fn requested(argv : Array[String]) -> String raise {
  let tool = probe([
    verbs(),
    @help.Arg::option("text", help="Its text.", field=Text, verbs=["add"]),
    @help.Arg::option(
      "keep-days",
      help="Days kept.",
      field=Whole,
      default="30",
      verbs=["add"],
    ),
    @help.Arg::option("owner", help="Whose.", field=Optional(Text), verbs=[
      "add",
    ]),
    @help.Arg::option(
      "page",
      help="Its pages.",
      field=List(Whole),
      repeatable=true,
      verbs=["add"],
    ),
    @help.Arg::flag("dry-run", help="Writes nothing.", field=Switch),
  ])
  guard tool.parse(argv, env={}) is Run(note, args) else {
    fail("`\{argv.join(" ")}` runs nothing")
  }
  match tool.request(note, args) {
    Ok(json) => json.stringify()
    Err(why) => "refused: " + why
  }
}

///|
test "a request holds each field its verb takes, read as its type, one not given its default, null or empty" {
  assert_eq(
    requested([
      "note", "add", "--text", "milk", "--keep-days", "7", "--owner", "ann", "--page",
      "1", "--page", "2", "--dry-run",
    ]),
    (
      #|{"command":"note","verb":"add","text":"milk","keep_days":7,"owner":"ann","page":[1,2],"dry_run":true}
    ),
  )
  assert_eq(
    requested(["note", "add", "--text", "milk"]),
    (
      #|{"command":"note","verb":"add","text":"milk","keep_days":30,"owner":null,"page":[],"dry_run":false}
    ),
  )
  // A verb is asked for none of another's fields.
  assert_eq(
    requested(["note", "drop"]),
    (
      #|{"command":"note","verb":"drop","dry_run":false}
    ),
  )
}

///|
test "a request is refused for a field its verb needs and a whole number that is none, the argument named" {
  assert_eq(
    requested(["note", "add"]),
    "refused: `probe note add` takes `--text <text>`",
  )
  assert_eq(
    requested(["note", "add", "--text", "milk", "--page", "1", "--page", "two"]),
    "refused: `--page` is a whole number, not `two`",
  )
}

///|
/// The manual of a tool `probe` with a command that answers in words, one
/// that streams and one whose answer is for a program.
fn answering() -> @help.Help[Probe] {
  let command = (name, stream, json) => {
    Probe(
      @help.CommandHelp::new(
        name,
        group="Notes",
        text="Of notes.",
        stream~,
        json~,
      ),
    )
  }
  @help.Help::new("probe", text="Keeps notes.", commands=[
    command("note", false, false),
    command("watch", true, false),
    command("export", false, true),
  ])
}

///|
test "an answer is JSON where --json is given or the command always answers it, and the flag's help names those that do" {
  let tool = answering()
  assert_eq(
    [["note"], ["note", "--json"], ["watch"], ["export"]].map(argv => {
      tool.json(argv)
    }),
    [false, true, true, true],
  )
  let page = tool.command_help("note")
  assert_true(
    page.contains("These answer JSON with or without it: `watch`, `export`."),
    msg=page,
  )
}

///|
test "a --json declared by hand, by one command or by the tool, is refused" {
  let refused = [
    "`--json` of `probe` is declared by hand: it is the help library's shared flag, so remove the declaration and read it with `Help::json`",
  ]
  let own = @help.Arg::flag("json", help="Its own.")
  assert_eq(faults([own]), refused)
  let tool : @help.Help[Probe] = @help.Help::new(
    "probe",
    text="Keeps notes.",
    args=[own],
    commands=[],
  )
  let why = try {
    @help.check(tool)
    []
  } catch {
    @help.Faults(why) => why
  }
  assert_eq(why, refused)
}

///|
test "the whole manual lists a shared argument once, a command's own page lists it too, its usage asking for no command" {
  let tool = answering()
  let manual = tool.manual()
  assert_eq(manual.split("- `--json`").count(), 2, msg=manual)
  let page = tool.command_help("note")
  assert_eq(page.split("- `--json`").count(), 2, msg=page)
  assert_true(page.contains("probe note [OPTIONS]\n"), msg=page)
}

///|
test "a text's empty line stays empty in words, its other lines indented under their key" {
  assert_eq(@help.words({ "note": "milk\n\neggs" }), "note:\n  milk\n\n  eggs")
}
