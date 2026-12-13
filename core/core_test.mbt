///|
/// `value` written as JSON, then read back.
fn[T : ToJson + @json.FromJson] round_trip(value : T) -> T raise {
  @json.from_json(@json.parse(ToJson::to_json(value).stringify()))
}

///|
test "a request is its command under `command`" {
  let doctor = @core.Request::Doctor
  assert_eq(ToJson::to_json(doctor).stringify(), "{\"command\":\"doctor\"}")
  assert_eq(round_trip(doctor), doctor)
}

///|
test "an answer is its fields alone, and reads back" {
  let found = @core.Answer::Doctor(findings=[{ finding: "f", fix: "x", }])
  assert_eq(
    ToJson::to_json(found).stringify(),
    "{\"findings\":[{\"finding\":\"f\",\"fix\":\"x\"}]}",
  )
  assert_eq(round_trip(found), found)
  let refused = @core.Answer::usage("no command `x`")
  assert_eq(
    ToJson::to_json(refused).stringify(),
    "{\"error\":\"no command `x`\",\"faults\":[{\"code\":\"usage\",\"message\":\"no command `x`\",\"fix\":\"run `mattpocock-cli --help`, then the command with what it takes\"}]}",
  )
  assert_eq(round_trip(refused), refused)
}

///|
test "a refusal exits with its code, an answer 0" {
  assert_eq(@core.Answer::usage("x").exit_code().get(), 2)
  assert_eq(@core.Answer::Doctor(findings=[]).exit_code().get(), 0)
}

///|
/// A variant with an optional field, its JSON written as `Request` and
/// `Answer` write theirs: by `@core.optional_json` and
/// `@core.optional_from`.
#derive(Eq, Debug)
enum Shape {
  Add(text~ : String, id~ : Int32?)
}

///|
impl ToJson for Shape with fn to_json(self) {
  match self {
    Add(text~, id~) =>
      { "text": ToJson::to_json(text), "id": @core.optional_json(id) }
  }
}

///|
impl @json.FromJson for Shape with fn from_json(json, path) {
  guard json is Object(object) && object.get("text") is Some(String(text)) else {
    raise path.error("an add is `{\"text\", \"id\"}`")
  }
  Add(text~, id=@core.optional_from(object.get("id"), path))
}

///|
test "an optional field is its value or null, never MoonBit's array" {
  let set = Shape::Add(text="t", id=Some(4))
  assert_eq(ToJson::to_json(set).stringify(), "{\"text\":\"t\",\"id\":4}")
  assert_eq(round_trip(set), set)
  let unset = Shape::Add(text="t", id=None)
  assert_eq(ToJson::to_json(unset).stringify(), "{\"text\":\"t\",\"id\":null}")
  assert_eq(round_trip(unset), unset)
}

///|
test "every request reads back as written" {
  let requests : Array[@core.Request] = [
    Doctor,
    Coverage,
    Grill(Next(file="t.json")),
    Grill(Settle(file="t.json", id="a", answer="yes", dry_run=true)),
    Grill(Reopen(file="t.json", id="a", dry_run=false)),
    Tickets(Ready(file="-")),
    Tickets(Plan(file="t.json", feature="f", dir=".", label="ready-for-agent")),
    Tickets(Write(file="t.json", feature="f", dir=".", label="l", dry_run=true)),
    Tickets(
      Remove(file="t.json", feature="f", dir=".", label="l", dry_run=false),
    ),
    Review(base="main", dir="."),
    Upstream(checkout=".", rev="HEAD"),
    Op({
      command: "setup",
      verb: "check",
      given: [("need", ["tracker", "labels"]), ("write", ["true"])],
    }),
  ]
  for request in requests {
    assert_eq(round_trip(request), request)
  }
  assert_eq(
    ToJson::to_json(@core.Request::Grill(Next(file="t.json"))).stringify(),
    "{\"command\":\"grill\",\"verb\":\"next\",\"file\":\"t.json\"}",
  )
}

///|
test "a shell word is quoted only when it must be" {
  assert_eq(@core.shell_word("plain/path-1.json"), "plain/path-1.json")
  assert_eq(@core.shell_word("it's"), "'it'\\''s'")
  assert_eq(@core.shell_word(""), "''")
}

///|
test "issue references are a # or ! then digits, at a word's start, once each" {
  assert_eq(@core.issue_refs("Closes #45, see !67 and #45; not a#1 or #x"), [
    "#45", "!67",
  ])
}

///|
test "a ticket's file slug keeps letters and digits, one dash between" {
  assert_eq(@core.slug("Store carts!  (v2)"), "store-carts-v2")
  assert_eq(@core.slug("???"), "ticket")
}
