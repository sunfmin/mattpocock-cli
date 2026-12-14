///|
/// The binary built once for this run of the suite.
let built : Ref[String?] = { val: None, }

///|
/// The binary built for native: the path of its executable.
async fn binary() -> String {
  if built.val is Some(path) {
    return path
  }
  let ran = @process.run(
    "moon",
    ["build", "--target", "native", "cmd/main"],
    stdout=Collect,
    stderr=Collect,
  )
  let path = ran
    .stdout_text()
    .split("\n")
    .filter_map(line => {
      let line = line.trim()
      if line.has_suffix("main.exe") {
        line.split(" ").to_array().last().map(path => path.to_owned())
      } else {
        None
      }
    })
  guard path.next() is Some(path) else {
    fail("`moon build` named no main.exe: \{ran.stdout_text()}")
  }
  built.val = Some(path)
  path
}

///|
/// What the real binary answers `args`: its exit code, stdout and stderr.
/// With `env`, it runs with that environment alone, nothing inherited.
async fn run(
  args : Array[String],
  env? : Map[String, String],
  stdin? : String,
) -> (Int32, String, String) {
  let exe = binary()
  let ran = match env {
    Some(env) =>
      @process.run(
        exe,
        args,
        extra_env=env,
        inherit_env=false,
        stdin=match stdin {
          Some(file) => FromFile(file)
          None => Empty
        },
        stdout=Collect,
        stderr=Collect,
        accepted_exit_code=_ => true,
      )
    None =>
      @process.run(
        exe,
        args,
        stdin=match stdin {
          Some(file) => FromFile(file)
          None => Empty
        },
        stdout=Collect,
        stderr=Collect,
        accepted_exit_code=_ => true,
      )
  }
  (ran.exit_code, ran.stdout_text(), ran.stderr_text())
}

///|
/// A scratch directory of the test's own, holding nothing.
async fn scratch() -> String {
  @scratch.dir()
}

///|
/// The directory holding `git` on this host's PATH.
async fn git_dir() -> String {
  let ran = @process.run(
    "/bin/sh",
    ["-c", "command -v git"],
    stdout=Collect,
    stderr=Collect,
  )
  let path = ran.stdout_text().trim(chars="\n ").to_owned()
  match path.rev_find("/") {
    Some(i) => path[:i].to_owned()
    None => fail("no git on PATH: \{path}")
  }
}

///|
/// A minimal environment: an empty `HOME` of the test's own and a `PATH`
/// of `dirs` alone; no installed skill, no clone, no config of the user's.
async fn isolated(dirs : Array[String]) -> Map[String, String] {
  let home = scratch()
  {
    "HOME": home,
    "PATH": dirs.join(":"),
    "GIT_CONFIG_GLOBAL": "/dev/null",
    "GIT_CONFIG_NOSYSTEM": "1",
  }
}

///|
/// Runs git in `dir` as a fixture's: no config of the user's, no repository
/// above it, a fixed author.
async fn git(dir : String, args : Array[String]) -> String {
  let ran = @process.run(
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
  ran.stdout_text()
}

///|
/// Writes `text` to `dir/path`, making its directories.
async fn put(dir : String, path : String, text : String) -> Unit {
  let full = dir + "/" + path
  match full.rev_find("/") {
    Some(i) => @fs.mkdir(full[:i], recursive=true, allow_existing=true)
    None => ()
  }
  @fs.write_text(full, text, create_mode=CreateOrTruncate)
}

///|
/// A git repository with one commit on `main` holding `files`.
async fn repo(files : Array[(String, String)]) -> String {
  let dir = scratch()
  git(dir, ["init", "-q", "-b", "main"]) |> ignore
  for file in files {
    put(dir, file.0, file.1)
  }
  git(dir, ["add", "-A"]) |> ignore
  git(dir, ["commit", "-q", "-m", "start"]) |> ignore
  dir
}

///|
/// The fault codes of a refusal, in order.
fn codes(out : String) -> Array[String] raise {
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Refused(faults~, ..) else { fail("not a refusal: \{out}") }
  faults.iter().map(f => @help.Table::code(f.code)).collect()
}

///|
/// The field `key` of the object `json`; null when it has none.
fn at(json : Json, key : String) -> Json {
  match json {
    Object(object) => object.get(key).unwrap_or(Json::null())
    _ => Json::null()
  }
}

///|
/// The answer's field `key`.
fn field(out : String, key : String) -> Json raise {
  guard @json.parse(out) is Object(object) && object.get(key) is Some(value) else {
    fail("no `\{key}` in \{out}")
  }
  value
}

///|
let tree : String =
  #|{"kind": "mattpocock-cli.tree", "version": 1, "decisions": [
  #|  {"id": "store", "title": "Where state lives", "question": "Keep state in SQLite?", "recommendation": "Yes: one file.", "depends_on": []},
  #|  {"id": "auth", "title": "Who signs in", "question": "Only the owner?", "recommendation": "Yes.", "depends_on": []},
  #|  {"id": "sync", "title": "How devices sync", "depends_on": ["store", "auth"]}
  #|]}

///|
let tickets : String =
  #|{"kind": "mattpocock-cli.tickets", "version": 1, "tickets": [
  #|  {"id": "pay", "title": "Pay for a cart", "what": "A shopper pays.", "acceptance": ["a paid cart is an order"], "blocked_by": ["carts"]},
  #|  {"id": "carts", "title": "Store carts!", "what": "A cart survives a reload.", "acceptance": ["a reload keeps it"], "status": "done"},
  #|  {"id": "mail", "title": "Mail a receipt", "what": "A receipt is sent.", "acceptance": ["one mail per order"], "blocked_by": ["pay"]},
  #|  {"id": "refund", "title": "Refund", "what": "x", "acceptance": ["y"], "blocked_by": ["carts"], "status": "claimed"}
  #|]}

///|
async test "doctor answers no finding where git and every program a command runs are on PATH, exit 0" {
  @scratch.hold()
  defer @scratch.release()
  // bash is the system's, in /bin.
  let dirs = []
  for name in ["gh", "glab", "shellcheck", "jq", "claude", "npx", "pnpm", "npm"] {
    dirs.push(standin(name))
  }
  let (code, out, err) = run(["doctor"], env=path_with(dirs))
  assert_eq((code, err), (0, ""))
  assert_eq(@json.parse(out), { "findings": [] })
}

///|
async test "doctor answers that git is missing from a PATH without it, exit 0" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(["doctor"], env=isolated(["/nonexistent"]))
  assert_eq(code, 0)
  guard field(out, "findings") is Array([Object(finding), .. rest]) else {
    fail("no finding: \{out}")
  }
  assert_true(finding["finding"].stringify().contains("`git` is not on PATH"))
  assert_eq(rest.length(), 9)
  assert_true(
    rest[4].stringify().contains("`jq` is not on PATH: `guardrails verify`"),
  )
}

///|
async test "--version names the binary and its stamped version" {
  let (code, out, err) = run(["--version"])
  assert_eq((code, err), (0, ""))
  assert_true(out.has_prefix("\{@core.binary} 0.1.0"), msg=out)
}

///|
async test "--help answers the manual's index" {
  let (code, out, err) = run(["--help"])
  assert_eq((code, err), (0, ""))
  assert_eq(out, manual().index())
}

///|
async test "a command there is not is refused: usage, exit 2" {
  let (code, out, err) = run(["nosuch"])
  assert_eq((code, err), (2, ""))
  let answer : @core.Answer = @json.from_json(@json.parse(out))
  guard answer is Refused(faults~, ..) && faults.length() == 1 else {
    fail("not one fault: \{out}")
  }
  assert_eq(faults[0].code, Usage)
  assert_eq(
    faults[0].fix,
    "run `\{@core.binary} --help`, then the command with what it takes",
  )
}

///|
test "the manual is whole" {
  @help.check(manual())
}

///|
test "no help text holds a placeholder left unfilled" {
  assert_false(manual().manual().contains("{const:"))
}

///|
async test "help answers every upstream skill by its exact name, offline, with no HOME or PATH" {
  @scratch.hold()
  defer @scratch.release()
  let env = isolated(["/nonexistent"])
  for skill in @inventory.skills() {
    let (code, out, err) = run(["help", skill.name], env~)
    assert_eq((code, err), (0, ""))
    assert_true(
      out.has_prefix("# `mattpocock-cli help \{skill.name}`\n"),
      msg=out,
    )
    assert_true(out.contains("## Original guidance"), msg=skill.name)
  }
  // grill-me stays a skill of its own, which hands over to grilling.
  let (_, me, _) = run(["help", "grill-me"], env~)
  assert_true(me.contains("Call the Skill tool with \"grilling\"."), msg=me)
  let (_, grilling, _) = run(["help", "grilling"], env~)
  assert_true(
    grilling.contains("❓ **Q1** - **<question title>**"),
    msg=grilling,
  )
  assert_true(
    grilling.contains("run `mattpocock-cli grill next`"),
    msg=grilling,
  )
}

///|
async test "help answers a supporting file, a script among them" {
  let (code, out, _) = run([
    "help", "diagnosing-bugs/scripts/hitl-loop.template.sh",
  ])
  assert_eq(code, 0)
  assert_true(out.contains("```sh\n#!/"), msg=out)
  let (code, out, _) = run(["help", "upstream"])
  assert_eq(code, 0)
  assert_true(out.contains("MIT License"), msg=out)
  assert_true(out.contains("| `wizard` | engineering |"), msg=out)
}

///|
async test "help refuses a topic there is not, naming the topics: usage, exit 2" {
  let (code, out, _) = run(["help", "grill"])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
  assert_true(field(out, "error").stringify().contains("grilling"))
}

///|
async test "grill next answers the frontier and the round, in the skill's format" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "tree.json", tree)
  let (code, out, err) = run(["grill", "next", dir + "/tree.json"])
  assert_eq((code, err), (0, ""))
  assert_eq(@json.parse(out), {
    "done": false,
    "frontier": [
      { "q": "Q1", "id": "store", "title": "Where state lives" },
      { "q": "Q2", "id": "auth", "title": "Who signs in" },
    ],
    "unworded": [],
    "waiting": [
      {
        "id": "sync",
        "title": "How devices sync",
        "waits_on": ["store", "auth"],
      },
    ],
    "settled": 0,
    "open": 3,
    "round": "❓ **Q1** - **Where state lives**: Keep state in SQLite?\n\n➡️ Yes: one file.\n\n---\n\n❓ **Q2** - **Who signs in**: Only the owner?\n\n➡️ Yes.",
    "next": "Ask the round, then wait for the person's answers. Record each with `grill settle`; then run `grill next` again.",
  })
}

///|
async test "grill next answers a tree read from stdin" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "tree.json", tree)
  let (code, out, _) = run(["grill", "next", "-"], stdin=dir + "/tree.json")
  assert_eq(code, 0)
  assert_eq(field(out, "open"), 3)
}

///|
async test "grill next answers done when every decision is settled, and names the unworded" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(
    dir, "done.json", "{\"kind\": \"mattpocock-cli.tree\", \"version\": 1, \"decisions\": [{\"id\": \"a\", \"title\": \"A\", \"answer\": \"yes\"}]}",
  )
  let (_, out, _) = run(["grill", "next", dir + "/done.json"])
  assert_eq(field(out, "done"), true)
  assert_eq(field(out, "round"), Json::null())
  put(
    dir, "bare.json", "{\"kind\": \"mattpocock-cli.tree\", \"version\": 1, \"decisions\": [{\"id\": \"a\", \"title\": \"A\"}]}",
  )
  let (_, out, _) = run(["grill", "next", dir + "/bare.json"])
  assert_eq(field(out, "unworded"), ["a"])
  assert_eq(field(out, "round"), Json::null())
}

///|
async test "grill next refuses missing and duplicate ids and a cycle, every fault at once, exit 4" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(
    dir,
    "bad.json",
    (
      #|{"kind": "mattpocock-cli.tree", "version": 1, "decisions": [
      #|  {"id": "a", "title": "A", "depends_on": ["ghost"]},
      #|  {"id": "a", "title": "A again"}
      #|]}
    ),
  )
  let (code, out, _) = run(["grill", "next", dir + "/bad.json"])
  assert_eq(code, 4)
  assert_eq(codes(out), ["duplicate_id", "missing_dependency"])
  put(
    dir,
    "ring.json",
    (
      #|{"kind": "mattpocock-cli.tree", "version": 1, "decisions": [
      #|  {"id": "a", "title": "A", "depends_on": ["b"]},
      #|  {"id": "b", "title": "B", "depends_on": ["a"]}
      #|]}
    ),
  )
  let (code, out, _) = run(["grill", "next", dir + "/ring.json"])
  assert_eq(code, 4)
  assert_eq(codes(out), ["cycle"])
}

///|
async test "grill next refuses an unknown kind, version or field, and a file not there" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(
    dir, "odd.json", "{\"kind\": \"mattpocock-cli.tickets\", \"version\": 2, \"decisions\": [{\"id\": \"a\", \"title\": \"A\", \"extra\": 1}]}",
  )
  let (code, out, _) = run(["grill", "next", dir + "/odd.json"])
  assert_eq(code, 3)
  assert_eq(codes(out), ["unknown_kind", "unknown_version", "unknown_field"])
  let (code, out, _) = run(["grill", "next", dir + "/none.json"])
  assert_eq(code, 6)
  assert_eq(codes(out), ["unreadable"])
  put(dir, "junk.json", "{not json")
  let (code, out, _) = run(["grill", "next", dir + "/junk.json"])
  assert_eq(code, 3)
  assert_eq(codes(out), ["bad_input"])
}

///|
async test "grill settle answers its write and undo; run twice, the same file" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let file = dir + "/tree.json"
  put(dir, "tree.json", tree)
  let path = @fs.realpath(file)
  let (code, out, _) = run([
    "grill", "settle", file, "--id", "store", "--answer", "SQLite, it's one file",
  ])
  assert_eq(code, 0)
  assert_eq(field(out, "changed"), true)
  assert_eq(field(out, "frontier"), ["auth"])
  assert_eq(field(out, "undo"), [
    Json::string("mattpocock-cli grill reopen \{path} --id store"),
  ])
  let once = @fs.read_text(file)
  let (_, again, _) = run([
    "grill", "settle", file, "--id", "store", "--answer", "SQLite, it's one file",
  ])
  assert_eq(field(again, "changed"), false)
  assert_false(again.contains("\"undo\""))
  assert_eq(@fs.read_text(file), once)
  // The undo puts the tree back as it reads.
  let (_, back, _) = run(["grill", "reopen", file, "--id", "store"])
  assert_eq(field(back, "undo"), [
    Json::string(
      "mattpocock-cli grill settle \{path} --id store --answer 'SQLite, it'\\''s one file'",
    ),
  ])
  let (_, next, _) = run(["grill", "next", file])
  assert_eq(field(next, "open"), 3)
}

///|
async test "grill settle answers a dry run and writes nothing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "tree.json", tree)
  let (code, out, _) = run([
    "grill",
    "settle",
    dir + "/tree.json",
    "--id",
    "auth",
    "--answer",
    "yes",
    "--dry-run",
  ])
  assert_eq(code, 0)
  assert_eq(field(out, "dry_run"), true)
  assert_eq(field(out, "changed"), true)
  assert_eq(@fs.read_text(dir + "/tree.json"), tree)
}

///|
async test "grill settle refuses a decision off the frontier, an unknown id and stdin, writing nothing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "tree.json", tree)
  let (code, out, _) = run([
    "grill",
    "settle",
    dir + "/tree.json",
    "--id",
    "sync",
    "--answer",
    "x",
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["not_ready"])
  let (code, out, _) = run([
    "grill",
    "settle",
    dir + "/tree.json",
    "--id",
    "nope",
    "--answer",
    "x",
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["no_such_id"])
  let (code, out, _) = run(
    ["grill", "settle", "-", "--id", "store", "--answer", "x"],
    stdin=dir + "/tree.json",
  )
  assert_eq(code, 2)
  assert_eq(codes(out), ["needs_file"])
  let (code, out, _) = run([
    "grill",
    "settle",
    dir + "/tree.json",
    "--id",
    "store",
  ])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
  assert_eq(@fs.read_text(dir + "/tree.json"), tree)
}

///|
async test "grill reopen answers an open decision again" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "tree.json", tree)
  run(["grill", "settle", dir + "/tree.json", "--id", "auth", "--answer", "yes"])
  |> ignore
  let (code, out, _) = run([
    "grill",
    "reopen",
    dir + "/tree.json",
    "--id",
    "auth",
  ])
  assert_eq(code, 0)
  assert_eq(field(out, "answer"), Json::null())
  assert_eq(field(out, "frontier"), ["store", "auth"])
}

///|
async test "grill reopen refuses while a settled decision rests on it, exit 5" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "tree.json", tree)
  let file = dir + "/tree.json"
  run(["grill", "settle", file, "--id", "store", "--answer", "a"]) |> ignore
  run(["grill", "settle", file, "--id", "auth", "--answer", "b"]) |> ignore
  run(["grill", "settle", file, "--id", "sync", "--answer", "c"]) |> ignore
  let (_, all, _) = run(["grill", "next", file])
  assert_eq(field(all, "done"), true)
  let (code, out, _) = run(["grill", "reopen", file, "--id", "store"])
  assert_eq(code, 5)
  assert_eq(codes(out), ["settled_dependants"])
}

///|
async test "tickets ready answers what can start, apart from what is claimed or waiting" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "t.json", tickets)
  let (code, out, err) = run(["tickets", "ready", dir + "/t.json"])
  assert_eq((code, err), (0, ""))
  assert_eq(@json.parse(out), {
    "ready": [{ "id": "pay", "title": "Pay for a cart" }],
    "claimed": [{ "id": "refund", "title": "Refund" }],
    "waiting": [
      { "id": "mail", "title": "Mail a receipt", "waits_on": ["pay"] },
    ],
    "done": 1,
    "open": 3,
    "all_done": false,
  })
}

///|
async test "tickets ready refuses a ticket status it does not know, exit 3" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(
    dir, "t.json", "{\"kind\": \"mattpocock-cli.tickets\", \"version\": 1, \"tickets\": [{\"id\": \"a\", \"title\": \"A\", \"status\": \"settled\"}]}",
  )
  let (code, out, _) = run(["tickets", "ready", dir + "/t.json"])
  assert_eq(code, 3)
  assert_eq(codes(out), ["bad_input"])
}

///|
async test "tickets plan answers the local files in dependency order, writing nothing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "t.json", tickets)
  let (code, out, _) = run([
    "tickets",
    "plan",
    dir + "/t.json",
    "--feature",
    "carts",
    "--dir",
    dir,
  ])
  assert_eq(code, 0)
  guard field(out, "files") is Array(files) else { fail(out) }
  assert_eq(files.map(f => at(f, "path")), [
    ".scratch/carts/issues/01-store-carts.md", ".scratch/carts/issues/02-pay-for-a-cart.md",
    ".scratch/carts/issues/03-mail-a-receipt.md", ".scratch/carts/issues/04-refund.md",
  ])
  assert_eq(
    at(files[2], "text"),
    "# 03: Mail a receipt\n\n**What to build:** A receipt is sent.\n\n**Blocked by:** 02: Pay for a cart\n\n**Status:** ready-for-agent\n\n- [ ] one mail per order\n",
  )
  assert_false(@fs.exists(dir + "/.scratch"))
}

///|
async test "tickets plan refuses a ticket with no acceptance and a feature that is no slug" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(
    dir, "t.json", "{\"kind\": \"mattpocock-cli.tickets\", \"version\": 1, \"tickets\": [{\"id\": \"a\", \"title\": \"A\", \"what\": \"w\"}]}",
  )
  let (code, out, _) = run([
    "tickets",
    "plan",
    dir + "/t.json",
    "--feature",
    "Bad Name",
  ])
  assert_eq(code, 2)
  assert_eq(codes(out), ["bad_feature", "unwritten"])
}

///|
async test "tickets write answers the files it wrote; run again, it writes nothing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "t.json", tickets)
  let args = [
    "tickets",
    "write",
    dir + "/t.json",
    "--feature",
    "carts",
    "--dir",
    dir,
  ]
  let (code, out, _) = run(args)
  assert_eq(code, 0)
  assert_eq(field(out, "changed"), true)
  assert_eq(
    @fs.read_text(dir + "/.scratch/carts/issues/01-store-carts.md"),
    "# 01: Store carts!\n\n**What to build:** A cart survives a reload.\n\n**Blocked by:** None (can start immediately)\n\n**Status:** ready-for-agent\n\n- [ ] a reload keeps it\n",
  )
  let (_, again, _) = run(args)
  assert_eq(field(again, "changed"), false)
  assert_eq(field(again, "paths"), [])
  // Its undo removes exactly what it wrote, the directories it made too.
  guard field(out, "undo") is Array([String(undo)]) else { fail(out) }
  assert_true(undo.has_prefix("mattpocock-cli tickets remove "), msg=undo)
  let (code, removed, _) = run(
    args.mapi((i, a) => if i == 1 { "remove" } else { a }),
  )
  assert_eq(code, 0)
  assert_eq(field(removed, "changed"), true)
  assert_false(@fs.exists(dir + "/.scratch"))
}

///|
async test "tickets write refuses to overwrite a file with other text, writing nothing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "t.json", tickets)
  put(dir, ".scratch/carts/issues/02-pay-for-a-cart.md", "mine\n")
  let (code, out, _) = run([
    "tickets",
    "write",
    dir + "/t.json",
    "--feature",
    "carts",
    "--dir",
    dir,
  ])
  assert_eq(code, 6)
  assert_eq(codes(out), ["would_overwrite"])
  assert_false(@fs.exists(dir + "/.scratch/carts/issues/01-store-carts.md"))
  assert_eq(
    @fs.read_text(dir + "/.scratch/carts/issues/02-pay-for-a-cart.md"),
    "mine\n",
  )
}

///|
async test "tickets remove answers a dry run, removing nothing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "t.json", tickets)
  run(["tickets", "write", dir + "/t.json", "--feature", "carts", "--dir", dir])
  |> ignore
  let (code, out, _) = run([
    "tickets",
    "remove",
    dir + "/t.json",
    "--feature",
    "carts",
    "--dir",
    dir,
    "--dry-run",
  ])
  assert_eq(code, 0)
  assert_eq(field(out, "dry_run"), true)
  assert_true(@fs.exists(dir + "/.scratch/carts/issues/01-store-carts.md"))
}

///|
async test "tickets remove refuses a file edited since, removing nothing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "t.json", tickets)
  run(["tickets", "write", dir + "/t.json", "--feature", "carts", "--dir", dir])
  |> ignore
  put(dir, ".scratch/carts/issues/04-refund.md", "edited\n")
  let (code, out, _) = run([
    "tickets",
    "remove",
    dir + "/t.json",
    "--feature",
    "carts",
    "--dir",
    dir,
  ])
  assert_eq(code, 6)
  assert_eq(codes(out), ["edited_since"])
  assert_true(@fs.exists(dir + "/.scratch/carts/issues/01-store-carts.md"))
}

///|
async test "review prepare answers a change of untracked files alone, with only git on PATH" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([("README.md", "hi\n"), ("CONTRIBUTING.md", "Use tabs.\n")])
  git(dir, ["checkout", "-q", "-b", "feature/cart-totals"]) |> ignore
  put(dir, "docs/cart-totals.md", "Spec: totals.\n")
  let (code, out, err) = run(
    ["review", "prepare", "--base", "main", "--dir", dir],
    env=isolated([git_dir()]),
  )
  assert_eq((code, err), (0, ""))
  assert_eq(field(out, "changed"), [])
  assert_eq(field(out, "untracked"), ["docs/cart-totals.md"])
  assert_eq(field(out, "commits"), [])
  assert_eq(field(out, "branch"), "feature/cart-totals")
  assert_eq(field(out, "spec_candidates"), ["docs/cart-totals.md"])
  assert_eq(field(out, "standards"), ["CONTRIBUTING.md"])
  assert_eq(field(out, "commands"), [
    "git diff --merge-base main", "git ls-files --others --exclude-standard", "git log main..HEAD --oneline",
  ])
  guard field(out, "smells") is Array(smells) else { fail(out) }
  assert_eq(smells.length(), 12)
  assert_true(
    field(out, "standards_prompt").stringify().contains("Feature Envy"),
  )
}

///|
async test "review prepare answers commits since the fixed point and their issue references" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([("a.txt", "one\n")])
  put(dir, "a.txt", "two\n")
  put(dir, "b.bin", "\u{0}\u{1}")
  git(dir, ["add", "-A"]) |> ignore
  git(dir, [
    "commit", "-q", "-m", "Total the cart", "-m", "Closes #45, see !67 and #45",
  ])
  |> ignore
  let (code, out, _) = run([
    "review", "prepare", "--base", "HEAD~1", "--dir", dir,
  ])
  assert_eq(code, 0)
  assert_eq(field(out, "issue_refs"), ["#45", "!67"])
  assert_eq(field(out, "changed"), [
    { "path": "a.txt", "status": "M", "added": 1, "deleted": 1 },
    {
      "path": "b.bin",
      "status": "A",
      "added": Json::null(),
      "deleted": Json::null(),
    },
  ])
  guard field(out, "commits") is Array([Object(commit)]) else { fail(out) }
  assert_eq(commit["subject"], "Total the cart")
}

///|
async test "review prepare refuses a bad ref, an empty change, no repository and no git" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([("a.txt", "one\n")])
  let (code, out, _) = run([
    "review", "prepare", "--base", "nosuch", "--dir", dir,
  ])
  assert_eq(code, 7)
  assert_eq(codes(out), ["bad_ref"])
  let (code, out, _) = run(["review", "prepare", "--base", "main", "--dir", dir])
  assert_eq(code, 7)
  assert_eq(codes(out), ["empty_change"])
  let bare = scratch()
  let (code, out, _) = run(
    ["review", "prepare", "--base", "main", "--dir", bare],
    env=isolated([git_dir()]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["not_a_repo"])
  let (code, out, _) = run(
    ["review", "prepare", "--base", "main", "--dir", dir],
    env=isolated(["/nonexistent"]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_git"])
  let (code, out, _) = run(["review", "prepare", "--dir", dir])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
/// A checkout of the pinned upstream, rebuilt from the files this build
/// pins: no clone and no network.
async fn pinned_checkout() -> String {
  repo(@upstream.files.iter().map(f => (f.path, f.text)).collect())
}

///|
async test "upstream diff answers the same for a checkout of the pin" {
  @scratch.hold()
  defer @scratch.release()
  let dir = pinned_checkout()
  let (code, out, err) = run(
    ["upstream", "diff", "--checkout", dir],
    env=isolated([git_dir()]),
  )
  assert_eq((code, err), (0, ""))
  assert_eq(field(out, "same"), true)
  assert_eq(field(out, "pinned"), Json::string(@upstream.revision))
}

///|
async test "upstream diff answers additions, edits of references and scripts, and removals" {
  @scratch.hold()
  defer @scratch.release()
  let dir = pinned_checkout()
  put(dir, "skills/engineering/tdd/mocking.md", "Mock less.\n")
  put(
    dir, "skills/misc/git-guardrails-claude-code/scripts/block-dangerous-git.sh",
    "#!/bin/sh\nexit 0\n",
  )
  put(
    dir, "skills/productivity/new-skill/SKILL.md", "---\nname: new-skill\n---\n",
  )
  git(dir, ["rm", "-q", "skills/productivity/wait-what/SKILL.md"]) |> ignore
  git(dir, ["add", "-A"]) |> ignore
  git(dir, ["commit", "-q", "-m", "move on"]) |> ignore
  let (code, out, _) = run([
    "upstream", "diff", "--checkout", dir, "--rev", "HEAD",
  ])
  assert_eq(code, 0)
  assert_eq(field(out, "added"), ["skills/productivity/new-skill/SKILL.md"])
  assert_eq(field(out, "edited"), [
    "skills/engineering/tdd/mocking.md", "skills/misc/git-guardrails-claude-code/scripts/block-dangerous-git.sh",
  ])
  assert_eq(field(out, "removed"), ["skills/productivity/wait-what/SKILL.md"])
  assert_eq(field(out, "skills"), [
    "git-guardrails-claude-code", "new-skill", "tdd", "wait-what",
  ])
  assert_eq(field(out, "same"), false)
  // The older revision is still the pin.
  let (_, back, _) = run([
    "upstream", "diff", "--checkout", dir, "--rev", "HEAD~1",
  ])
  assert_eq(field(back, "same"), true)
}

///|
async test "upstream diff refuses a revision the checkout lacks, and no git" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([("x", "y\n")])
  let (code, out, _) = run([
    "upstream", "diff", "--checkout", dir, "--rev", "nosuch",
  ])
  assert_eq(code, 7)
  assert_eq(codes(out), ["bad_ref"])
  let (code, out, _) = run(
    ["upstream", "diff", "--checkout", dir],
    env=isolated(["/nonexistent"]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_git"])
}

///|
async test "coverage answers every pinned skill audited, each command it runs tested, exit 0" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, err) = run(["coverage"], env=isolated(["/nonexistent"]))
  assert_eq((code, err), (0, ""))
  assert_false(out.contains("\"faults\""), msg=out)
  guard field(out, "skills") is Array(skills) else { fail(out) }
  assert_eq(skills.length(), 40)
  let paths = skills.map(s => at(s, "path"))
  assert_eq(
    paths,
    @upstream.files
    .iter()
    .filter(f => f.path.has_suffix("/SKILL.md"))
    .map(f => Json::string(f.path))
    .collect(),
  )
  guard skills[0] is Object(first) &&
    first.get("steps") is Some(Array(steps)) &&
    steps.iter().any(s => at(s, "kind") == "run") else {
    fail(out)
  }
}

///|
async test "coverage refuses the inventory a test it names does not hold: coverage_gap, exit 9" {
  // The binary is held to the suite it was built with; this test asks the
  // same check a suite with no test of `grill next`.
  let names = test_names.filter(t => !t.has_prefix("grill next"))
  let report = @inventory.coverage(command_names(manual()), names)
  assert_eq(report.gaps.map(g => (g.kind, g.name)), [("untested", "grill next")])
  let answer = @core.Answer::Coverage(report)
  assert_eq(answer.exit_code().get(), 9)
  assert_eq(codes(ToJson::to_json(answer).stringify()), ["coverage_gap"])
}

///|
async test "the test names the binary carries are the suite's as its sources hold them" {
  @scratch.hold()
  defer @scratch.release()
  // `coverage` names the tests cmd/main/tests.mbt lists: never a stale list.
  // The fix: scripts/test-list.sh.
  // The script lists the sources git knows. A copy of the module that is no
  // checkout of its own (where turtles runs the suite for a mutant) has its
  // files listed against an empty repository of the test's.
  let ran = @process.run(
    "sh",
    [
      "-c",
      (
        #|GIT_CEILING_DIRECTORIES=$(dirname "$(pwd)") git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
        #|  git init -q "$1" && GIT_DIR="$1/.git" GIT_WORK_TREE=$(pwd) && export GIT_DIR GIT_WORK_TREE
        #|}
        #|exec sh scripts/test-names.sh
      ),
      "sh",
      scratch(),
    ],
    stdout=Collect,
    stderr=Collect,
  )
  let names = ran
    .stdout_text()
    .split("\n")
    .filter(l => l != "")
    .map(l => l.to_owned())
    .collect()
  assert_eq(test_names, names)
}
