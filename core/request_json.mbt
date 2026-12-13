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
      {
        "command": "tickets",
        "verb": "plan",
        "file": ToJson::to_json(file),
        "feature": ToJson::to_json(feature),
        "dir": ToJson::to_json(dir),
        "label": ToJson::to_json(label),
      }
    Tickets(Write(file~, feature~, dir~, label~, dry_run~)) =>
      {
        "command": "tickets",
        "verb": "write",
        "file": ToJson::to_json(file),
        "feature": ToJson::to_json(feature),
        "dir": ToJson::to_json(dir),
        "label": ToJson::to_json(label),
        "dry_run": ToJson::to_json(dry_run),
      }
    Tickets(Remove(file~, feature~, dir~, label~, dry_run~)) =>
      {
        "command": "tickets",
        "verb": "remove",
        "file": ToJson::to_json(file),
        "feature": ToJson::to_json(feature),
        "dir": ToJson::to_json(dir),
        "label": ToJson::to_json(label),
        "dry_run": ToJson::to_json(dry_run),
      }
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
  }
}

///|
pub impl @json.FromJson for Request with fn from_json(json, path) {
  guard json is Object(o) && o.get("command") is Some(String(command)) else {
    raise path.error("a request is an object naming its `command`")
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
    ("tickets", "plan") =>
      Tickets(
        Plan(
          file=text("file"),
          feature=text("feature"),
          dir=text("dir"),
          label=text("label"),
        ),
      )
    ("tickets", "write") =>
      Tickets(
        Write(
          file=text("file"),
          feature=text("feature"),
          dir=text("dir"),
          label=text("label"),
          dry_run=flag("dry_run"),
        ),
      )
    ("tickets", "remove") =>
      Tickets(
        Remove(
          file=text("file"),
          feature=text("feature"),
          dir=text("dir"),
          label=text("label"),
          dry_run=flag("dry_run"),
        ),
      )
    ("review", "prepare") => Review(base=text("base"), dir=text("dir"))
    ("coverage", _) => Coverage
    ("upstream", "diff") => Upstream(checkout=text("checkout"), rev=text("rev"))
    _ => raise path.error("no command `\{command}` with verb `\{verb}`")
  }
}
