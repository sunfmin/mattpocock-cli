///|
/// A command that does one step the skills name, as data: its name, its
/// verb, and each argument given, by the name its `--help` gives it. Every
/// command but `doctor`, `grill`, the first verbs of `tickets` and `review`,
/// `coverage` and `upstream` is one.
#derive(Eq, Debug)
pub(all) struct Op {
  command : String
  verb : String
  /// Each argument given: an option's or a positional's values, a flag's
  /// `["true"]`.
  given : FixedArray[(String, FixedArray[String])]
}

///|
/// The values `name` was given; none when it was not.
pub fn Op::values(self : Op, name : String) -> Array[String] {
  for pair in self.given {
    if pair.0 == name {
      return pair.1.iter().collect()
    }
  }
  []
}

///|
/// The one value `name` was given; empty when it was given none.
pub fn Op::value(self : Op, name : String) -> String {
  match self.values(name) {
    [value, ..] => value
    _ => ""
  }
}

///|
/// Whether the flag `name` was given.
pub fn Op::flag(self : Op, name : String) -> Bool {
  self.values(name) == ["true"]
}

///|
/// The command and verb as the manual writes them: `setup check`.
pub fn Op::name(self : Op) -> String {
  if self.verb == "" {
    self.command
  } else {
    "\{self.command} \{self.verb}"
  }
}

///|
/// Why a pure step refused: every fault at once.
pub(all) suberror Refuse {
  Refuse(FixedArray[Fault])
  /// An answer that still refuses: what was found, and why it fails.
  Report(Json, FixedArray[Fault])
}

///|
/// Answers `json` and refuses with `faults` when there are any: a check's
/// findings.
pub fn report(json : Json, faults : Array[Fault]) -> Json raise Refuse {
  if faults.is_empty() {
    json
  } else {
    raise Report(json, FixedArray::from_array(faults))
  }
}

///|
/// Refuses for one fault.
pub fn[T] refuse(
  code : Refusal,
  message : String,
  fix : String,
) -> T raise Refuse {
  raise Refuse([{ code, message, fix, }])
}

///|
/// The value of `name`, refused `usage` when it was not given.
pub fn Op::need(self : Op, name : String, what : String) -> String raise Refuse {
  let value = self.value(name)
  if value == "" {
    refuse(
      Usage,
      "`\{self.name()}` takes `--\{name} <\{what}>`",
      "run `\{binary} \{self.command} --help`, then give `--\{name}`",
    )
  }
  value
}

///|
/// The value of `name`, one of `choices`, or `default` when it was not
/// given; refused `usage` otherwise.
pub fn Op::choice(
  self : Op,
  name : String,
  choices : Array[String],
  default~ : String = "",
) -> String raise Refuse {
  let value = self.value(name)
  if value == "" && default != "" {
    return default
  }
  if !choices.contains(value) {
    refuse(
      Usage,
      "`\{self.name()}` takes `--\{name}` as one of \{choices.map(c => "`" + c + "`").join(", ")}, not `\{value}`",
      "give `--\{name}` one of those",
    )
  }
  value
}

///|
/// The value of `name` as a count of at least `least`, `default` when not
/// given.
pub fn Op::count(
  self : Op,
  name : String,
  default~ : Int32,
  least~ : Int32 = 1,
) -> Int32 raise Refuse {
  let value = self.value(name)
  if value == "" {
    return default
  }
  let n = @string.parse_int(value) catch {
    _ =>
      refuse(
        Usage,
        "`--\{name}` is `\{value}`, not a whole number",
        "give `--\{name}` a whole number",
      )
  }
  if n < least {
    refuse(
      Usage,
      "`--\{name}` is \{n}, less than \{least}",
      "give `--\{name}` \{least} or more",
    )
  }
  n
}

///|
/// The request as JSON: `{"command", "verb", "args": {name: [values]}}`.
pub impl ToJson for Op with fn to_json(self) {
  let args : Map[String, Json] = Map([])
  for pair in self.given {
    args[pair.0] = Json::array(pair.1.iter().map(Json::string).collect())
  }
  {
    "command": Json::string(self.command),
    "verb": Json::string(self.verb),
    "args": Json::object(args),
  }
}

///|
/// The op `object` writes, as `Op::to_json` writes it.
pub fn Op::from_object(
  object : Map[String, Json],
  path : @json.DecodeContext,
) -> Op raise @json.JsonDecodeError {
  guard object.get("command") is Some(String(command)) &&
    object.get("verb") is Some(String(verb)) &&
    object.get("args") is Some(Object(args)) else {
    raise path.error("an op is `{\"command\", \"verb\", \"args\"}`")
  }
  let given = []
  for name, values in args {
    guard values is Array(values) else {
      raise path.error("`args.\{name}` is a list of strings")
    }
    let texts = []
    for v in values {
      guard v is String(text) else {
        raise path.error("`args.\{name}` is a list of strings")
      }
      texts.push(text)
    }
    given.push((name, FixedArray::from_array(texts)))
  }
  { command, verb, given: FixedArray::from_array(given), }
}

///|
/// Whether `name` is kebab-case: lowercase letters and digits, single `-`
/// between them.
pub fn is_kebab(name : String) -> Bool {
  is_slug(name)
}

///|
/// The lines of `text`, without their line ends.
pub fn text_lines(text : String) -> Array[String] {
  let lines = text.split("\n").map(l => l.to_owned()).collect()
  if lines.last() == Some("") {
    lines.pop() |> ignore
  }
  lines
}

///|
/// A JSON list of strings.
pub fn json_texts(items : Array[String]) -> Json {
  Json::array(items.map(Json::string))
}

///|
/// The refusal of a command or verb no section answers.
pub fn[T] Op::unknown(self : Op) -> T raise Refuse {
  refuse(
    Usage,
    "no command `\{self.name()}`",
    "run `\{binary} \{self.command} --help`, then a verb it has",
  )
}
