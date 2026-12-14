///|
/// What a stand-in answers a call whose words, joined by spaces, match
/// `when`, a shell `case` pattern: the world a test gives it.
struct Answer {
  when : String
  out : String
  err : String
  exit : Int32
}

///|
fn answer(
  when : String,
  out~ : String = "",
  err~ : String = "",
  exit~ : Int32 = 0,
) -> Answer {
  { when, out, err, exit, }
}

///|
/// A directory holding the stand-in of the program `name`, linked from
/// tests/standins/, where truefit.toml holds each to its real program. It
/// answers first from `answers`, then as its program does
/// (tests/lib/standin.sh); `recorded` reads what it was asked.
async fn standin(name : String, answers~ : Array[Answer] = []) -> String {
  let dir = scratch()
  @process.run("ln", [
    "-s",
    @fs.realpath("tests/standins/" + name),
    dir + "/" + name,
  ])
  |> ignore
  let table = dir + "/" + name + ".answers"
  @fs.mkdir(table)
  for i, a in answers {
    let entry = table + "/\{100 + i}"
    @fs.write_text(entry + ".when", a.when, create_mode=CreateOrTruncate)
    @fs.write_text(entry + ".out", a.out, create_mode=CreateOrTruncate)
    @fs.write_text(entry + ".err", a.err, create_mode=CreateOrTruncate)
    @fs.write_text(entry + ".exit", "\{a.exit}", create_mode=CreateOrTruncate)
  }
  dir
}

///|
/// What the stand-in `name` linked in `dir` recorded of its calls: `calls`
/// (each call's words on a line), `argv` (the last call's, one a line) or
/// `pwd`; empty when it was not run.
async fn recorded(dir : String, name : String, record : String) -> String {
  text_of(dir, name + ".answers/" + record)
}

///|
/// A directory holding `name`, a shell script running `body`: a program of
/// the person's own (the command `--exports` or `--check` gives), which no
/// real program answers for.
async fn fake(name : String, body : String) -> String {
  let dir = scratch()
  let path = dir + "/" + name
  @fs.write_text(
    path,
    "#!/bin/sh\n" + body + "\n",
    create_mode=CreateOrTruncate,
  )
  @fs.chmod(path, 0o755)
  dir
}

///|
/// A PATH of `dirs`, then git's and the system's: what a stand-in needs.
async fn path_with(dirs : Array[String]) -> Map[String, String] {
  isolated(dirs + [git_dir(), "/bin", "/usr/bin"])
}

///|
/// The text of `dir/path`; empty when it is not there.
async fn text_of(dir : String, path : String) -> String {
  @fs.read_text(dir + "/" + path) catch {
    _ => ""
  }
}

///|
/// A repository configured by `setup write` for `tracker`.
async fn configured(tracker : String, labels? : String) -> String {
  let dir = scratch()
  put(dir, "CLAUDE.md", "# Project\n")
  let args = ["setup", "write", "--dir", dir, "--tracker", tracker, "--write"]
  let args = match labels {
    Some(l) => args + ["--labels", l]
    None => args
  }
  let (code, out, _) = run(args)
  assert_eq(code, 0, msg=out)
  dir
}

///|
async test "setup check answers the tracker, labels and layout a configured repo holds" {
  @scratch.hold()
  defer @scratch.release()
  let dir = configured("github", labels="needs-triage=bug:triage")
  let (code, out, err) = run([
    "setup", "check", "--dir", dir, "--need", "labels",
  ])
  assert_eq((code, err), (0, ""))
  assert_eq(@json.parse(out), {
    "tracker": "github",
    "tracker_doc": true,
    "pr_surface": false,
    "labels": {
      "needs-triage": "bug:triage",
      "needs-info": "needs-info",
      "ready-for-agent": "ready-for-agent",
      "ready-for-human": "ready-for-human",
      "wontfix": "wontfix",
    },
    "layout": "single",
    "domain_doc": true,
    "agent_skills": "CLAUDE.md",
  })
  // Wayfinder falls back to local markdown where nothing is configured.
  let (code, out, _) = run([
    "setup",
    "check",
    "--dir",
    scratch(),
    "--default",
    "local",
  ])
  assert_eq(code, 0)
  assert_eq(field(out, "tracker"), "local")
}

///|
async test "setup check refuses a repo with no tracker doc, and labels it needs: not_configured, exit 5" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(["setup", "check", "--dir", scratch()])
  assert_eq(code, 5)
  assert_eq(codes(out), ["not_configured"])
  assert_true(out.contains("run /setup-matt-pocock-skills"), msg=out)
  let dir = configured("local")
  let (code, out, _) = run([
    "setup", "check", "--dir", dir, "--need", "tracker", "--need", "labels",
  ])
  assert_eq(code, 5)
  assert_true(out.contains("triage-labels.md"), msg=out)
}

///|
async test "setup explore answers the remote's host and what the repo holds, with git and without" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([("CONTEXT.md", "# Ctx\n"), ("docs/adr/0001-a.md", "# A\n")])
  git(dir, ["remote", "add", "origin", "https://gitlab.example.com/a/b.git"])
  |> ignore
  put(dir, "src/billing/docs/adr/0001-b.md", "# B\n")
  let env = path_with([])
  put(env["HOME"], ".claude/skills/triage/SKILL.md", "x")
  let (code, out, err) = run(["setup", "explore", "--dir", dir], env~)
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "remotes"), [
    {
      "name": "origin",
      "url": "https://gitlab.example.com/a/b.git",
      "host": "gitlab",
    },
  ])
  assert_eq(field(out, "legacy"), ["CONTEXT.md"])
  assert_eq(field(out, "adr_dirs"), ["docs/adr", "src/billing/docs/adr"])
  assert_eq(field(out, "triage_installed"), true)
  assert_eq(at(field(out, "recommend"), "tracker"), "gitlab")
  assert_eq(at(field(out, "recommend"), "layout"), "single")
  assert_eq(at(field(out, "recommend"), "offer_migrate"), true)
  // No git on PATH: the rest is still read.
  let (code, out, _) = run(
    ["setup", "explore", "--dir", dir, "--contexts", "3"],
    env=isolated(["/nonexistent"]),
  )
  assert_eq(code, 0)
  assert_eq(field(out, "git"), false)
  assert_eq(field(out, "remotes"), [])
  assert_eq(field(out, "triage_installed"), false)
  assert_eq(at(field(out, "recommend"), "section_b"), false)
  assert_eq(at(field(out, "recommend"), "layout"), "multi")
}

///|
async test "setup explore refuses a context count that is no number: usage, exit 2" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run([
    "setup",
    "explore",
    "--dir",
    scratch(),
    "--contexts",
    "many",
  ])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
async test "setup write answers drafts, then writes them; run again, it changes nothing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(
    dir, "AGENTS.md", "# Agents\n\n## Agent skills\n\nold\n\n## Kept\n\nmine\n",
  )
  let args = ["setup", "write", "--dir", dir, "--tracker", "gitlab"]
  let (code, out, _) = run(args)
  assert_eq(code, 0)
  assert_eq(field(out, "write"), false)
  assert_eq(items(field(out, "changes")).map(c => str(at(c, "action"))), [
    "edit", "create", "create",
  ])
  assert_eq(text_of(dir, "docs/agents/issue-tracker.md"), "")
  let (code, out, _) = run(args + ["--write"])
  assert_eq(code, 0)
  assert_eq(field(out, "changed"), true)
  let agents = text_of(dir, "AGENTS.md")
  assert_true(agents.contains("## Kept\n\nmine\n"), msg=agents)
  assert_false(agents.contains("old"), msg=agents)
  assert_true(
    agents.contains(
      "Write merge request (MR) descriptions with the `pr` skill.",
    ),
    msg=agents,
  )
  assert_false(agents.contains("### Triage labels"), msg=agents)
  assert_false(@fs.exists(dir + "/CLAUDE.md"))
  assert_eq(
    text_of(dir, "docs/agents/issue-tracker.md"),
    @core.pinned("engineering/setup-matt-pocock-skills/issue-tracker-gitlab.md"),
  )
  let (_, again, _) = run(args + ["--write"])
  assert_eq(field(again, "changes"), [])
  // Its undo takes every file back.
  for line in items(field(out, "undo")) {
    let _ = @process.run("/bin/sh", ["-c", str(line)])
  }
  assert_eq(
    text_of(dir, "AGENTS.md"),
    "# Agents\n\n## Agent skills\n\nold\n\n## Kept\n\nmine\n",
  )
  assert_false(@fs.exists(dir + "/docs/agents/domain.md"))
}

///|
async test "setup write refuses an other tracker, and neither steering file without --file" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let (code, out, _) = run([
    "setup", "write", "--dir", dir, "--tracker", "local",
  ])
  assert_eq(code, 2)
  assert_true(out.contains("ask the person which to create"), msg=out)
  put(dir, "CLAUDE.md", "# P\n")
  let (code, out, _) = run([
    "setup", "write", "--dir", dir, "--tracker", "other", "--write",
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  assert_eq(text_of(dir, "CLAUDE.md"), "# P\n")
}

///|
async test "setup remote answers the commands it runs, wires origin and checks gh sees it" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let url = "https://github.com/someone/project"
  let (code, out, _) = run(["setup", "remote", "--dir", dir, "--url", url])
  assert_eq(code, 0)
  assert_eq(field(out, "commands"), [
    "git init", "git remote add origin https://github.com/someone/project",
  ])
  assert_false(@fs.exists(dir + "/.git"))
  let gh = standin("gh", answers=[answer("*", out="name: someone/project\n")])
  let (code, out, err) = run(
    ["setup", "remote", "--dir", dir, "--url", url, "--write"],
    env=path_with([gh]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "view"), "name: someone/project")
  assert_eq(git(dir, ["remote", "get-url", "origin"]), url + "\n")
}

///|
async test "setup remote refuses an origin elsewhere, and gh missing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([("a", "a")])
  git(dir, ["remote", "add", "origin", "https://github.com/other/thing"])
  |> ignore
  let (code, out, _) = run([
    "setup", "remote", "--dir", dir, "--url", "https://github.com/me/mine",
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  let fresh = repo([("a", "a")])
  let (code, out, _) = run(
    [
      "setup", "remote", "--dir", fresh, "--url", "https://github.com/me/mine", "--write",
    ],
    env=path_with([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
}

///|
async test "setup migrate answers the git mv and the domain doc rewritten" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([
    ("CONTEXT.md", "# Ctx\n"),
    ("docs/agents/domain.md", "Read `CONTEXT.md` or `CONTEXT-MAP.md`.\n"),
  ])
  let (code, out, _) = run(["setup", "migrate", "--dir", dir])
  assert_eq(code, 0)
  assert_eq(field(out, "moves"), ["git mv CONTEXT.md GLOSSARY.md"])
  assert_true(@fs.exists(dir + "/CONTEXT.md"))
  let (code, out, _) = run(["setup", "migrate", "--dir", dir, "--write"])
  assert_eq(code, 0, msg=out)
  assert_true(@fs.exists(dir + "/GLOSSARY.md"))
  assert_eq(
    text_of(dir, "docs/agents/domain.md"),
    "Read `GLOSSARY.md` or `GLOSSARY-MAP.md`.\n",
  )
  assert_eq(items(field(out, "undo")).length(), 2)
}

///|
async test "setup migrate refuses a target that exists: conflict, exit 5" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([("CONTEXT.md", "# Old\n"), ("GLOSSARY.md", "# New\n")])
  let (code, out, _) = run(["setup", "migrate", "--dir", dir, "--write"])
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  assert_true(@fs.exists(dir + "/CONTEXT.md"))
}

///|
async test "setup labels answers the labels gh lacks and the lines that create them" {
  @scratch.hold()
  defer @scratch.release()
  let dir = configured("github", labels="default")
  let gh = standin("gh", answers=[
    answer("*", out="needs-triage\nbug\nwontfix\n"),
  ])
  let (code, out, err) = run(
    ["setup", "labels", "--dir", dir],
    env=path_with([gh]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "missing"), [
    "needs-info", "ready-for-agent", "ready-for-human",
  ])
  assert_eq(field(out, "commands"), [
    "gh label create needs-info", "gh label create ready-for-agent", "gh label create ready-for-human",
  ])
}

///|
async test "setup labels refuses a local tracker, and gh missing" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run([
    "setup",
    "labels",
    "--dir",
    configured("local", labels="default"),
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  let (code, out, _) = run(
    ["setup", "labels", "--dir", configured("github", labels="default")],
    env=path_with([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
}

///|
/// The JSON list `json` holds; none when it is not one.
fn items(json : Json) -> Array[Json] {
  match json {
    Array(items) => items
    _ => []
  }
}

///|
/// The string `json` holds; empty when it is not one.
fn str(json : Json) -> String {
  match json {
    String(s) => s
    _ => ""
  }
}
