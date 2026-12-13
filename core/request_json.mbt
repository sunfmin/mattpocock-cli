///|
/// `{"command": "grill", "verb": "settle", …}`: the command's name in snake
/// case under `command`, a verb under `verb`, its fields beside them.
pub impl ToJson for Request with fn to_json(self) {
  match self {
    Doctor => { "command": "doctor" }
    Grill(Next(file~)) =>
      { "command": "grill", "verb": "next", "file": ToJson::to_json(file) }
    Grill(Settle(file~, id~, answer~, dry_run~)) =>
      {
        "command": "grill",
        "verb": "settle",
        "file": ToJson::to_json(file),
        "id": ToJson::to_json(id),
        "answer": ToJson::to_json(answer),
        "dry_run": ToJson::to_json(dry_run),
      }
    Grill(Reopen(file~, id~, dry_run~)) =>
      {
        "command": "grill",
        "verb": "reopen",
        "file": ToJson::to_json(file),
        "id": ToJson::to_json(id),
        "dry_run": ToJson::to_json(dry_run),
      }
    Tickets(Ready(file~)) =>
      { "command": "tickets", "verb": "ready", "file": ToJson::to_json(file) }
    Tickets(Plan(file~, feature~, dir~, label~)) =>
      planned("plan", file, feature, dir, label, None)
    Tickets(Write(file~, feature~, dir~, label~, dry_run~)) =>
      planned("write", file, feature, dir, label, Some(dry_run))
    Tickets(Remove(file~, feature~, dir~, label~, dry_run~)) =>
      planned("remove", file, feature, dir, label, Some(dry_run))
    Review(base~, dir~) =>
      {
        "command": "review",
        "verb": "prepare",
        "base": ToJson::to_json(base),
        "dir": ToJson::to_json(dir),
      }
    Coverage => { "command": "coverage" }
    Upstream(checkout~, rev~) =>
      {
        "command": "upstream",
        "verb": "diff",
        "checkout": ToJson::to_json(checkout),
        "rev": ToJson::to_json(rev),
      }
    Op(op) => ToJson::to_json(op)
  }
}

///|
pub impl @json.FromJson for Request with fn from_json(json, path) {
  guard json is Object(o) && o.get("command") is Some(String(command)) else {
    raise path.error("a request is an object naming its `command`")
  }
  if o.get("args") is Some(_) {
    return Op(Op::from_object(o, path))
  }
  fn text(key : String) -> String raise @json.JsonDecodeError {
    guard o.get(key) is Some(String(value)) else {
      raise path.error("`\{command}` takes `\{key}`, a string")
    }
    value
  }

  fn flag(key : String) -> Bool raise @json.JsonDecodeError {
    match o.get(key) {
      Some(True) => true
      Some(False) | None => false
      _ => raise path.error("`\{key}` is true or false")
    }
  }

  let verb = match o.get("verb") {
    Some(String(verb)) => verb
    _ => ""
  }
  match (command, verb) {
    ("doctor", _) => Doctor
    ("grill", "next") => Grill(Next(file=text("file")))
    ("grill", "settle") =>
      Grill(
        Settle(
          file=text("file"),
          id=text("id"),
          answer=text("answer"),
          dry_run=flag("dry_run"),
        ),
      )
    ("grill", "reopen") =>
      Grill(Reopen(file=text("file"), id=text("id"), dry_run=flag("dry_run")))
    ("tickets", "ready") => Tickets(Ready(file=text("file")))
    ("tickets", "plan" | "write" | "remove") => {
      let (file, feature, dir, label) = (
        text("file"),
        text("feature"),
        text("dir"),
        text("label"),
      )
      match verb {
        "plan" => Tickets(Plan(file~, feature~, dir~, label~))
        "write" =>
          Tickets(Write(file~, feature~, dir~, label~, dry_run=flag("dry_run")))
        _ =>
          Tickets(
            Remove(file~, feature~, dir~, label~, dry_run=flag("dry_run")),
          )
      }
    }
    ("review", "prepare") => Review(base=text("base"), dir=text("dir"))
    ("coverage", _) => Coverage
    ("upstream", "diff") => Upstream(checkout=text("checkout"), rev=text("rev"))
    _ => raise path.error("no command `\{command}` with verb `\{verb}`")
  }
}

///|
/// A `tickets` verb that plans files: the fields `plan`, `write` and
/// `remove` share, and `dry_run` for a write.
fn planned(
  verb : String,
  file : String,
  feature : String,
  dir : String,
  label : String,
  dry_run : Bool?,
) -> Json {
  let object : Map[String, Json] = {
    "command": "tickets",
    "verb": Json::string(verb),
    "file": Json::string(file),
    "feature": Json::string(feature),
    "dir": Json::string(dir),
    "label": Json::string(label),
  }
  if dry_run is Some(dry_run) {
    object["dry_run"] = Json::boolean(dry_run)
  }
  Json::object(object)
}
