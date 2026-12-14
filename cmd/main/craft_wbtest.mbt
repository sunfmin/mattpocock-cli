///|
async test "guardrails install answers the hook and its entry, writes them once, keeping other settings" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(
    dir, ".claude/settings.json", "{\"model\": \"opus\", \"hooks\": {\"Stop\": []}}\n",
  )
  let args = [
    "guardrails", "install", "--scope", "project", "--dir", dir, "--block", "rm -rf",
    "--unblock", "reset --hard", "--unblock", "nothing here",
  ]
  let (code, out, err) = run(args)
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "write"), false)
  assert_false(@fs.exists(dir + "/.claude/hooks/block-dangerous-git.sh"))
  assert_eq(field(out, "absent"), ["nothing here"])
  let (code, out, _) = run(args + ["--write"])
  assert_eq(code, 0, msg=out)
  let script = text_of(dir, ".claude/hooks/block-dangerous-git.sh")
  assert_true(script.contains("  \"rm -rf\"\n)"), msg=script)
  assert_false(script.contains("  \"reset --hard\"\n"), msg=script)
  assert_true(script.contains("  \"git reset --hard\"\n"), msg=script)
  assert_true(@fs.can_execute(dir + "/.claude/hooks/block-dangerous-git.sh"))
  let settings = @json.parse(text_of(dir, ".claude/settings.json"))
  assert_eq(at(settings, "model"), "opus")
  assert_eq(at(at(settings, "hooks"), "Stop"), [])
  assert_eq(at(at(settings, "hooks"), "PreToolUse"), [
    {
      "matcher": "Bash",
      "hooks": [
        {
          "type": "command",
          "command": "\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/block-dangerous-git.sh",
        },
      ],
    },
  ])
  // Again: nothing to change, no entry twice.
  let (code, again, _) = run(args + ["--write"])
  assert_eq(code, 0)
  assert_eq(field(again, "changes"), [])
  // Global: under the isolated HOME.
  let env = path_with([])
  let (code, out, _) = run(
    ["guardrails", "install", "--scope", "global", "--write"],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "command"), "~/.claude/hooks/block-dangerous-git.sh")
  assert_eq(
    text_of(env["HOME"], ".claude/hooks/block-dangerous-git.sh"),
    @core.guardrails_script(),
  )
  // Its undo takes both files back.
  for line in items(field(out, "undo")) {
    let _ = @process.run("/bin/sh", ["-c", str(line)])
  }
  assert_false(@fs.exists(env["HOME"] + "/.claude/settings.json"))
}

///|
async test "guardrails install refuses a settings file that is not JSON, and no scope" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, ".claude/settings.json", "{ not json")
  let (code, out, _) = run([
    "guardrails", "install", "--scope", "project", "--dir", dir, "--write",
  ])
  assert_eq(code, 3, msg=out)
  assert_eq(codes(out), ["bad_input"])
  assert_false(@fs.exists(dir + "/.claude/hooks/block-dangerous-git.sh"))
  let (code, out, _) = run(["guardrails", "install", "--dir", dir])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
  let (code, out, _) = run([
    "guardrails",
    "install",
    "--scope",
    "project",
    "--dir",
    scratch(),
    "--block",
    "a\"b",
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
}

///|
async test "guardrails verify answers the hook blocked a push, with jq on PATH" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let (code, _, _) = run([
    "guardrails", "install", "--scope", "project", "--dir", dir, "--write",
  ])
  assert_eq(code, 0)
  let (code, out, err) = run(
    ["guardrails", "verify", "--scope", "project", "--dir", dir],
    env=path_with([standin("jq")]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "blocked"), true)
  assert_eq(field(out, "exit"), 2)
  assert_eq(field(out, "jq"), "jq-1.7.1")
  assert_eq(field(out, "registered"), true)
  assert_true(str(field(out, "stderr")).has_prefix("BLOCKED"), msg=out)
}

///|
async test "guardrails verify refuses without jq, without a script, and a script that lets a push through" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let (code, out, _) = run([
    "guardrails", "verify", "--scope", "project", "--dir", dir,
  ])
  assert_eq(code, 5, msg=out)
  assert_eq(codes(out), ["not_ready"])
  let _ = run([
    "guardrails", "install", "--scope", "project", "--dir", dir, "--write",
  ])
  let (code, out, _) = run(
    ["guardrails", "verify", "--scope", "project", "--dir", dir],
    env=isolated(["/nonexistent"]),
  )
  assert_eq(code, 7, msg=out)
  assert_eq(codes(out), ["no_program"])
  let _ = run([
    "guardrails", "install", "--scope", "project", "--dir", dir, "--unblock", "git push",
    "--write",
  ])
  let (code, out, _) = run(
    ["guardrails", "verify", "--scope", "project", "--dir", dir],
    env=path_with([standin("jq")]),
  )
  assert_eq(code, 7, msg=out)
  assert_eq(codes(out), ["program_failed"])
}

///|
let craft_user_test : String =
  #|import { it } from "vitest";
  #|import { type Request as Req } from "./types";
  #|
  #|it("gets user by id", () => {
  #|  getUser({ body: { id: "123" } } as Request);
  #|  getUser({ body: { id: 123 } } as unknown as Request); // wrong on purpose
  #|  const xs = [1, 2] as const;
  #|  const r = makeReq().with(a[0]) as Req;
  #|  const n = foo as any;
  #|});

///|
async test "shoehorn find answers the test files' lines with an as assertion" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "src/user.test.ts", craft_user_test)
  put(dir, "src/user.ts", "export const a = b as Request;\n")
  put(dir, "node_modules/x/y.test.ts", "a as B\n")
  let (code, out, err) = run(["shoehorn", "find", "--dir", dir])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "count"), 4)
  let files = items(field(out, "files"))
  assert_eq(files.map(f => str(at(f, "path"))), ["src/user.test.ts"])
  assert_eq(items(at(files[0], "lines")).map(l => at(l, "line")), [2, 5, 6, 8])
}

///|
async test "shoehorn find refuses a dir that is no directory: unreadable, exit 6" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(["shoehorn", "find", "--dir", scratch() + "/nothing"])
  assert_eq(code, 6)
  assert_eq(codes(out), ["unreadable"])
}

///|
async test "shoehorn migrate answers fromPartial and fromAny rewrites and the import, then writes them" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "src/user.test.ts", craft_user_test)
  let (code, out, err) = run(["shoehorn", "migrate", "--dir", dir])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(text_of(dir, "src/user.test.ts"), craft_user_test)
  assert_eq(items(field(out, "rewrites")).map(r => str(at(r, "after"))), [
    "fromPartial({ body: { id: \"123\" } })", "fromAny({ body: { id: 123 } })", "fromPartial(makeReq().with(a[0]))",
  ])
  assert_eq(items(field(out, "skipped")).map(r => at(r, "line")), [9])
  let (code, _, _) = run([
    "shoehorn", "migrate", "--dir", dir, "--file", "src/user.test.ts", "--write",
  ])
  assert_eq(code, 0)
  assert_eq(
    text_of(dir, "src/user.test.ts"),
    (
      #|import { fromPartial, fromAny } from "@total-typescript/shoehorn";
      #|import { it } from "vitest";
      #|import { type Request as Req } from "./types";
      #|
      #|it("gets user by id", () => {
      #|  getUser(fromPartial({ body: { id: "123" } }));
      #|  getUser(fromAny({ body: { id: 123 } })); // wrong on purpose
      #|  const xs = [1, 2] as const;
      #|  const r = fromPartial(makeReq().with(a[0]));
      #|  const n = foo as any;
      #|});
    ),
  )
  // A shoehorn import already there is merged into.
  put(
    dir, "b.spec.ts", "import { fromExact } from '@total-typescript/shoehorn';\nf(x as T);\n",
  )
  let (_, _, _) = run([
    "shoehorn", "migrate", "--dir", dir, "--file", "b.spec.ts", "--write",
  ])
  assert_eq(
    text_of(dir, "b.spec.ts"),
    "import { fromExact, fromPartial } from '@total-typescript/shoehorn';\nf(fromPartial(x));\n",
  )
}

///|
async test "shoehorn migrate refuses a production file: test code only" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "src/user.ts", "export const a = b as Request;\n")
  let (code, out, _) = run([
    "shoehorn", "migrate", "--dir", dir, "--file", "src/user.ts", "--write",
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  assert_eq(text_of(dir, "src/user.ts"), "export const a = b as Request;\n")
}

///|
let craft_plan : String =
  #|{"sections": [{"number": 5, "name": "memory-skill-building", "exercises": [
  #|  {"number": 1, "name": "introduction-to-memory", "title": "Introduction to Memory"},
  #|  {"number": 2, "name": "short-term-memory", "variants": ["explainer", "problem", "solution"]}
  #|]}]}

///|
async test "exercises scaffold answers the stub readmes of a plan, writes and commits them" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([("README.md", "# Course\n")])
  let plan = file_of(craft_plan)
  let (code, out, err) = run([
    "exercises", "scaffold", "--dir", dir, "--plan", plan,
  ])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "readmes"), [
    "exercises/05-memory-skill-building/05.01-introduction-to-memory/explainer/readme.md",
    "exercises/05-memory-skill-building/05.02-short-term-memory/explainer/readme.md",
    "exercises/05-memory-skill-building/05.02-short-term-memory/problem/readme.md",
    "exercises/05-memory-skill-building/05.02-short-term-memory/solution/readme.md",
  ])
  assert_false(@fs.exists(dir + "/exercises"))
  let env = path_with([])
  env["GIT_AUTHOR_NAME"] = "A"
  env["GIT_AUTHOR_EMAIL"] = "a@example.com"
  env["GIT_COMMITTER_NAME"] = "A"
  env["GIT_COMMITTER_EMAIL"] = "a@example.com"
  let (code, out, _) = run(
    [
      "exercises", "scaffold", "--dir", dir, "--plan", plan, "--commit", "--write",
    ],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(
    text_of(
      dir, "exercises/05-memory-skill-building/05.02-short-term-memory/problem/readme.md",
    ),
    "# Short term memory\n\nDescription here\n",
  )
  assert_eq(git(dir, ["log", "--format=%s", "-1"]), "Scaffold exercise stubs\n")
  // Run again: nothing to make, nothing to commit.
  let (code, again, _) = run(
    [
      "exercises", "scaffold", "--dir", dir, "--plan", plan, "--commit", "--write",
    ],
    env~,
  )
  assert_eq(code, 0)
  assert_eq(field(again, "changes"), [])
  assert_eq(field(again, "commands"), [])
}

///|
async test "exercises scaffold refuses names not in dash-case, numbers out of sequence and .gitkeep" {
  @scratch.hold()
  defer @scratch.release()
  let plan = file_of(
    (
      #|{"sections": [{"number": 1, "name": "Retrieval", "exercises": [
      #|  {"number": 1, "name": "bm25"},
      #|  {"number": 3, "name": "rerank", "variants": [".gitkeep"]}
      #|]}]}
    ),
  )
  let dir = scratch()
  let (code, out, _) = run([
    "exercises", "scaffold", "--dir", dir, "--plan", plan, "--write",
  ])
  assert_eq(code, 3, msg=out)
  assert_eq(codes(out), ["invalid", "invalid", "invalid"])
  assert_false(@fs.exists(dir + "/exercises"))
  let (code, out, _) = run([
    "exercises",
    "scaffold",
    "--dir",
    dir,
    "--plan",
    file_of("[]"),
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), ["bad_input"])
}

///|
/// A `pnpm` whose course's lint (`ai-hero-cli internal lint`, a bin of the
/// course's) answers `out` and `err` and exits `exit`.
async fn craft_pnpm(
  out~ : String,
  err~ : String = "",
  exit~ : Int32 = 0,
) -> String {
  standin("pnpm", answers=[
    answer("ai-hero-cli internal lint", out~, err~, exit~),
  ])
}

///|
async test "exercises lint answers a pass, and a failure by rule" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let (code, out, err) = run(
    ["exercises", "lint", "--dir", dir],
    env=path_with([craft_pnpm(out="all good\n")]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "passed"), true)
  let (code, out, _) = run(
    ["exercises", "lint", "--dir", dir],
    env=path_with([
      craft_pnpm(
        out="exercises/01-a/01.01-b/problem/.gitkeep: .gitkeep files are not allowed\nexercises/01-a/01.02-c/explainer/readme.md: broken link ./x.md\n",
        err="exercises/01-a/01.03-d/problem/.gitkeep: .gitkeep found\n",
        exit=1,
      ),
    ]),
  )
  assert_eq(code, 8, msg=out)
  assert_eq(codes(out), ["found"])
  let failures = items(field(out, "failures"))
  assert_eq(failures.map(f => str(at(f, "rule"))), [
    "No `.gitkeep` files", "No broken links in readmes",
  ])
  assert_eq(at(failures[0], "count"), 2)
}

///|
async test "exercises lint refuses without pnpm: no_program, exit 7" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(
    ["exercises", "lint", "--dir", scratch()],
    env=path_with([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
}

///|
async test "exercises renumber answers the git mv lines, shifts the siblings, then lints" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([
    ("exercises/01-retrieval/01.01-intro/explainer/readme.md", "# I\n"),
    ("exercises/01-retrieval/01.02-bm25/explainer/readme.md", "# B\n"),
    ("exercises/01-retrieval/01.03-embeddings/explainer/readme.md", "# E\n"),
  ])
  let (code, out, err) = run([
    "exercises", "renumber", "--dir", dir, "--from", "01.03", "--to", "01.01", "--shift",
  ])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "moves"), [
    "git mv exercises/01-retrieval/01.03-embeddings exercises/01-retrieval/.renumber-embeddings",
    "git mv exercises/01-retrieval/01.02-bm25 exercises/01-retrieval/01.03-bm25",
    "git mv exercises/01-retrieval/01.01-intro exercises/01-retrieval/01.02-intro",
    "git mv exercises/01-retrieval/.renumber-embeddings exercises/01-retrieval/01.01-embeddings",
  ])
  assert_true(@fs.exists(dir + "/exercises/01-retrieval/01.03-embeddings"))
  let (code, out, _) = run(
    [
      "exercises", "renumber", "--dir", dir, "--from", "01.03", "--to", "01.01",
      "--shift", "--write",
    ],
    env=path_with([craft_pnpm(out="ok\n")]),
  )
  assert_eq(code, 0, msg=out)
  assert_eq(at(field(out, "lint"), "passed"), true)
  assert_eq(craft_listing(dir + "/exercises/01-retrieval"), [
    "01.01-embeddings", "01.02-intro", "01.03-bm25",
  ])
  // Its undo takes the moves back; no pnpm: the lint says so.
  for line in items(field(out, "undo")) {
    let _ = @process.run("/bin/sh", ["-c", str(line)])
  }
  assert_eq(craft_listing(dir + "/exercises/01-retrieval"), [
    "01.01-intro", "01.02-bm25", "01.03-embeddings",
  ])
  let (code, out, _) = run(
    [
      "exercises", "renumber", "--dir", dir, "--from", "01.03", "--to", "01.04",
      "--write",
    ],
    env=path_with([]),
  )
  assert_eq(code, 0, msg=out)
  assert_eq(at(field(out, "lint"), "passed"), Json::null())
}

///|
async test "exercises renumber refuses a taken number without --shift, and no exercise" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([
    ("exercises/01-retrieval/01.01-intro/explainer/readme.md", "# I\n"),
    ("exercises/01-retrieval/01.02-bm25/explainer/readme.md", "# B\n"),
  ])
  let (code, out, _) = run([
    "exercises", "renumber", "--dir", dir, "--from", "01.02", "--to", "01.01",
  ])
  assert_eq(code, 5, msg=out)
  assert_eq(codes(out), ["conflict"])
  let (code, out, _) = run([
    "exercises", "renumber", "--dir", dir, "--from", "01.09", "--to", "01.01",
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["no_such_id"])
}

///|
/// The exercises in `dir`, by number.
async fn craft_listing(dir : String) -> Array[String] {
  let names = @fs.readdir(dir)
  names.sort_by_key(n => @core.exercises_number(n).map(p => p.1).unwrap_or(0))
  names
}

///|
async test "teach status answers the workspace paths, the next numbers and the assets" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "MISSION.md", "# Mission\n\n## Why\n\nTo climb.\n")
  put(dir, "lessons/0001-knots.html", "<html></html>")
  put(dir, "lessons/0002-belay.html", "<html></html>")
  put(dir, "learning-records/0001-figure-eight.md", "# Figure eight\n")
  put(dir, "assets/style.css", "body {}")
  put(dir, "assets/quiz.js", "")
  let (code, out, err) = run(["teach", "status", "--dir", dir])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "present"), {
    "MISSION.md": true,
    "reference/": false,
    "RESOURCES.md": false,
    "learning-records/": true,
    "lessons/": true,
    "assets/": true,
    "NOTES.md": false,
  })
  assert_eq(field(out, "mission_written"), true)
  assert_eq(field(out, "next_lesson"), "0003")
  assert_eq(field(out, "next_record"), "0002")
  assert_eq(field(out, "assets"), ["quiz.js", "style.css"])
  let (_, out, _) = run(["teach", "status", "--dir", scratch()])
  assert_eq(field(out, "next_lesson"), "0001")
  assert_eq(field(out, "mission_written"), false)
}

///|
async test "teach status refuses a workspace that is no directory: unreadable" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(["teach", "status", "--dir", scratch() + "/none"])
  assert_eq(code, 6)
  assert_eq(codes(out), ["unreadable"])
}

///|
let craft_quiz : String =
  #|<div data-question><p>Which builds storage strength?</p>
  #|  <button data-option>Rereading the notes</button>
  #|  <button data-option data-correct>Recalling from <em>memory</em></button>
  #|</div>
  #|<div data-question><p>Which eats working memory?</p>
  #|  <button class="opt" data-option data-correct>Needless difficulty</button>
  #|  <button class="opt" data-option>Spaced practice</button>
  #|</div>

///|
async test "quiz check answers each question's counts and correct position" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, err) = run(["quiz", "check", file_of(craft_quiz)])
  assert_eq((code, err), (0, ""), msg=out)
  let questions = items(field(out, "questions"))
  assert_eq(questions.map(q => at(q, "correct_position")), [2, 1])
  assert_eq(items(at(questions[0], "options")).map(o => at(o, "text")), [
    "Rereading the notes", "Recalling from memory",
  ])
  assert_eq(at(questions[0], "same_words"), true)
  assert_eq(at(questions[1], "char_spread"), 4)
}

///|
async test "quiz check refuses the same correct position everywhere and unequal word counts" {
  @scratch.hold()
  defer @scratch.release()
  let same = craft_quiz.replace(
    old="<button class=\"opt\" data-option data-correct>Needless difficulty</button>\n  <button class=\"opt\" data-option>Spaced practice</button>",
    new="<button data-option>Spaced practice, done daily</button>\n  <button data-option data-correct>Needless difficulty</button>",
  )
  let (code, out, _) = run(["quiz", "check", file_of(same)])
  assert_eq(code, 8, msg=out)
  assert_eq(codes(out), ["found", "found"])
  assert_true(out.contains("position 2"), msg=out)
  let (code, out, _) = run(["quiz", "check", file_of("<p>no quiz</p>")])
  assert_eq(code, 3)
  assert_eq(codes(out), ["bad_input"])
}

///|
async test "doc append answers the block appended, the title first, a separator between fragments" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let file = dir + "/fragments.md"
  let args = ["doc", "append", "--file", file, "--separator=---"]
  let (code, out, err) = run(
    args + ["--title", "Slop cannons", "--text", "A first fragment."],
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_false(@fs.exists(file))
  let (code, _, _) = run(
    args + ["--title", "Slop cannons", "--text", "A first fragment.", "--write"],
  )
  assert_eq(code, 0)
  assert_eq(
    text_of(dir, "fragments.md"),
    "# Slop cannons\n\nA first fragment.\n",
  )
  // The person edits between turns: their edit is kept.
  put(dir, "fragments.md", "# Slop cannons\n\nA first fragment, sharper.")
  let (code, out, _) = run(
    args + ["--block", file_of("> A quote.\n"), "--write"],
  )
  assert_eq(code, 0, msg=out)
  assert_eq(
    text_of(dir, "fragments.md"),
    "# Slop cannons\n\nA first fragment, sharper.\n\n---\n\n> A quote.\n",
  )
  // A title alone, then the first block: no rule after the title.
  let (_, _, _) = run([
    "doc",
    "append",
    "--file",
    dir + "/b.md",
    "--title",
    "T",
    "--write",
  ])
  let (_, _, _) = run(
    args.map(a => if a == file { dir + "/b.md" } else { a }) +
    ["--text", "One.", "--write"],
  )
  assert_eq(text_of(dir, "b.md"), "# T\n\nOne.\n")
}

///|
async test "doc append refuses the read-only pile, and nothing to append" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "pile.md", "raw\n")
  let (code, out, _) = run([
    "doc",
    "append",
    "--file",
    dir + "/pile.md",
    "--readonly",
    dir + "/./pile.md",
    "--text",
    "x",
    "--write",
  ])
  assert_eq(code, 3, msg=out)
  assert_eq(codes(out), ["invalid"])
  assert_eq(text_of(dir, "pile.md"), "raw\n")
  let (code, out, _) = run(["doc", "append", "--file", dir + "/pile.md"])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
let craft_beats : String =
  #|[{"name": "the-crash", "requires": ["deploy"], "grounds": ["rollback"]},
  #| {"name": "the-fix", "requires": ["rollback"], "grounds": ["canary"]},
  #| {"name": "the-payoff", "requires": ["canary", "deploy"], "grounds": []}]

///|
async test "ground check answers what is reachable and what a pick unlocks, and records landed blocks" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let candidates = file_of(craft_beats)
  let (code, out, err) = run([
    "ground", "check", "--dir", dir, "--candidates", candidates, "--prerequisite",
    "deploy", "--write",
  ])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "grounded"), ["deploy"])
  let report = items(field(out, "candidates"))
  assert_eq(report.map(c => at(c, "reachable")), [true, false, false])
  assert_eq(at(report[0], "unlocks"), ["the-fix"])
  assert_eq(at(report[1], "missing"), ["rollback"])
  let (code, out, _) = run([
    "ground", "check", "--dir", dir, "--candidates", candidates, "--land", "the-crash",
    "--write",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "grounded"), ["deploy", "rollback"])
  assert_eq(at(items(field(out, "candidates"))[1], "unlocks"), ["the-payoff"])
  let state = @json.parse(text_of(dir, "grounded.json"))
  assert_eq(at(state, "prerequisites"), ["deploy"])
  // Landing it again changes nothing.
  let (_, again, _) = run([
    "ground", "check", "--dir", dir, "--candidates", candidates, "--land", "the-crash",
    "--write",
  ])
  assert_eq(field(again, "changes"), [])
}

///|
async test "ground check refuses to land a block leaning on an ungrounded concept" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run([
    "ground",
    "check",
    "--dir",
    scratch(),
    "--candidates",
    file_of(craft_beats),
    "--land",
    "the-payoff",
    "--write",
  ])
  assert_eq(code, 5, msg=out)
  assert_eq(codes(out), ["not_ready"])
  let (code, out, _) = run([
    "ground",
    "check",
    "--dir",
    scratch(),
    "--candidates",
    file_of("{}"),
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), ["bad_input"])
}

///|
let craft_factory : String =
  #|{"slots": {"Ticket tracker": "GitHub Issues", "Ticket source": ["feedback button"], "Git host": "GitHub", "Orchestrator": "GitHub Actions", "Runner": "Actions runner", "Observability platform": "none"},
  #| "tasks": [{"name": "triage", "answers": ["a ticket filed", "labels it", "nothing", "a human reads the label", "the label is set once"]}],
  #| "sources": {"feedback button": "a hash of the text"}}

///|
async test "factory check answers a finished design" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, err) = run(["factory", "check", file_of(craft_factory)])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "finished"), true)
  assert_eq(field(out, "slots"), [
    "Ticket tracker", "Ticket source", "Git host", "Orchestrator", "Runner", "Observability platform",
  ])
}

///|
async test "factory check refuses a design with gaps: found, every gap listed" {
  @scratch.hold()
  defer @scratch.release()
  let design = craft_factory
    .replace(old="\"Runner\": \"Actions runner\"", new="\"Runner\": \"none\"")
    .replace(old="\"labels it\", ", new="")
    .replace(old="\"a hash of the text\"", new="\"\"")
    .replace(old="\"Git host\": \"GitHub\"", new="\"Forge\": \"GitHub\"")
  let (code, out, _) = run(["factory", "check", file_of(design)])
  assert_eq(code, 8, msg=out)
  assert_eq(codes(out), ["found"])
  assert_eq(field(out, "gaps"), [
    "`Forge` is no slot: the slots are `Ticket tracker`, `Ticket source`, `Git host`, `Orchestrator`, `Runner`, `Observability platform`",
    "slot `Git host` names no product", "slot `Runner` is `none`: only the observability platform may be none",
    "task `triage` does not answer \"What stops two runs doing the same work?\"",
    "ticket source `feedback button` does not answer \"what stops it filing the same ticket twice?\"",
  ])
}

///|
async test "skill check answers a skill's invocation and its context load" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "teach/SKILL.md", @core.pinned("productivity/teach/SKILL.md"))
  let (code, out, err) = run([
    "skill",
    "check",
    dir + "/teach",
    "--invocation",
    "user",
  ])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "disable_model_invocation"), true)
  assert_eq(field(out, "description_lines"), 1)
  assert_eq(field(out, "context_load"), 0)
  put(
    dir, "m/SKILL.md", "---\nname: m\ndescription: >\n  Use when the user says m.\n  Or n.\n---\n\nBody.\n",
  )
  let (code, out, _) = run(["skill", "check", dir + "/m/SKILL.md"])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "invocation"), "model")
  assert_eq(field(out, "description"), "Use when the user says m. Or n.")
  assert_eq(field(out, "context_load"), 31)
}

///|
async test "skill check refuses a frontmatter that breaks its declared invocation" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(
    dir, "m/SKILL.md", "---\nname: m\ndescription: >\n  Use when the user says m.\n  Or n.\n---\n\nBody.\n",
  )
  let (code, out, _) = run([
    "skill",
    "check",
    dir + "/m",
    "--invocation",
    "user",
  ])
  assert_eq(code, 8, msg=out)
  assert_eq(codes(out), ["found", "found"])
  put(dir, "n/SKILL.md", "# No frontmatter\n")
  let (code, out, _) = run(["skill", "check", dir + "/n"])
  assert_eq(code, 3)
  assert_eq(codes(out), ["bad_input"])
  // A plain scalar holding ": " is no YAML: rolesmith refuses the skill.
  put(
    dir, "y/SKILL.md", "---\nname: y\ndescription: Use for the rest): `y help <skill>` answers it.\n---\n\nBody.\n",
  )
  let (code, out, _) = run(["skill", "check", dir + "/y"])
  assert_eq(code, 8, msg=out)
  assert_eq(codes(out), ["found"])
  let message = str(at(items(field(out, "faults"))[0], "message"))
  assert_true(message.contains("frontmatter line 3"), msg=message)
}

///|
async test "skill check finds this repo's own skill sound" {
  // The skill rolesmith installs from here: its frontmatter parses as YAML.
  let (code, out, err) = run(["skill", "check", "skills/mattpocock-cli"])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "name"), "mattpocock-cli")
}
