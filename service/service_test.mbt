///|
/// The commands and tests `coverage` is held to here: the binary's own are
/// its manual's, which this package does not see.
let commands : Array[String] = []

///|
async fn handle(request : @core.Request) -> Json {
  ToJson::to_json(@service.handle(request, commands~, tests=[]))
}

///|
async fn scratch() -> String {
  @scratch.dir()
}

///|
async fn put(dir : String, path : String, text : String) -> Unit {
  let full = dir + "/" + path
  match full.rev_find("/") {
    Some(i) => @fs.mkdir(full[:i], recursive=true, allow_existing=true)
    None => ()
  }
  @fs.write_text(full, text, create_mode=CreateOrTruncate)
}

///|
async fn git(dir : String, args : Array[String]) -> Unit {
  @process.run(
    "git",
    ["-C", dir] + args,
    extra_env={
      "GIT_CONFIG_GLOBAL": "/dev/null",
      "GIT_CONFIG_NOSYSTEM": "1",
      "GIT_CEILING_DIRECTORIES": dir
      .rev_find("/")
      .map(i => dir[:i].to_owned())
      .unwrap_or("/"),
      "GIT_AUTHOR_NAME": "Fixture",
      "GIT_AUTHOR_EMAIL": "fixture@example.com",
      "GIT_COMMITTER_NAME": "Fixture",
      "GIT_COMMITTER_EMAIL": "fixture@example.com",
    },
    stdout=Collect,
    stderr=Collect,
  )
  |> ignore
}

///|
fn at(json : Json, key : String) -> Json {
  match json {
    Object(object) => object.get(key).unwrap_or(Json::null())
    _ => Json::null()
  }
}

///|
fn codes(json : Json) -> Array[String] {
  match at(json, "faults") {
    Array(faults) =>
      faults.map(f => if at(f, "code") is String(code) { code } else { "?" })
    _ => []
  }
}

///|
let tree : String =
  #|{"kind": "mattpocock-cli.tree", "version": 1, "decisions": [
  #|  {"id": "store", "title": "Store", "question": "SQLite?", "recommendation": "Yes.", "depends_on": []},
  #|  {"id": "sync", "title": "Sync", "depends_on": ["store"], "answer": null}
  #|]}

///|
let tickets : String =
  #|{"kind": "mattpocock-cli.tickets", "version": 1, "tickets": [
  #|  {"id": "b", "title": "Second", "what": "w", "acceptance": ["a"], "blocked_by": ["a", "a"]},
  #|  {"id": "a", "title": "First", "what": "w", "acceptance": ["a"], "status": "claimed"}
  #|]}

///|
async test "a design tree is worked round by round, settled, reopened and refused" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let file = dir + "/tree.json"
  put(dir, "tree.json", tree)
  let next = handle(Grill(Next(file~)))
  assert_eq(at(next, "frontier"), [
    { "q": "Q1", "id": "store", "title": "Store" },
  ])
  assert_eq(at(next, "round"), "❓ **Q1** - **Store**: SQLite?\n\n➡️ Yes.")
  let dry = handle(Grill(Settle(file~, id="store", answer="yes", dry_run=true)))
  assert_eq(at(dry, "frontier"), ["sync"])
  assert_eq(@fs.read_text(file), tree)
  let settled = handle(
    Grill(Settle(file~, id="store", answer="yes", dry_run=false)),
  )
  assert_eq(at(settled, "changed"), true)
  let after = handle(Grill(Next(file~)))
  assert_eq(at(after, "unworded"), ["sync"])
  assert_eq(at(after, "round"), Json::null())
  assert_eq(
    at(after, "next"),
    "Word each decision in `unworded`: give it a `question` (so that \"yes\" accepts your recommendation) and a `recommendation`, then run `grill next` again.",
  )
  assert_eq(
    codes(handle(Grill(Settle(file~, id="nope", answer="x", dry_run=false)))),
    ["no_such_id"],
  )
  handle(Grill(Settle(file~, id="sync", answer="push", dry_run=false)))
  |> ignore
  let done = handle(Grill(Next(file~)))
  assert_eq(at(done, "done"), true)
  guard at(done, "next") is String(confirm) else { fail(done.stringify()) }
  assert_true(confirm.has_prefix("Every decision is settled."), msg=confirm)
  assert_eq(codes(handle(Grill(Reopen(file~, id="store", dry_run=false)))), [
    "settled_dependants",
  ])
  let reopened = handle(Grill(Reopen(file~, id="sync", dry_run=false)))
  assert_eq(at(reopened, "undo"), [
    Json::string(
      "mattpocock-cli grill settle \{@fs.realpath(file)} --id sync --answer push",
    ),
  ])
  assert_eq(codes(handle(Grill(Reopen(file="-", id="sync", dry_run=false)))), [
    "bad_input",
  ])
  assert_eq(codes(handle(Grill(Next(file=dir + "/none.json")))), ["unreadable"])
}

///|
async test "a tree's input faults are named at once" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(
    dir,
    "bad.json",
    (
      #|{"kind": "x", "decisions": [
      #|  {"id": "", "title": 3, "depends_on": "a", "answer": 1, "extra": true},
      #|  {"id": "b", "title": "B", "depends_on": [1]},
      #|  7
      #|], "more": 1}
    ),
  )
  assert_eq(codes(handle(Grill(Next(file=dir + "/bad.json")))), [
    "unknown_field", "unknown_kind", "unknown_version", "unknown_field", "bad_input",
    "bad_input", "bad_input", "bad_input", "bad_input",
  ])
  put(dir, "none.json", "{\"kind\": \"mattpocock-cli.tree\", \"version\": 1}")
  assert_eq(codes(handle(Grill(Next(file=dir + "/none.json")))), ["bad_input"])
  put(dir, "list.json", "[]")
  assert_eq(codes(handle(Grill(Next(file=dir + "/list.json")))), ["bad_input"])
  put(
    dir, "graph.json", "{\"kind\": \"mattpocock-cli.tree\", \"version\": 1, \"decisions\": [{\"id\": \"\", \"title\": \"A\"}, {\"id\": \"b\", \"title\": \"B\", \"depends_on\": [\"b\"]}]}",
  )
  assert_eq(codes(handle(Grill(Next(file=dir + "/graph.json")))), [
    "no_id", "self_dependency",
  ])
}

///|
async test "tickets are ordered, planned, written, removed and refused" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let file = dir + "/t.json"
  put(dir, "t.json", tickets)
  let board = handle(Tickets(Ready(file~)))
  assert_eq(at(board, "claimed"), [{ "id": "a", "title": "First" }])
  assert_eq(at(board, "waiting"), [
    { "id": "b", "title": "Second", "waits_on": ["a"] },
  ])
  let plan = handle(
    Tickets(Plan(file~, feature="f", dir~, label="ready-for-human")),
  )
  guard at(plan, "files") is Array([first, second]) else {
    fail(plan.stringify())
  }
  assert_eq(at(first, "path"), ".scratch/f/issues/01-first.md")
  assert_eq(
    at(second, "text"),
    "# 02: Second\n\n**What to build:** w\n\n**Blocked by:** 01: First\n\n**Status:** ready-for-human\n\n- [ ] a\n",
  )
  assert_eq(
    codes(
      handle(
        Tickets(Write(file="-", feature="f", dir~, label="l", dry_run=false)),
      ),
    ),
    ["bad_input"],
  )
  let dry = handle(
    Tickets(Write(file~, feature="f", dir~, label="l", dry_run=true)),
  )
  assert_eq(at(dry, "changed"), true)
  assert_false(@fs.exists(dir + "/.scratch"))
  handle(Tickets(Write(file~, feature="f", dir~, label="l", dry_run=false)))
  |> ignore
  let same = handle(Tickets(Plan(file~, feature="f", dir~, label="l")))
  guard at(same, "files") is Array([one, _]) else { fail(same.stringify()) }
  assert_eq(at(one, "state"), "same")
  put(dir, ".scratch/f/issues/01-first.md", "edited")
  assert_eq(
    codes(
      handle(
        Tickets(Remove(file~, feature="f", dir~, label="l", dry_run=false)),
      ),
    ),
    ["edited_since"],
  )
  assert_eq(
    codes(
      handle(Tickets(Write(file~, feature="f", dir~, label="l", dry_run=false))),
    ),
    ["would_overwrite"],
  )
  @fs.remove(dir + "/.scratch/f/issues/01-first.md")
  let removed = handle(
    Tickets(Remove(file~, feature="f", dir~, label="l", dry_run=false)),
  )
  assert_eq(at(removed, "changed"), true)
  guard at(removed, "undo") is Array([String(undo)]) else {
    fail(removed.stringify())
  }
  assert_true(undo.has_prefix("mattpocock-cli tickets write "), msg=undo)
  assert_false(@fs.exists(dir + "/.scratch"))
  let nothing = handle(
    Tickets(Remove(file~, feature="f", dir~, label="l", dry_run=false)),
  )
  assert_eq(at(nothing, "changed"), false)
  put(
    dir, "bare.json", "{\"kind\": \"mattpocock-cli.tickets\", \"version\": 1, \"tickets\": [{\"id\": \"a\", \"title\": \"A\", \"acceptance\": []}]}",
  )
  assert_eq(
    codes(
      handle(
        Tickets(Plan(file=dir + "/bare.json", feature="-x", dir~, label="l")),
      ),
    ),
    ["bad_feature", "unwritten"],
  )
  put(
    dir, "ring.json", "{\"kind\": \"mattpocock-cli.tickets\", \"version\": 1, \"tickets\": [{\"id\": \"a\", \"title\": \"A\", \"blocked_by\": [\"b\"]}, {\"id\": \"b\", \"title\": \"B\", \"blocked_by\": [\"a\"]}]}",
  )
  assert_eq(codes(handle(Tickets(Ready(file=dir + "/ring.json")))), ["cycle"])
  put(
    dir, "all.json", "{\"kind\": \"mattpocock-cli.tickets\", \"version\": 1, \"tickets\": [{\"id\": \"a\", \"title\": \"A\", \"status\": \"done\"}]}",
  )
  assert_eq(
    at(handle(Tickets(Ready(file=dir + "/all.json"))), "all_done"),
    true,
  )
}

///|
async test "a review is prepared from a repository's change, or refused" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  git(dir, ["init", "-q", "-b", "main"])
  put(dir, "README.md", "hi\n")
  put(dir, "docs/STYLE.md", "style\n")
  put(dir, "docs/coding-guidelines.md", "rules\n")
  put(dir, "CODING_STANDARDS.md", "rules\n")
  put(dir, "specs/checkout-total.md", "spec\n")
  put(dir, "specs/checkout.md", "spec\n")
  git(dir, ["add", "-A"])
  git(dir, ["commit", "-q", "-m", "start"])
  assert_eq(codes(handle(Review(base="main", dir~))), ["empty_change"])
  assert_eq(codes(handle(Review(base="no-such", dir~))), ["bad_ref"])
  git(dir, ["checkout", "-q", "-b", "feat/checkout-total"])
  put(dir, "README.md", "hello\n")
  git(dir, ["commit", "-q", "-am", "Greet (#12)"])
  put(dir, "new.txt", "n\n")
  let review = handle(Review(base="main", dir~))
  assert_eq(at(review, "standards"), [
    "CODING_STANDARDS.md", "docs/STYLE.md", "docs/coding-guidelines.md",
  ])
  assert_eq(at(review, "spec_candidates"), [
    "specs/checkout-total.md", "specs/checkout.md",
  ])
  assert_eq(at(review, "issue_refs"), ["#12"])
  assert_eq(at(review, "untracked"), ["new.txt"])
  assert_true(at(review, "spec_prompt").stringify().contains("`new.txt`"))
  let bare = scratch()
  assert_eq(codes(handle(Review(base="main", dir=bare))), ["not_a_repo"])
}

///|
async test "a review with no spec found says to ask for one, and standards none" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  git(dir, ["init", "-q", "-b", "main"])
  put(dir, "a.txt", "a\n")
  git(dir, ["add", "-A"])
  git(dir, ["commit", "-q", "-m", "start"])
  put(dir, "a.txt", "b\n")
  let review = handle(Review(base="HEAD", dir~))
  assert_eq(at(review, "standards"), [])
  guard at(review, "next") is Array([String(first), ..]) else {
    fail(review.stringify())
  }
  assert_true(first.has_prefix("Find the spec"), msg=first)
  assert_true(at(review, "standards_prompt").stringify().contains("none found"))
  // An issue reference alone, with no spec file, is a spec to choose.
  git(dir, ["commit", "-q", "-am", "Change (#7)"])
  let referenced = handle(Review(base="HEAD~1", dir~))
  guard at(referenced, "next") is Array([String(choose), ..]) else {
    fail(referenced.stringify())
  }
  assert_true(choose.has_prefix("Choose the spec"), msg=choose)
}

///|
async test "an upstream checkout is compared with the pin, or refused" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  git(dir, ["init", "-q", "-b", "main"])
  for file in @upstream.files {
    put(dir, file.path, file.text)
  }
  git(dir, ["add", "-A"])
  git(dir, ["commit", "-q", "-m", "pin"])
  assert_eq(at(handle(Upstream(checkout=dir, rev="main")), "same"), true)
  put(dir, "skills/misc/README.md", "moved\n")
  git(dir, ["commit", "-q", "-am", "edit"])
  let diff = handle(Upstream(checkout=dir, rev="HEAD"))
  assert_eq(at(diff, "edited"), ["skills/misc/README.md"])
  assert_eq(at(diff, "skills"), [])
  // Two files of one skill name it once.
  put(dir, "skills/engineering/ask-matt/SKILL.md", "edited\n")
  put(dir, "skills/engineering/ask-matt/PHASE-BOUNDARIES.md", "edited\n")
  git(dir, ["commit", "-q", "-am", "edit a skill"])
  assert_eq(at(handle(Upstream(checkout=dir, rev="HEAD")), "skills"), [
    "ask-matt",
  ])
  assert_eq(codes(handle(Upstream(checkout=dir, rev="nope"))), ["bad_ref"])
  // A commit whose tree is gone resolves, and cannot be listed.
  let tree = @process.run(
      "git",
      ["-C", dir, "rev-parse", "HEAD^{tree}"],
      stdout=Collect,
    )
    .stdout_text()
    .trim()
    .to_owned()
  @fs.remove("\{dir}/.git/objects/\{tree[:2]}/\{tree[2:]}")
  let unlisted = handle(Upstream(checkout=dir, rev="HEAD"))
  assert_eq(codes(unlisted), ["bad_ref"])
  assert_true(
    unlisted.stringify().contains("`git ls-tree` refused"),
    msg=unlisted.stringify(),
  )
}

///|
async test "doctor and coverage answer in process" {
  // git runs here; what else this host lacks is a finding each.
  guard at(handle(Doctor), "findings") is Array(findings) else {
    fail("no findings")
  }
  for f in findings {
    let text = at(f, "finding").stringify()
    assert_true(text.contains("is not on PATH"), msg=text)
    assert_false(text.contains("`git`"), msg=text)
  }
  let coverage = @service.handle(Coverage, commands=[], tests=[])
  assert_eq(coverage.exit_code().get(), 9)
  assert_eq(at(at(ToJson::to_json(coverage), "counts"), "skills"), 40)
}
