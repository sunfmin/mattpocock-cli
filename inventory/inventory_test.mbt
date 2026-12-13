///|
/// The audit as the binary holds it, each entry `(name, digest, steps)`.
fn entries() -> Array[(String, String, FixedArray[@inventory.Step])] {
  @inventory.skills().map(s => {
    (s.name, s.digest, @inventory.audit_of(s.name).unwrap())
  })
}

///|
let commands : Array[String] = ["grill next", "help"]

///|
let tests : Array[String] = [
  "grill next answers x", "grill next refuses y", "help answers z", "help refuses w",
]

///|
fn kinds(
  entries : Array[(String, String, FixedArray[@inventory.Step])],
) -> Array[(String, String)] {
  @inventory.check(FixedArray::from_array(entries), commands, tests).gaps
  .iter()
  .map(g => (g.kind, g.name))
  .collect()
}

///|
test "the pinned upstream has 40 skills in four groups, 27 of them in its plugin" {
  let skills = @inventory.skills()
  assert_eq(skills.length(), 40)
  let count = fn(g : @inventory.Group) {
    skills.filter(s => s.group == g).length()
  }
  assert_eq(
    (count(Engineering), count(Productivity), count(Misc), count(InProgress)),
    (20, 7, 4, 9),
  )
  assert_eq(skills.filter(s => s.listed).length(), 27)
}

///|
test "an inventory faithful to the pin, its commands tested, has no gap" {
  let faithful = entries().map(e => {
    (
      e.0,
      e.1,
      FixedArray::from_array(
        e.2.iter().filter(s => !(s is Run(_, _))).collect() +
        [Run("Read it", "help grilling")],
      ),
    )
  })
  assert_eq(kinds(faithful), [])
}

///|
test "a fault put in the inventory is a gap: missing, duplicate, stale, dangling, empty, planned, untested" {
  let base = entries().map(e => {
    (e.0, e.1, FixedArray::from_array([@inventory.Step::Judge("t", "why")]))
  })
  // missing: an entry dropped.
  assert_eq(kinds(base[1:].to_owned()), [("missing", base[0].0)])
  // duplicate: an entry twice.
  assert_eq(kinds(base + [base[3]]), [("duplicate", base[3].0)])
  // stale: the files moved since the digest the audit recorded.
  let stale = base.copy()
  stale[2] = (stale[2].0, "0000", stale[2].2)
  assert_eq(kinds(stale), [("stale", base[2].0)])
  // dangling: an entry of no skill, and a step naming no command.
  assert_eq(kinds(base + [("ghost", "0", [Judge("t", "why")])]), [
    ("dangling", "ghost"),
  ])
  let dangling = base.copy()
  dangling[0] = (dangling[0].0, dangling[0].1, [Run("t", "grill sideways")])
  assert_eq(kinds(dangling), [("dangling", base[0].0)])
  // empty: no step, or a judgement with no reason.
  let empty = base.copy()
  empty[0] = (empty[0].0, empty[0].1, [])
  empty[1] = (empty[1].0, empty[1].1, [Judge("t", " ")])
  assert_eq(kinds(empty), [("empty", base[0].0), ("empty", base[1].0)])
  // planned: a step whose command is not built.
  let planned = base.copy()
  planned[0] = (planned[0].0, planned[0].1, [Plan("t", "grill sideways")])
  assert_eq(kinds(planned), [("planned", base[0].0)])
  // untested: a command with no refusing test.
  let untested = base.copy()
  untested[0] = (untested[0].0, untested[0].1, [Run("t", "grill next")])
  assert_eq(
    @inventory.check(FixedArray::from_array(untested), commands, [
      "grill next answers x",
    ]).gaps
    .iter()
    .map(g => (g.kind, g.name))
    .collect(),
    [("untested", "grill next")],
  )
}

///|
test "a step's command is the longest command its line starts with" {
  let one = entries().map(e => {
    (e.0, e.1, FixedArray::from_array([@inventory.Step::Judge("t", "why")]))
  })
  one[0] = (one[0].0, one[0].1, [Run("t", "help code-review")])
  let report = @inventory.check(FixedArray::from_array(one), commands, tests)
  assert_eq(report.gaps.length(), 0)
  assert_eq(report.skills[0].steps[0].tests, [
    "help answers z", "help refuses w",
  ])
}

///|
test "every audited judgement names its reason, and every skill has steps" {
  for e in entries() {
    assert_true(e.2.length() > 0, msg=e.0)
    for step in e.2 {
      if step is Judge(title, why) {
        assert_true(why.length() >= 10, msg="\{e.0}: \{title}")
      }
    }
  }
}

///|
test "the wizard's .env and secret steps are judgements, never commands" {
  let steps = @inventory.audit_of("wizard").unwrap()
  let touching = steps
    .iter()
    .filter(s => {
      s.title().to_lower().contains(".env") ||
      s.title().to_lower().contains("secret")
    })
    .collect()
  assert_true(touching.length() > 0)
  for step in touching {
    assert_true(step is Judge(_, _), msg=step.title())
  }
}

///|
test "each planned command counts the steps it would do, across skills" {
  let base = entries().map(e => {
    (e.0, e.1, FixedArray::from_array([@inventory.Step::Judge("t", "why")]))
  })
  base[0] = (
    base[0].0,
    base[0].1,
    [Plan("a", "tracker read"), Plan("b", "setup check")],
  )
  base[1] = (base[1].0, base[1].1, [Plan("c", "tracker read")])
  let report = @inventory.check(FixedArray::from_array(base), commands, tests)
  assert_eq(report.plan, 3)
  assert_eq(report.planned, [("setup check", 1), ("tracker read", 2)])
}
