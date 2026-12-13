///|
fn item(
  id : String,
  waits_on~ : FixedArray[String] = [],
  closed~ : Bool = false,
  held~ : Bool = false,
) -> @graph.Item {
  { id, waits_on, closed, held, }
}

///|
fn check(items : Array[@graph.Item]) -> @graph.Graph raise {
  match @graph.Graph::check(items) {
    Ok(graph) => graph
    Err(faults) => fail("refused: \{faults.length()} faults")
  }
}

///|
fn faults(items : Array[@graph.Item]) -> Array[@graph.Fault] {
  match @graph.Graph::check(items) {
    Ok(_) => []
    Err(faults) => faults
  }
}

///|
fn standing(graph : @graph.Graph) -> Array[(String, @graph.Standing)] {
  graph.standings().map(pair => (pair.0.id, pair.1))
}

///|
test "the frontier is every open item whose prerequisites are closed, in input order" {
  let graph = check([
    item("db", waits_on=["auth"]),
    item("auth"),
    item("ui", waits_on=["db", "auth"]),
    item("names"),
  ])
  assert_eq(standing(graph), [
    ("db", Waiting(on=["auth"])),
    ("auth", Ready),
    ("ui", Waiting(on=["db", "auth"])),
    ("names", Ready),
  ])
}

///|
test "closing an item pushes the frontier outward, parallel branches together" {
  let graph = check([
    item("root", closed=true),
    item("left", waits_on=["root"]),
    item("right", waits_on=["root"]),
    item("join", waits_on=["left", "right"]),
  ])
  assert_eq(standing(graph), [
    ("root", Closed),
    ("left", Ready),
    ("right", Ready),
    ("join", Waiting(on=["left", "right"])),
  ])
}

///|
test "a held item is off the frontier, and its dependants still wait on it" {
  let graph = check([item("a", held=true), item("b", waits_on=["a"])])
  assert_eq(standing(graph), [("a", Held), ("b", Waiting(on=["a"]))])
}

///|
test "all closed: nothing is ready and nothing waits" {
  let graph = check([
    item("a", closed=true),
    item("b", waits_on=["a"], closed=true),
  ])
  assert_eq(standing(graph), [("a", Closed), ("b", Closed)])
}

///|
test "missing, duplicate, empty and self ids are all named at once" {
  assert_eq(
    faults([
      item("a", waits_on=["x"]),
      item("a"),
      item(""),
      item("b", waits_on=["b"]),
    ]),
    [
      Duplicate(id="a"),
      NoId(at=2),
      Missing(id="a", waits_on="x"),
      OnItself(id="b"),
    ],
  )
}

///|
test "a cycle is refused, named once from its earliest item" {
  assert_eq(
    faults([
      item("free"),
      item("b", waits_on=["c"]),
      item("c", waits_on=["d"]),
      item("d", waits_on=["b"]),
    ]),
    [Cycle(ids=["b", "c", "d"])],
  )
}

///|
test "the order puts blockers first and otherwise keeps input order" {
  let graph = check([
    item("ui", waits_on=["api"]),
    item("docs"),
    item("api", waits_on=["schema"]),
    item("schema"),
  ])
  assert_eq(graph.order().map(i => i.id), ["docs", "schema", "api", "ui"])
}

///|
test "a repeated dependency counts once" {
  let graph = check([item("a"), item("b", waits_on=["a", "a"])])
  assert_eq(standing(graph), [("a", Ready), ("b", Waiting(on=["a"]))])
  assert_eq(graph.order().map(i => i.id), ["a", "b"])
}
