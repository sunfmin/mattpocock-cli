///|
/// The commands of this section: `guardrails`, `shoehorn`, `exercises`, `teach`, `quiz`, `doc`, `ground`, `factory`, `skill`.
async fn craft_op(op : @core.Op) -> Json {
  match (op.command, op.verb) {
    ("guardrails", "install") => guardrails_install(op)
    ("guardrails", _) => guardrails_verify(op)
    ("shoehorn", "find") => shoehorn_find(op)
    ("shoehorn", _) => shoehorn_migrate(op)
    ("exercises", "scaffold") => exercises_scaffold(op)
    ("exercises", "lint") => exercises_lint(op)
    ("exercises", _) => exercises_renumber(op)
    _ => not_yet(op)
  }
}

///|
/// The `.claude` directory of a scope: the project's under `--dir`, or the
/// one under `HOME`.
fn guardrails_base(op : @core.Op, scope : String) -> String raise {
  if scope == "project" {
    return join(op.value("dir"), ".claude")
  }
  let home = env_var("HOME")
  if home == "" {
    @core.refuse(
      NotConfigured,
      "`HOME` is not set: the global scope is `~/.claude/`",
      "set `HOME`, or give `--scope project`",
    )
  }
  join(home, ".claude")
}

///|
/// `guardrails install`: the hook script copied and edited, and its entry
/// merged into the settings file.
async fn guardrails_install(op : @core.Op) -> Json {
  let scope = op.choice("scope", ["project", "global"])
  let base = guardrails_base(op, scope)
  let script_path = join(base, "hooks/block-dangerous-git.sh")
  let settings_path = join(base, "settings.json")
  let before = read_maybe(script_path)
  let (script, absent) = @core.guardrails_edit(
    before.unwrap_or(@core.guardrails_script()),
    op.values("block"),
    op.values("unblock"),
  )
  let command = @core.guardrails_command(scope)
  let changes = []
  if @core.change_to(script_path, before, script) is Some(c) {
    changes.push(c)
  }
  let settings_before = read_maybe(settings_path)
  if @core.guardrails_settings(settings_before, command) is Some(text) &&
    @core.change_to(settings_path, settings_before, text) is Some(c) {
    changes.push(c)
  }
  let write = op.flag("write")
  let answer = wrote(changes, write, extra={
    "scope": Json::string(scope),
    "script": Json::string(absolute_path(script_path)),
    "settings": Json::string(absolute_path(settings_path)),
    "command": Json::string(command),
    "patterns": @core.json_texts(
      @core.guardrails_patterns(script).unwrap_or([]),
    ),
    "absent": @core.json_texts(absent),
  })
  if write {
    @fs.chmod(script_path, 0o755) catch {
      e =>
        @core.refuse(
          Unreadable,
          "`\{script_path}` cannot be made executable: \{e}",
          "run `chmod +x` on it",
        )
    }
  }
  answer
}

///|
/// The payload step 5 pipes into the hook: a `git push` it must block.
let guardrails_payload : String = "{\"tool_input\":{\"command\":\"git push origin main\"}}"

///|
/// `guardrails verify`: the installed hook blocks a `git push`, and `jq` is
/// there for it.
async fn guardrails_verify(op : @core.Op) -> Json {
  let scope = op.choice("scope", ["project", "global"])
  let base = guardrails_base(op, scope)
  let script_path = absolute_path(join(base, "hooks/block-dangerous-git.sh"))
  if read_maybe(script_path) is None {
    @core.refuse(
      NotReady,
      "no hook script at `\{script_path}`",
      "run `\{@core.binary} guardrails install --scope \{scope} --write` first",
    )
  }
  let jq = match program_maybe("jq", ["--version"]) {
    Some(ran) => ran.out.trim(chars="\n ").to_owned()
    None =>
      @core.refuse(
        NoProgram,
        "`jq` is not on PATH: the hook reads the command with it, and without it lets every command through",
        "install `jq` (such as `brew install jq`), or put it on PATH",
      )
  }
  let ran = match program_maybe(script_path, [], input=guardrails_payload) {
    Some(ran) => ran
    None =>
      @core.refuse(
        NotReady,
        "`\{script_path}` cannot be run: it is not executable",
        "run `chmod +x \{@core.shell_word(script_path)}`, or `guardrails install --write` again",
      )
  }
  let blocked = ran.code == 2 && ran.err.contains("BLOCKED")
  if !blocked {
    @core.refuse(
      ProgramFailed,
      "the hook let `git push origin main` through: it exited \{ran.code}, printing `\{ran.err.trim(chars="\n ")}`",
      "read the script's `DANGEROUS_PATTERNS`: `git push` must be one; reinstall with `guardrails install --write`",
    )
  }
  let settings = read_maybe(join(base, "settings.json")).unwrap_or("")
  {
    "script": Json::string(script_path),
    "jq": Json::string(jq),
    "exit": Json::number(ran.code.to_double()),
    "stderr": Json::string(ran.err.trim(chars="\n ").to_owned()),
    "blocked": Json::boolean(blocked),
    "registered": Json::boolean(
      @core.guardrails_has_hook(settings, @core.guardrails_command(scope)),
    ),
  }
}

///|
/// The test files under `dir`, as paths under it, sorted; `node_modules`
/// and hidden directories skipped.
async fn shoehorn_files(dir : String, under : String) -> Array[String] {
  let out = []
  for name in names(join(dir, under)) {
    let rel = if under == "" { name } else { under + "/" + name }
    if is_dir(join(dir, rel)) {
      if name != "node_modules" {
        out.append(shoehorn_files(dir, rel))
      }
    } else if @core.shoehorn_is_test(name) {
      out.push(rel)
    }
  }
  out
}

///|
/// Refused `unreadable` when `dir` is no directory.
async fn craft_need_dir(dir : String) -> Unit {
  if !is_dir(dir) {
    @core.refuse(
      Unreadable,
      "`\{dir}` is not a directory",
      "give `--dir` the directory to read",
    )
  }
}

///|
/// `shoehorn find`: the test files' lines with an `as` assertion.
async fn shoehorn_find(op : @core.Op) -> Json {
  let dir = op.value("dir")
  craft_need_dir(dir)
  let files = []
  let mut count = 0
  for path in shoehorn_files(dir, "") {
    let hits = @core.shoehorn_hits(read_maybe(join(dir, path)).unwrap_or(""))
    if !hits.is_empty() {
      count = count + hits.length()
      files.push(
        Json::object({
          "path": Json::string(path),
          "lines": Json::array(
            hits.map(h => {
              "line": Json::number(h.0.to_double()),
              "text": Json::string(h.1),
            }),
          ),
        }),
      )
    }
  }
  {
    "files": Json::array(files),
    "count": Json::number(count.to_double()),
    "next": Json::string(
      "Ask the person which of these cause trouble, then `shoehorn migrate --file <path>` for each.",
    ),
  }
}

///|
fn shoehorn_edit_json(path : String, e : @core.ShoehornEdit) -> Json {
  let o : Map[String, Json] = {
    "path": Json::string(path),
    "line": Json::number(e.line.to_double()),
    "before": Json::string(e.before),
  }
  if e.why == "" {
    o["after"] = Json::string(e.after)
  } else {
    o["why"] = Json::string(e.why)
  }
  Json::object(o)
}

///|
/// `shoehorn migrate`: the test files' `as` assertions rewritten.
async fn shoehorn_migrate(op : @core.Op) -> Json {
  let dir = op.value("dir")
  let given = op.values("file")
  let others = given.filter(f => !@core.shoehorn_is_test(f))
  if !others.is_empty() {
    @core.refuse(
      Invalid,
      "\{others.map(f => "`" + f + "`").join(", ")} is not a test file (`*.test.ts`, `*.spec.ts`): shoehorn is for test code only",
      "give only test files; never use shoehorn in production code",
    )
  }
  let paths = if given.is_empty() {
    craft_need_dir(dir)
    shoehorn_files(dir, "").map(p => join(dir, p))
  } else {
    given.map(f => join(dir, f))
  }
  let changes = []
  let rewrites = []
  let skipped = []
  for path in paths {
    let before = read_need(path)
    let (after, done, left) = @core.shoehorn_migrate(before)
    for e in done {
      rewrites.push(shoehorn_edit_json(path, e))
    }
    for e in left {
      skipped.push(shoehorn_edit_json(path, e))
    }
    if @core.change_to(path, Some(before), after) is Some(c) {
      changes.push(c)
    }
  }
  wrote(changes, op.flag("write"), extra={
    "rewrites": Json::array(rewrites),
    "skipped": Json::array(skipped),
    "then": Json::string(
      "Install the package (`\{@core.binary} pm add @total-typescript/shoehorn`) and run the type check (`\{@core.binary} checks run`).",
    ),
  })
}

///|
/// Each section directory under `dir/exercises` and its exercise
/// directories.
async fn exercises_tree(dir : String) -> Array[(String, Array[String])] {
  let root = join(dir, "exercises")
  let out = []
  for s in names(root) {
    if @core.exercises_number(s) is Some((_, 0)) && is_dir(join(root, s)) {
      let xs = []
      for x in names(join(root, s)) {
        if @core.exercises_number(x) is Some((_, n)) &&
          n > 0 &&
          is_dir(join(root, s + "/" + x)) {
          xs.push(x)
        }
      }
      out.push((s, xs))
    }
  }
  out
}

///|
/// The JSON of `--plan`: a file, or `-` for stdin.
async fn craft_json(path : String) -> Json {
  let text = read_need(path)
  @json.parse(text) catch {
    e =>
      @core.refuse(
        BadInput,
        "`\{path}` is not JSON: \{e}",
        "write it as one JSON object, as the command's `--help` shows",
      )
  }
}

///|
/// `exercises scaffold`: the stub readmes of a plan, and its commit.
async fn exercises_scaffold(op : @core.Op) -> Json {
  let dir = op.value("dir")
  let plan = craft_json(
    match op.value("plan") {
      "" => "-"
      p => p
    },
  )
  let files = @core.exercises_scaffold(plan, exercises_tree(dir))
  let changes = []
  for f in files {
    let path = join(dir, f.0)
    if @core.change_to(path, read_maybe(path), f.1) is Some(c) {
      changes.push(c)
    }
  }
  let commit = op.flag("commit") && !changes.is_empty()
  let write = op.flag("write")
  let top = if commit { repo_top(dir) } else { "" }
  let add = ["add", "--"] + changes.map(c => absolute_path(c.path()))
  let message = "Scaffold exercise stubs"
  let shown = if commit {
    [
      (["git"] + add).map(@core.shell_word).join(" "),
      ["git", "commit", "-m", message].map(@core.shell_word).join(" "),
    ]
  } else {
    []
  }
  let answer = wrote(changes, write, extra={
    "readmes": @core.json_texts(files.map(f => f.0)),
    "commands": @core.json_texts(shown),
    "then": Json::string(
      "Run `\{@core.binary} exercises lint` until it passes.",
    ),
  })
  if commit && write {
    git_out(top, add) |> ignore
    git_out(top, ["commit", "-q", "-m", message]) |> ignore
    guard answer is Object(o) else { return answer }
    let undo = match o.get("undo") {
      Some(Array(lines)) => lines.copy()
      _ => []
    }
    undo.insert(
      0,
      Json::string("git -C \{@core.shell_word(top)} reset -q HEAD~1"),
    )
    o["undo"] = Json::array(undo)
    return Json::object(o)
  }
  answer
}

///|
/// Runs the course's lint in `dir`: what it found, by rule, and whether it
/// passed; `None` without `pnpm`.
async fn exercises_lint_run(dir : String) -> (Json, Bool)? {
  let args = ["ai-hero-cli", "internal", "lint"]
  guard program_maybe("pnpm", args, dir~) is Some(ran) else { return None }
  let failures = if ran.code == 0 {
    []
  } else {
    @core.exercises_lint_summary(ran.out + "\n" + ran.err)
  }
  Some(
    (
      {
        "command": Json::string("pnpm " + args.join(" ")),
        "exit": Json::number(ran.code.to_double()),
        "passed": Json::boolean(ran.code == 0),
        "failures": Json::array(
          failures.map(f => {
            "rule": Json::string(f.0),
            "count": Json::number(f.1.length().to_double()),
            "lines": @core.json_texts(f.1),
          }),
        ),
      },
      ran.code == 0,
    ),
  )
}

///|
/// The fault of a lint that failed.
let exercises_lint_fault : @core.Fault = {
  code: Found,
  message: "the lint failed: `failures` lists what it found, by rule",
  fix: "fix each failure (which fix is yours to judge), then lint again",
}

///|
/// `exercises lint`: `pnpm ai-hero-cli internal lint`, its failures by rule.
async fn exercises_lint(op : @core.Op) -> Json {
  let dir = op.value("dir")
  match exercises_lint_run(dir) {
    None =>
      @core.refuse(
        NoProgram,
        "`pnpm` is not on PATH: the lint is `pnpm ai-hero-cli internal lint`",
        "install pnpm, or put it on PATH",
      )
    Some((json, passed)) =>
      @core.report(json, if passed { [] } else { [exercises_lint_fault] })
  }
}

///|
/// `exercises renumber`: `git mv`s an exercise to a new number, then lints.
async fn exercises_renumber(op : @core.Op) -> Json {
  let dir = op.value("dir")
  let moves = @core.exercises_renumber(
    exercises_tree(dir),
    op.need("from", "XX.YY"),
    op.need("to", "XX.YY"),
    op.flag("shift"),
  )
  let top = absolute_path(dir)
  repo_top(dir) |> ignore
  let write = op.flag("write")
  let object : Map[String, Json] = {
    "write": Json::boolean(write),
    "moves": @core.json_texts(
      moves.map(m => ["git", "mv", m.0, m.1].map(@core.shell_word).join(" ")),
    ),
    "undo": @core.json_texts(
      moves
      .rev()
      .map(m => {
        ["git", "-C", top, "mv", m.1, m.0].map(@core.shell_word).join(" ")
      }),
    ),
  }
  if !write {
    object["next"] = Json::string(
      "This is a preview: nothing was moved. Run it again with `--write`.",
    )
    return Json::object(object)
  }
  for m in moves {
    git_out(dir, ["mv", m.0, m.1]) |> ignore
  }
  match exercises_lint_run(dir) {
    None => {
      object["lint"] = {
        "passed": Json::null(),
        "why": "`pnpm` is not on PATH: run `pnpm ai-hero-cli internal lint` where it is",
      }
      Json::object(object)
    }
    Some((json, passed)) => {
      object["lint"] = json
      @core.report(
        Json::object(object),
        if passed {
          []
        } else {
          [exercises_lint_fault]
        },
      )
    }
  }
}
