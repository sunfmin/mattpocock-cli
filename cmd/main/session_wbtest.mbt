///|
/// A Claude Code session log entry at `time` carrying `message`'s content
/// parts, as one JSON line.
fn session_line(time : String, parts : Json) -> String {
  let entry : Json = {
    "type": "assistant",
    "timestamp": Json::string(time),
    "message": { "role": "assistant", "content": parts },
  }
  entry.stringify() + "\n"
}

///|
/// An isolated environment whose HOME holds the session logs `logs` (name,
/// text) of the directory `dir`, as Claude Code keeps them.
async fn session_home(
  dir : String,
  logs : Array[(String, String)],
) -> Map[String, String] {
  let env = isolated([])
  for log in logs {
    put(
      env["HOME"],
      ".claude/projects/" + @core.session_slug(dir) + "/" + log.0,
      log.1,
    )
  }
  env
}

///|
/// Two sessions of one directory: `early` on 2026-12-01, `late` on
/// 2026-12-13.
fn session_two() -> Array[(String, String)] {
  [
    (
      "early.jsonl",
      session_line("2026-12-01T09:00:00.000Z", []) +
      "not json\n" +
      session_line("2026-12-01T10:30:00.000Z", []),
    ),
    (
      "late.jsonl",
      session_line("2026-12-13T06:00:00.000Z", []) +
      session_line("2026-12-13T07:00:00.000Z", []) +
      session_line("2026-12-13T06:30:00.000Z", []),
    ),
  ]
}

///|
async test "session find answers the directory's session logs with their spans, the current one picked" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let env = session_home(dir, session_two())
  let (code, out, err) = run(["session", "find", "--dir", dir], env~)
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "agent"), "claude-code")
  let spans = items(field(out, "sessions")).map(s => {
    (str(at(s, "id")), str(at(s, "start")), str(at(s, "end")), at(s, "entries"))
  })
  assert_eq(spans, [
    ("early", "2026-12-01T09:00:00.000Z", "2026-12-01T10:30:00.000Z", 2),
    ("late", "2026-12-13T06:00:00.000Z", "2026-12-13T07:00:00.000Z", 3),
  ])
  assert_eq(items(field(out, "picked")).map(s => str(at(s, "id"))), ["late"])
  assert_true(
    str(at(items(field(out, "picked"))[0], "path")).has_suffix("/late.jsonl"),
  )
  // By id, and by date.
  let (_, out, _) = run(["session", "find", "--dir", dir, "--id", "ear"], env~)
  assert_eq(items(field(out, "picked")).map(s => str(at(s, "id"))), ["early"])
  let (code, out, _) = run(
    ["session", "find", "--dir", dir, "--date", "2026-12-01"],
    env~,
  )
  assert_eq(code, 0)
  assert_eq(items(field(out, "picked")).map(s => str(at(s, "id"))), ["early"])
}

///|
async test "session find refuses a directory with no logs, an id or date that picks none, and a bad date" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let (code, out, _) = run(["session", "find", "--dir", dir], env=isolated([]))
  assert_eq(code, 5)
  assert_eq(codes(out), ["not_configured"])
  let env = session_home(dir, session_two())
  let (code, out, _) = run(
    ["session", "find", "--dir", dir, "--id", "zz"],
    env~,
  )
  assert_eq(code, 5)
  assert_eq(codes(out), ["no_such_id"])
  let (code, out, _) = run(
    ["session", "find", "--dir", dir, "--date", "2026-11-01"],
    env~,
  )
  assert_eq(code, 5)
  assert_eq(codes(out), ["no_such_id"])
  let (code, out, _) = run(
    ["session", "find", "--dir", dir, "--date", "13/12/2026"],
    env~,
  )
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
/// A session whose tool calls return results of known sizes: two `Read`s
/// of 400 and 40 characters, one `Bash` of 1000 in parts, the Bash result
/// logged twice.
fn session_tools() -> String {
  let a = "a".repeat(400)
  let b = "b".repeat(40)
  let c = "c".repeat(600)
  let d = "d".repeat(400)
  session_line("2026-12-13T06:00:00.000Z", [
    {
      "type": "tool_use",
      "id": "t1",
      "name": "Read",
      "input": { "file_path": "a" },
    },
    {
      "type": "tool_use",
      "id": "t2",
      "name": "Bash",
      "input": { "command": "ls" },
    },
  ]) +
  session_line("2026-12-13T06:00:01.000Z", [
    { "type": "tool_result", "tool_use_id": "t1", "content": Json::string(a) },
    {
      "type": "tool_result",
      "tool_use_id": "t2",
      "content": [
        { "type": "text", "text": Json::string(c) },
        { "type": "text", "text": Json::string(d) },
      ],
    },
  ]) +
  session_line("2026-12-13T06:00:01.000Z", [
    {
      "type": "tool_result",
      "tool_use_id": "t2",
      "content": [{ "type": "text", "text": Json::string(c) }],
    },
  ]) +
  session_line("2026-12-13T06:00:02.000Z", [
    {
      "type": "tool_use",
      "id": "t3",
      "name": "Read",
      "input": { "file_path": "b" },
    },
  ]) +
  session_line("2026-12-13T06:00:03.000Z", [
    { "type": "tool_result", "tool_use_id": "t3", "content": Json::string(b) },
  ])
}

///|
async test "session costs answers the tool calls ranked by result size, grouped by tool, with estimated tokens" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let env = session_home(dir, [("s1.jsonl", session_tools())])
  let (code, out, err) = run(
    ["session", "costs", "--dir", dir, "--top", "2"],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "session"), "s1")
  assert_eq(field(out, "calls"), 3)
  assert_eq(field(out, "chars"), 1440)
  assert_eq(field(out, "tokens"), 360)
  assert_eq(field(out, "by_tool"), [
    { "tool": "Bash", "calls": 1, "chars": 1000, "tokens": 250 },
    { "tool": "Read", "calls": 2, "chars": 440, "tokens": 110 },
  ])
  assert_eq(
    items(field(out, "top")).map(c => (str(at(c, "id")), at(c, "chars"))),
    [("t2", 1000), ("t1", 400)],
  )
  // A log named by its path, read anywhere.
  let file = file_of(session_tools())
  let (code, out, _) = run(["session", "costs", "--file", file], env~)
  assert_eq(code, 0)
  assert_eq(field(out, "path"), Json::string(file))
  assert_eq(items(field(out, "top")).length(), 3)
}

///|
async test "session costs refuses a log that is not there and a top that is no number" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(
    ["session", "costs", "--file", scratch() + "/none.jsonl"],
    env=isolated([]),
  )
  assert_eq(code, 6)
  assert_eq(codes(out), ["unreadable"])
  let (code, out, _) = run(
    ["session", "costs", "--file", file_of(""), "--top", "many"],
    env=isolated([]),
  )
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
/// A JavaScript repository with check scripts, its pnpm lock, a husky hook
/// running lint and a CI workflow running the tests.
async fn checks_repo() -> String {
  let dir = scratch()
  put(
    dir,
    "package.json",
    (
      #|{"scripts": {"build": "tsc -b", "lint": "eslint .", "typecheck": "tsc --noEmit", "test": "vitest run", "test:e2e": "playwright test"}}
    ),
  )
  put(dir, "pnpm-lock.yaml", "lockfileVersion: 9\n")
  put(dir, ".husky/pre-commit", "pnpm lint\n")
  put(
    dir, ".github/workflows/ci.yml", "jobs:\n  test:\n    steps:\n      - run: pnpm install\n      - run: pnpm run test\n",
  )
  dir
}

///|
async test "checks inventory answers the check scripts, hooks and CI jobs, and no guardrail where none runs a check" {
  @scratch.hold()
  defer @scratch.release()
  let dir = checks_repo()
  let (code, out, err) = run(["checks", "inventory", "--dir", dir])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(
    items(field(out, "checks")).map(c => {
      (str(at(c, "name")), str(at(c, "kind")), str(at(c, "command")))
    }),
    [
      ("lint", "lint", "pnpm run lint"),
      ("test", "test", "pnpm run test"),
      ("test:e2e", "test", "pnpm run test:e2e"),
      ("typecheck", "typecheck", "pnpm run typecheck"),
    ],
  )
  assert_eq(field(out, "hooks"), [
    { "path": ".husky/pre-commit", "kind": "husky", "runs": ["lint"] },
  ])
  assert_eq(field(out, "ci"), [
    { "path": ".github/workflows/ci.yml", "runs": ["test"] },
  ])
  assert_eq(field(out, "guardrail"), true)
  assert_eq(field(out, "unwired"), ["typecheck"])
  assert_eq(field(out, "findings"), [])
  // A Rust repository whose CI only builds: no guardrail.
  let dir = scratch()
  put(dir, "Cargo.toml", "[package]\nname = \"x\"\n")
  put(dir, ".github/workflows/build.yml", "steps:\n  - run: cargo build\n")
  let (code, out, _) = run(["checks", "inventory", "--dir", dir])
  assert_eq(code, 0)
  assert_eq(items(field(out, "checks")).map(c => str(at(c, "command"))), [
    "cargo check", "cargo clippy", "cargo test",
  ])
  assert_eq(field(out, "guardrail"), false)
  assert_true(
    str(items(field(out, "findings"))[0]).has_prefix("no guardrail"),
    msg=out,
  )
}

///|
async test "checks inventory refuses a package.json that is not JSON, and a dir that is none" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "package.json", "{\"scripts\": ")
  let (code, out, _) = run(["checks", "inventory", "--dir", dir])
  assert_eq(code, 3)
  assert_eq(codes(out), ["bad_input"])
  let (code, out, _) = run(["checks", "inventory", "--dir", dir + "/missing"])
  assert_eq(code, 6)
  assert_eq(codes(out), ["unreadable"])
}

///|
/// A `pnpm` whose project's checks pass, but for a test of a `red` file.
async fn checks_pnpm() -> String {
  standin("pnpm", answers=[
    answer("run typecheck", out="ran run typecheck\n"),
    answer(
      "run test src/red.test.ts",
      out="ran run test src/red.test.ts\n",
      err="1 failed\n",
      exit=1,
    ),
    answer(
      "run test red.test.ts",
      out="ran run test red.test.ts\n",
      err="1 failed\n",
      exit=1,
    ),
    answer("*", out="ran\n"),
  ])
}

///|
async test "checks run answers a typecheck that passes and a single test file that fails as expected" {
  @scratch.hold()
  defer @scratch.release()
  let dir = checks_repo()
  let pnpm = checks_pnpm()
  let env = path_with([pnpm])
  let (code, out, err) = run(
    ["checks", "run", "--dir", dir, "--kind", "typecheck"],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "command"), "pnpm run typecheck")
  assert_eq(field(out, "passed"), true)
  assert_eq(field(out, "output"), "ran run typecheck")
  // Red before green: the new test fails, as it should.
  let (code, out, _) = run(
    [
      "checks", "run", "--dir", dir, "--file", "src/red.test.ts", "--expect", "fail",
    ],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "command"), "pnpm run test src/red.test.ts")
  assert_eq(field(out, "passed"), false)
  assert_eq(field(out, "exit"), 1)
  assert_eq(recorded(pnpm, "pnpm", "argv"), "run\ntest\nsrc/red.test.ts\n")
  // The whole suite, by name.
  let (code, out, _) = run(
    ["checks", "run", "--dir", dir, "--name", "test", "--expect", "pass"],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "expect"), "pass")
}

///|
async test "checks run refuses a test that passes when it should fail, a failing check, no package manager, and no such check" {
  @scratch.hold()
  defer @scratch.release()
  let dir = checks_repo()
  let env = path_with([checks_pnpm()])
  let (code, out, _) = run(
    [
      "checks", "run", "--dir", dir, "--file", "src/green.test.ts", "--expect", "fail",
    ],
    env~,
  )
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  assert_eq(field(out, "passed"), true)
  let (code, out, _) = run(
    ["checks", "run", "--dir", dir, "--file", "red.test.ts"],
    env~,
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["program_failed"])
  assert_eq(field(out, "output"), "ran run test red.test.ts\n1 failed")
  // No pnpm on PATH.
  let (code, out, _) = run(
    ["checks", "run", "--dir", dir, "--kind", "lint"],
    env=path_with([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
  let (code, out, _) = run(
    ["checks", "run", "--dir", dir, "--kind", "ci"],
    env~,
  )
  assert_eq(code, 5)
  assert_eq(codes(out), ["not_configured"])
  let (code, out, _) = run(["checks", "run", "--dir", dir], env~)
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
async test "steering measure answers the sizes of the repo and global steering files, flagging long coding standards" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "CLAUDE.md", "# Repo\n\nSee docs.\n")
  put(dir, "CODING_STANDARDS.md", "- rule\n".repeat(1001))
  let env = isolated([])
  put(env["HOME"], ".claude/CLAUDE.md", "12345678")
  let (code, out, err) = run(["steering", "measure", "--dir", dir], env~)
  assert_eq((code, err), (0, ""), msg=out)
  let files = items(field(out, "files"))
  assert_eq(files[0], {
    "path": Json::string(dir + "/CLAUDE.md"),
    "scope": "repo",
    "exists": true,
    "lines": 3,
    "chars": 18,
    "tokens": 5,
  })
  assert_eq(at(files[1], "exists"), false)
  assert_eq(at(files[2], "lines"), 1001)
  assert_eq(files[3], {
    "path": Json::string(env["HOME"] + "/.claude/CLAUDE.md"),
    "scope": "global",
    "exists": true,
    "lines": 1,
    "chars": 8,
    "tokens": 2,
  })
  assert_eq(at(files[4], "scope"), "global")
  assert_eq(items(field(out, "flags")).length(), 1)
  // Under 1,000 lines: no flag.
  put(dir, "CODING_STANDARDS.md", "- rule\n")
  let (_, out, _) = run(["steering", "measure", "--dir", dir], env~)
  assert_eq(field(out, "flags"), [])
}

///|
async test "steering measure refuses a dir that is none: unreadable, exit 6" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run([
    "steering",
    "measure",
    "--dir",
    scratch() + "/missing",
  ])
  assert_eq(code, 6)
  assert_eq(codes(out), ["unreadable"])
}

///|
async test "steering pointer answers the line appended to CLAUDE.md, else to an AGENTS.md it creates, previewed first" {
  @scratch.hold()
  defer @scratch.release()
  let line = "Packages are deep modules: see [src/packages/README.md](./src/packages/README.md) before adding or importing one."
  let dir = scratch()
  let (code, out, _) = run(["steering", "pointer", "--dir", dir, "--line", line])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "write"), false)
  assert_eq(text_of(dir, "AGENTS.md"), "")
  let (code, out, _) = run([
    "steering", "pointer", "--dir", dir, "--line", line, "--write",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(text_of(dir, "AGENTS.md"), line + "\n")
  assert_eq(field(out, "undo"), [Json::string("rm -- " + dir + "/AGENTS.md")])
  // CLAUDE.md is preferred, and a last line without its end is kept whole.
  put(dir, "CLAUDE.md", "# Repo")
  let (code, out, _) = run([
    "steering", "pointer", "--dir", dir, "--line", line, "--write",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "file"), Json::string(dir + "/CLAUDE.md"))
  assert_eq(text_of(dir, "CLAUDE.md"), "# Repo\n" + line + "\n")
}

///|
async test "steering pointer refuses a line already there, and no line" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "AGENTS.md", "# Agents\n\nSee docs/README.md first.\n")
  let (code, out, _) = run([
    "steering", "pointer", "--dir", dir, "--line", "See docs/README.md first.", "--write",
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  assert_eq(
    text_of(dir, "AGENTS.md"),
    "# Agents\n\nSee docs/README.md first.\n",
  )
  let (code, out, _) = run(["steering", "pointer", "--dir", dir])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
async test "handoff assemble answers the summary stamped and written to TMPDIR, its suggested skills kept or appended" {
  @scratch.hold()
  defer @scratch.release()
  let env = isolated([])
  let tmp = scratch()
  env["TMPDIR"] = tmp
  let summary = file_of(
    "# Login bug\n\nThe fix is half done.\n\n## Suggested skills\n\n- tdd\n",
  )
  let (code, out, err) = run(
    ["handoff", "assemble", "--summary", summary, "--name", "Login bug"],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "write"), false)
  let path = str(field(out, "path"))
  assert_true(path.has_prefix(tmp + "/handoff-login-bug-"), msg=path)
  assert_true(path.has_suffix(".md"))
  let (code, out, _) = run(
    [
      "handoff", "assemble", "--summary", summary, "--name", "Login bug", "--write",
    ],
    env~,
  )
  assert_eq(code, 0, msg=out)
  let path = str(field(out, "path"))
  let text = @fs.read_text(path)
  let written = str(field(out, "written_at"))
  assert_true(written.has_suffix(" UTC"), msg=written)
  assert_eq(
    text,
    "Written \{written}. Every claim below was true then but may have moved on: check any state (branches, PRs, issues) before acting on it.\n\n# Login bug\n\nThe fix is half done.\n\n## Suggested skills\n\n- tdd\n",
  )
  assert_eq(field(out, "undo"), [Json::string("rm -- " + path)])
  // No section in the summary: appended from `--skill`, read from stdin.
  let (code, out, _) = run(
    ["handoff", "assemble", "--skill", "diagnose", "--skill", "tdd"],
    env~,
    stdin=file_of("Half done.\n"),
  )
  assert_eq(code, 0, msg=out)
  let text = str(at(items(field(out, "changes"))[0], "text"))
  assert_true(
    text.has_suffix("Half done.\n\n## Suggested skills\n\n- diagnose\n- tdd\n"),
    msg=text,
  )
}

///|
async test "handoff assemble refuses a summary whose suggested skills are empty or missing: invalid, exit 3" {
  @scratch.hold()
  defer @scratch.release()
  let env = isolated([])
  env["TMPDIR"] = scratch()
  let (code, out, _) = run(
    ["handoff", "assemble", "--write"],
    env~,
    stdin=file_of("Done.\n\n## Suggested skills\n\n## Next\n"),
  )
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  let (code, out, _) = run(
    ["handoff", "assemble"],
    env~,
    stdin=file_of("Done.\n"),
  )
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  assert_eq(@fs.readdir(env["TMPDIR"]), [])
}

///|
/// A `claude` that answers `started` to a background agent's start.
async fn handoff_claude() -> String {
  standin("claude", answers=[answer("--bg *", out="started\n")])
}

///|
async test "handoff launch answers the command it runs, and runs claude only with --write, the file one argument" {
  @scratch.hold()
  defer @scratch.release()
  let claude = handoff_claude()
  let env = path_with([claude])
  let file = file_of("Fix `login` for $HOME users.\n")
  let dir = scratch()
  let (code, out, err) = run(
    [
      "handoff", "launch", "--file", file, "--name", "Fix login bug", "--dir", dir,
    ],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(
    field(out, "command"),
    Json::string("claude --bg --name 'Fix login bug' -- \"$(cat \{file})\""),
  )
  assert_eq(recorded(claude, "claude", "argv"), "")
  let (code, out, _) = run(
    [
      "handoff", "launch", "--file", file, "--name", "Fix login bug", "--dir", dir,
      "--write",
    ],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "out"), "started")
  assert_eq(
    recorded(claude, "claude", "argv"),
    "--bg\n--name\nFix login bug\n--\nFix `login` for $HOME users.\n\n",
  )
  assert_eq(
    @fs.realpath(recorded(claude, "claude", "pwd").trim(chars="\n").to_owned()),
    @fs.realpath(dir),
  )
}

///|
async test "handoff launch refuses without a name, without claude on PATH, and when claude fails" {
  @scratch.hold()
  defer @scratch.release()
  let file = file_of("Next steps.\n")
  let (code, out, _) = run(
    ["handoff", "launch", "--file", file],
    env=path_with([handoff_claude()]),
  )
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
  let (code, out, _) = run(
    ["handoff", "launch", "--file", file, "--name", "x", "--write"],
    env=path_with([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
  let fails = path_with([handoff_claude()])
  fails["TRUEFIT_FAULT"] = "fails"
  let (code, out, _) = run(
    ["handoff", "launch", "--file", file, "--name", "x", "--write"],
    env=fails,
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["program_failed"])
}

///|
let questionnaire_spec : String =
  #|{"title": "Launch capacity", "purpose": "We size the launch cluster.", "from": "Ana", "to": "Sam, SRE lead", "use": "They set the cluster size.",
  #| "context": "We launch in March.", "how_to_answer": "By Friday, ten minutes.",
  #| "themes": [{"heading": "Load", "questions": [{"question": "What load is the system expected to handle at launch?", "why": "it decides whether we provision for burst traffic now."}, "Which region serves most users?"]},
  #|            {"heading": "Budget", "questions": [{"question": "What is the monthly ceiling?"}]}]}

///|
async test "questionnaire assemble answers the template rendered to to-questionnaire-<slug>.md, previewed first" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let spec = file_of(questionnaire_spec)
  let (code, out, err) = run([
    "questionnaire", "assemble", "--dir", dir, "--spec", spec,
  ])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "write"), false)
  assert_eq(text_of(dir, "to-questionnaire-launch-capacity.md"), "")
  let (code, out, _) = run([
    "questionnaire", "assemble", "--dir", dir, "--spec", spec, "--write",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(
    field(out, "path"),
    Json::string(dir + "/to-questionnaire-launch-capacity.md"),
  )
  assert_eq(
    text_of(dir, "to-questionnaire-launch-capacity.md"),
    (
      #|## Launch capacity
      #|
      #|**Purpose:** We size the launch cluster.
      #|
      #|**From:** Ana, **To:** Sam, SRE lead, **How your answers will be used:** They set the cluster size.
      #|
      #|## Context
      #|
      #|We launch in March.
      #|
      #|## How to answer
      #|
      #|By Friday, ten minutes.
      #|
      #|## Load
      #|
      #|### What load is the system expected to handle at launch?
      #|
      #|_Why this matters: it decides whether we provision for burst traffic now._
      #|
      #|>
      #|
      #|### Which region serves most users?
      #|
      #|>
      #|
      #|## Budget
      #|
      #|### What is the monthly ceiling?
      #|
      #|>
      #|
      #|## Anything else?
      #|
      #|Anything we didn't ask that we should know?
      #|
      #|>
      #|
    ),
  )
  // Run again: the file holds it already, nothing to change.
  let (code, out, _) = run([
    "questionnaire", "assemble", "--dir", dir, "--spec", spec, "--write",
  ])
  assert_eq(code, 0, msg=out)
}

///|
async test "questionnaire assemble refuses a compound question, a spec missing fields, and a file with other text" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let compound = questionnaire_spec.replace(
    old="Which region serves most users?",
    new="Which region serves most users? and why?",
  )
  let (code, out, _) = run(
    ["questionnaire", "assemble", "--dir", dir, "--write"],
    stdin=file_of(compound),
  )
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  let (code, out, _) = run(
    ["questionnaire", "assemble", "--dir", dir],
    stdin=file_of("{\"title\": \"T\", \"themes\": []}"),
  )
  assert_eq(code, 3)
  assert_eq(codes(out).filter(c => c == "bad_input").length(), 7)
  put(dir, "to-questionnaire-launch-capacity.md", "mine\n")
  let (code, out, _) = run(
    ["questionnaire", "assemble", "--dir", dir, "--write"],
    stdin=file_of(questionnaire_spec),
  )
  assert_eq(code, 6)
  assert_eq(codes(out), ["would_overwrite"])
  assert_eq(text_of(dir, "to-questionnaire-launch-capacity.md"), "mine\n")
}

///|
async test "wizard scaffold answers the template copied with one empty stage, its library untouched, no secret handled" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let to = dir + "/scripts/setup.sh"
  let (code, out, err) = run([
    "wizard", "scaffold", "--to", to, "--title", "Acme setup",
  ])
  assert_eq((code, err), (0, ""), msg=out)
  assert_false(@fs.exists(to))
  let (code, out, _) = run([
    "wizard", "scaffold", "--to", to, "--title", "Acme setup", "--write",
  ])
  assert_eq(code, 0, msg=out)
  let text = @fs.read_text(to)
  let template = @core.pinned("engineering/wizard/template.sh")
  assert_eq(@core.wizard_library(text), @core.wizard_library(template))
  let stages = text[text.find("run_wizard() {").unwrap():].to_owned()
  assert_true(stages.contains("banner \"Acme setup\""), msg=stages)
  assert_true(stages.contains("stage \"Acme setup: first step\""), msg=stages)
  for secret in ["ask_secret", "write_env", "set_secret", ".env", "Stripe"] {
    assert_false(stages.contains(secret), msg=secret)
  }
  assert_eq(field(out, "undo"), [Json::string("rm -- " + to)])
  // It passes its own check.
  let (code, out, _) = run(["wizard", "check", "--file", to], env=path_with([]))
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "library"), "identical")
}

///|
async test "wizard scaffold refuses a target that is there, and no target" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "setup.sh", "echo mine\n")
  let (code, out, _) = run([
    "wizard",
    "scaffold",
    "--to",
    dir + "/setup.sh",
    "--write",
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  assert_eq(text_of(dir, "setup.sh"), "echo mine\n")
  let (code, out, _) = run(["wizard", "scaffold"])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
/// A wizard scaffolded into a scratch directory: its path.
async fn wizard_script() -> String {
  let to = scratch() + "/wizard.sh"
  let (code, out, _) = run(["wizard", "scaffold", "--to", to, "--write"])
  assert_eq(code, 0, msg=out)
  to
}

///|
async test "wizard check answers bash -n, shellcheck absent or clean, the library and stage count, and chmod +x with --write" {
  @scratch.hold()
  defer @scratch.release()
  let file = wizard_script()
  let (code, out, err) = run(
    ["wizard", "check", "--file", file],
    env=path_with([]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "bash_n"), "ok")
  assert_eq(field(out, "shellcheck"), "absent")
  assert_eq(field(out, "library"), "identical")
  assert_eq(field(out, "total_stages"), 1)
  assert_eq(field(out, "stage_calls"), 1)
  assert_eq(field(out, "executable"), false)
  assert_false(@fs.can_execute(file))
  let (code, out, _) = run(
    ["wizard", "check", "--file", file, "--write"],
    env=path_with([standin("shellcheck")]),
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "shellcheck"), "clean")
  assert_eq(field(out, "changed"), true)
  assert_true(@fs.can_execute(file))
  assert_eq(field(out, "undo"), [Json::string("chmod -x " + file)])
}

///|
async test "wizard check refuses an edited library, a wrong stage count, a syntax error, shellcheck's findings, and no bash" {
  @scratch.hold()
  defer @scratch.release()
  let file = wizard_script()
  let text = @fs.read_text(file)
  put(
    "/",
    file[1:].to_owned(),
    text
    .replace(old="TOTAL_STAGES=1\n", new="TOTAL_STAGES=2\n")
    .replace(old="say()  {", new="say() {"),
  )
  let (code, out, _) = run(
    ["wizard", "check", "--file", file, "--write"],
    env=path_with([]),
  )
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid", "invalid"])
  assert_eq(field(out, "library"), "differs")
  assert_eq(field(out, "total_stages"), 2)
  assert_eq(field(out, "changed"), false)
  assert_false(@fs.can_execute(file))
  // A syntax error.
  put("/", file[1:].to_owned(), text + "if then\n")
  let (code, out, _) = run(
    ["wizard", "check", "--file", file],
    env=path_with([]),
  )
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  assert_eq(field(out, "bash_n"), "failed")
  // shellcheck finds issues.
  put("/", file[1:].to_owned(), text)
  let findings = path_with([standin("shellcheck")])
  findings["TRUEFIT_FAULT"] = "findings"
  let (code, out, _) = run(["wizard", "check", "--file", file], env=findings)
  assert_eq(code, 8)
  assert_eq(codes(out), ["found"])
  assert_true(str(field(out, "shellcheck_output")).contains("SC2086"), msg=out)
  // No bash on PATH.
  let (code, out, _) = run(
    ["wizard", "check", "--file", file],
    env=isolated(["/nonexistent"]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
}

///|
/// A wiki whose index links every page, each page linked from another,
/// every claim dated.
async fn wiki_clean() -> String {
  let dir = scratch()
  put(
    dir, "index.md", "# Index\n\n## Decisions\n\n- [Auth](decisions/auth.md): how login is decided\n- [[billing]]: the billing subsystem\n",
  )
  put(
    dir, "decisions/auth.md", "# Auth\n\nOn 2026-10-13, Matt decided sessions last a day. See [billing](../billing.md#top).\n\n```\nlogin is `now` fine\n```\n",
  )
  put(
    dir, "billing.md", "# Billing\n\nAs of `mattpocock/skills@abc1234`, `retro` loads\n`writing-for-agents` in step 1. Related: [auth](decisions/auth.md), [site](https://example.com).\n",
  )
  dir
}

///|
async test "wiki lint answers a wiki whose index links every page, with no orphan, broken link or undated claim" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, err) = run(["wiki", "lint", "--dir", wiki_clean()])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(@json.parse(out), {
    "pages": 3,
    "index": true,
    "missing_from_index": [],
    "orphans": [],
    "broken": [],
    "undated": [],
  })
}

///|
async test "wiki lint refuses pages missing from the index, orphans, broken links and undated claims: found, exit 8" {
  @scratch.hold()
  defer @scratch.release()
  let dir = wiki_clean()
  put(
    dir, "loose.md", "# Loose\n\nThe `login` handler currently retries twice. It is fine now.\nThe cache `ttl` is\nten minutes. On 2026-11-01 the `ttl` is five. See [gone](gone.md).\n",
  )
  let (code, out, _) = run(["wiki", "lint", "--dir", dir])
  assert_eq(code, 8)
  assert_eq(codes(out), ["found", "found", "found", "found"])
  assert_eq(field(out, "missing_from_index"), ["loose.md"])
  assert_eq(field(out, "orphans"), ["loose.md"])
  assert_eq(field(out, "broken"), [{ "page": "loose.md", "link": "gone.md" }])
  assert_eq(
    items(field(out, "undated")).map(u => {
      (at(u, "line"), str(at(u, "sentence")))
    }),
    [
      (3, "The `login` handler currently retries twice."),
      (3, "It is fine now."),
      (3, "The cache `ttl` is ten minutes."),
    ],
  )
  // No pages, and no directory.
  let (code, out, _) = run(["wiki", "lint", "--dir", scratch()])
  assert_eq(code, 5)
  assert_eq(codes(out), ["not_configured"])
  let (code, out, _) = run(["wiki", "lint", "--dir", scratch() + "/none"])
  assert_eq(code, 6)
  assert_eq(codes(out), ["unreadable"])
}
