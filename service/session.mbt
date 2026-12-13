///|
/// The commands of this section: `session`, `checks`, `steering`, `handoff`, `questionnaire`, `wizard`, `wiki`.
async fn session_op(op : @core.Op) -> Json {
  let dir = op.value("dir")
  match (op.command, op.verb) {
    ("session", "find") => session_find(op)
    ("session", "costs") => session_costs_of(op)
    ("checks", "inventory") => checks_inventory(dir)
    ("checks", "run") => checks_run(op)
    ("steering", "measure") => steering_measure(dir)
    ("steering", "pointer") => {
      let line = op.need("line", "pointer line")
      let change = @core.steering_pointer(
        read_maybe(join(dir, "CLAUDE.md")),
        read_maybe(join(dir, "AGENTS.md")),
        line,
      ).at(dir)
      wrote([change], op.flag("write"), extra={
        "file": Json::string(absolute_path(change.path())),
      })
    }
    ("handoff", "assemble") => handoff_assemble(op)
    ("handoff", "launch") => handoff_launch(op)
    ("questionnaire", "assemble") => {
      let spec = read_need(op.value("spec"))
      let json : Json = @json.parse(spec) catch {
        e =>
          @core.refuse(
            BadInput,
            "the questionnaire is not JSON: \{e}",
            "give it as one JSON object; `\{@core.binary} questionnaire --help` shows its fields",
          )
      }
      let (file, text) = @core.questionnaire_render(json, op.value("slug"))
      let path = join(dir, file)
      wrote([Create(path~, text~)], op.flag("write"), extra={
        "path": Json::string(absolute_path(path)),
      })
    }
    ("wizard", "scaffold") => {
      let to = op.need("to", "script path")
      if @fs.exists(to) {
        @core.refuse(
          Conflict,
          "`\{to}` is already there",
          "choose another path: a scaffold never replaces a script",
        )
      }
      let title = match op.value("title") {
        "" => "Setup"
        t => t
      }
      wrote(
        [Create(path=to, text=@core.wizard_scaffold(title))],
        op.flag("write"),
        extra={
          "path": Json::string(absolute_path(to)),
          "then": Json::string(
            "Author one `stage` per step below the STAGES marker, set `TOTAL_STAGES`, then run `\{@core.command_line(["wizard", "check", "--file", to, "--write"])}`.",
          ),
        },
      )
    }
    ("wizard", "check") =>
      wizard_check(op.need("file", "script"), op.flag("write"))
    ("wiki", "lint") => wiki_lint_dir(dir)
    _ => op.unknown()
  }
}

///|
/// The directory Claude Code keeps the session logs of `dir` under, and the
/// span of each; refused `not_configured` when there are none.
async fn session_logs(dir : String) -> (String, Array[@core.SessionSpan]) {
  let home = env_var("HOME")
  if home == "" {
    @core.refuse(
      NotConfigured,
      "`HOME` is not set: the session logs are under `~/.claude/projects`",
      "set `HOME`, then run the command again",
    )
  }
  let cwd = absolute_path(dir)
  let real = @fs.realpath(cwd) catch { _ => cwd }
  let mut logs = home + "/.claude/projects/" + @core.session_slug(cwd)
  if !is_dir(logs) {
    logs = home + "/.claude/projects/" + @core.session_slug(real)
  }
  let spans = []
  for name in names(logs) {
    if name.has_suffix(".jsonl") {
      let path = logs + "/" + name
      match read_maybe(path) {
        Some(text) =>
          spans.push(
            @core.session_span(name[:name.length() - 6].to_owned(), path, text),
          )
        None => ()
      }
    }
  }
  if spans.is_empty() {
    @core.refuse(
      NotConfigured,
      "no Claude Code session logs for `\{cwd}` under `\{logs}`",
      "run it from the directory the session ran in, or give `--dir` it",
    )
  }
  spans.sort_by((a, b) => a.start.compare(b.start))
  (logs, spans)
}

///|
/// The sessions `op` picks by `--id` or `--date`, else the current one;
/// refused `no_such_id` when it picks none.
async fn session_picked(
  op : @core.Op,
) -> (String, Array[@core.SessionSpan], Array[@core.SessionSpan]) {
  let id = op.value("id")
  let date = op.value("date")
  if date != "" && !@core.session_is_date(date) {
    @core.refuse(
      Usage,
      "`--date` is `\{date}`, not a date written YYYY-MM-DD",
      "give `--date` as YYYY-MM-DD",
    )
  }
  let (logs, spans) = session_logs(op.value("dir"))
  let picked = @core.session_pick(spans, id, date)
  if picked.is_empty() {
    @core.refuse(
      NoSuchId,
      if id != "" {
        "no session whose id starts `\{id}` under `\{logs}`"
      } else {
        "no session ran on \{date} under `\{logs}`"
      },
      "run `\{@core.binary} session find` for the sessions there",
    )
  }
  (logs, spans, picked)
}

///|
/// `session find`: the session logs of the directory, and those picked.
async fn session_find(op : @core.Op) -> Json {
  let (logs, spans, picked) = session_picked(op)
  {
    "agent": "claude-code",
    "dir": Json::string(logs),
    "sessions": Json::array(spans.map(s => @json.ToJson::to_json(s))),
    "picked": Json::array(picked.map(s => @json.ToJson::to_json(s))),
  }
}

///|
/// `session costs`: the tool calls of one session ranked by their results'
/// size.
async fn session_costs_of(op : @core.Op) -> Json {
  let top = op.count("top", default=10)
  let (id, path) = match op.value("file") {
    "" => {
      let (_, _, picked) = session_picked(op)
      let mut last = picked[0]
      for s in picked {
        if s.end > last.end {
          last = s
        }
      }
      (last.id, last.path)
    }
    file => (file, file)
  }
  let text = read_need(path)
  let costs = @core.session_costs(@core.session_calls(text), top)
  guard costs is Object(object) else { return costs }
  object["session"] = Json::string(id)
  object["path"] = Json::string(path)
  Json::object(object)
}

///|
/// The check commands the repository at `dir` declares.
async fn checks_found(dir : String) -> Array[@core.Check] {
  if !is_dir(if dir == "" { "." } else { dir }) {
    @core.refuse(
      Unreadable,
      "`\{dir}` is not a directory",
      "give `--dir` the repository",
    )
  }
  let files = names(dir, hidden=true)
  let checks = []
  if read_maybe(join(dir, "package.json")) is Some(text) {
    checks.append(@core.checks_package(text, @core.checks_manager(files)))
  }
  if read_maybe(join(dir, "Makefile")) is Some(text) {
    checks.append(@core.checks_make(text))
  }
  for manifest in ["Cargo.toml", "go.mod", "moon.mod.json", "moon.mod"] {
    if files.contains(manifest) {
      checks.append(@core.checks_tool(manifest))
    }
  }
  checks
}

///|
/// `checks inventory`: the check commands, the hooks and CI workflows, and
/// whether any of them is a guardrail.
async fn checks_inventory(dir : String) -> Json {
  let checks = checks_found(dir)
  let hooks = []
  for name in names(join(dir, ".husky"), hidden=false) {
    let path = ".husky/" + name
    if read_maybe(join(dir, path)) is Some(text) {
      hooks.push((path, "husky", text))
    }
  }
  for
    pair in [
      (".pre-commit-config.yaml", "pre-commit"),
      ("lefthook.yml", "lefthook"),
      ("lefthook.yaml", "lefthook"),
      (".lefthook.yml", "lefthook"),
    ] {
    if read_maybe(join(dir, pair.0)) is Some(text) {
      hooks.push((pair.0, pair.1, text))
    }
  }
  let ci = []
  for name in names(join(dir, ".github/workflows")) {
    if name.has_suffix(".yml") || name.has_suffix(".yaml") {
      let path = ".github/workflows/" + name
      if read_maybe(join(dir, path)) is Some(text) {
        ci.push((path, text))
      }
    }
  }
  if read_maybe(join(dir, ".gitlab-ci.yml")) is Some(text) {
    ci.push((".gitlab-ci.yml", text))
  }
  let wired : Array[String] = []
  let mut guardrail = false
  let hooks_json = hooks.map(h => {
    let runs = @core.checks_runs(h.2, checks)
    if !runs.is_empty() {
      guardrail = true
    }
    wired.append(runs)
    Json::object({
      "path": Json::string(h.0),
      "kind": Json::string(h.1),
      "runs": @core.json_texts(runs),
    })
  })
  let ci_json = ci.map(c => {
    let runs = @core.checks_runs(c.1, checks)
    if !runs.is_empty() {
      guardrail = true
    }
    wired.append(runs)
    Json::object({ "path": Json::string(c.0), "runs": @core.json_texts(runs) })
  })
  let unwired = checks.filter(c => !wired.contains(c.kind)).map(c => c.name)
  let findings = []
  if !guardrail {
    findings.push(
      "no guardrail: no pre-commit hook and no CI job runs the repo's lint, typecheck or test command",
    )
  }
  if checks.is_empty() {
    findings.push(
      "no check command: no lint, check, typecheck, test, ci or validate script, and no build tool's",
    )
  }
  {
    "checks": Json::array(checks.map(c => @json.ToJson::to_json(c))),
    "hooks": Json::array(hooks_json),
    "ci": Json::array(ci_json),
    "guardrail": Json::boolean(guardrail),
    "unwired": @core.json_texts(unwired),
    "findings": @core.json_texts(findings),
  }
}

///|
/// The last `n` lines of `text`.
fn session_tail(text : String, n : Int32) -> String {
  let all = lines(text)
  if all.length() > n {
    all[all.length() - n:].to_owned().join("\n")
  } else {
    all.join("\n")
  }
}

///|
/// `checks run`: one check of the repository run, and its outcome held to
/// `--expect`.
async fn checks_run(op : @core.Op) -> Json {
  let dir = op.value("dir")
  let file = op.value("file")
  let expect = op.value("expect")
  if expect != "" && expect != "pass" && expect != "fail" {
    @core.refuse(
      Usage,
      "`--expect` is `\{expect}`",
      "give `--expect pass` or `--expect fail`",
    )
  }
  let checks = checks_found(dir)
  let name = op.value("name")
  let kind = match op.value("kind") {
    "" if file != "" => "test"
    k => k
  }
  if name == "" && kind == "" {
    @core.refuse(
      Usage,
      "`checks run` takes `--kind <typecheck|test|lint|…>` or `--name <check>`",
      "run `\{@core.binary} checks inventory` for the checks, then name one",
    )
  }
  let check = match
    checks
    .iter()
    .find_first(c => if name != "" { c.name == name } else { c.kind == kind }) {
    Some(c) => c
    None =>
      @core.refuse(
        NotConfigured,
        if name != "" {
          "the repository has no check `\{name}`"
        } else {
          "the repository has no `\{kind}` check"
        },
        "run `\{@core.binary} checks inventory` for the checks it has",
      )
  }
  let args = if file != "" {
    @core.checks_with_file(check, file)
  } else {
    check.args
  }
  let command = ([check.program] + args).map(@core.shell_word).join(" ")
  let ran = program(
    check.program,
    args,
    why="it runs the check `\{check.name}`",
    dir~,
  )
  let passed = ran.code == 0
  let json : Json = {
    "check": Json::string(check.name),
    "kind": Json::string(check.kind),
    "command": Json::string(command),
    "exit": Json::number(ran.code.to_double()),
    "passed": Json::boolean(passed),
    "expect": if expect == "" {
      Json::null()
    } else {
      Json::string(expect)
    },
    "output": Json::string(session_tail(ran.out + ran.err, 40)),
  }
  let faults : Array[@core.Fault] = []
  if expect == "fail" && passed {
    faults.push({
      code: Invalid,
      message: "`\{command}` passed, but it was expected to fail: red before green",
      fix: "make the test assert the behaviour the code lacks, see it fail, then write the code",
    })
  } else if expect != "fail" && !passed {
    faults.push({
      code: ProgramFailed,
      message: "`\{command}` exited \{ran.code}",
      fix: "read `output`, fix what it names, and run it again",
    })
  }
  @core.report(json, faults)
}

///|
/// `steering measure`: the sizes of the repo's and the global steering
/// files.
async fn steering_measure(dir : String) -> Json {
  if !is_dir(if dir == "" { "." } else { dir }) {
    @core.refuse(
      Unreadable,
      "`\{dir}` is not a directory",
      "give `--dir` the repository",
    )
  }
  let home = env_var("HOME")
  let files = []
  let flags = []
  for name in ["CLAUDE.md", "AGENTS.md", "CODING_STANDARDS.md"] {
    let path = absolute_path(join(dir, name))
    let text = read_maybe(path)
    files.push(@core.steering_size(path, "repo", text))
    if name == "CODING_STANDARDS.md" &&
      text is Some(t) &&
      @core.text_lines(t).length() > @core.steering_standards_limit {
      flags.push(
        "`CODING_STANDARDS.md` is over \{@core.steering_standards_limit} lines: add navigation pointers to docs folders (retro, Files)",
      )
    }
  }
  if home != "" {
    for path in [home + "/.claude/CLAUDE.md", home + "/.codex/AGENTS.md"] {
      files.push(@core.steering_size(path, "global", read_maybe(path)))
    }
  }
  {
    "files": Json::array(files),
    "flags": @core.json_texts(flags),
    "next": Json::string(
      "Tokens are estimated as one per four characters. Whether a file is particularly large is your call: these are its sizes.",
    ),
  }
}

///|
/// `handoff assemble`: the summary stamped and written to the OS temp
/// directory.
async fn handoff_assemble(op : @core.Op) -> Json {
  let summary = read_need(op.value("summary"))
  let (written, compact) = @core.handoff_stamp(@env.now())
  let document = @core.handoff_document(summary, op.values("skill"), written)
  let tmp = match (env_var("TMPDIR"), env_var("TEMP")) {
    ("", "") => "/tmp"
    ("", t) => t
    (t, _) => t
  }
  let name = match op.value("name") {
    "" => "session"
    n => @core.slug(n)
  }
  let path = join(tmp, "handoff-\{name}-\{compact}.md")
  wrote([Create(path~, text=document)], op.flag("write"), extra={
    "path": Json::string(path),
    "written_at": Json::string(written),
    "launch": Json::string(
      @core.command_line([
        "handoff", "launch", "--file", path, "--name", "<descriptive name>", "--write",
      ]),
    ),
  })
}

///|
/// `handoff launch`: a background Claude Code agent started with the
/// summary as its prompt; previewed without `--write`.
async fn handoff_launch(op : @core.Op) -> Json {
  let file = op.need("file", "summary file")
  let name = op.need("name", "descriptive name")
  let text = read_need(file)
  if text.trim(chars=" \n") == "" {
    @core.refuse(
      Invalid,
      "`\{file}` is empty: it would start an agent with no prompt",
      "write the handoff first: `\{@core.binary} handoff assemble`",
    )
  }
  let dir = op.value("dir")
  let command = "claude --bg --name \{@core.shell_word(name)} -- \"$(cat \{@core.shell_word(file)})\""
  let write = op.flag("write")
  let base : Map[String, Json] = {
    "write": Json::boolean(write),
    "command": Json::string(command),
    "dir": Json::string(absolute_path(dir)),
  }
  if !write {
    base["next"] = Json::string(
      "This is a preview: nothing was run. Run it again with `--write` to start the background agent.",
    )
    return Json::object(base)
  }
  let ran = succeeded(
    program(
      "claude",
      ["--bg", "--name", name, "--", text],
      why="it starts the background agent",
      dir~,
    ),
    "claude --bg --name \{name}",
  )
  base["out"] = Json::string(ran.out.trim(chars="\n ").to_owned())
  base["next"] = Json::string(
    "The agent runs in the background: manage it with `claude agents`.",
  )
  Json::object(base)
}

///|
/// `wizard check`: `bash -n`, `shellcheck` when installed, the library
/// against the template, `TOTAL_STAGES` against the stages, and `chmod +x`
/// with `--write`.
async fn wizard_check(file : String, write : Bool) -> Json {
  let text = read_need(file)
  let faults = @core.wizard_faults(text)
  let parsed = program("bash", ["-n", file], why="it checks the script parses")
  if parsed.code != 0 {
    faults.insert(0, {
      code: Invalid,
      message: "`bash -n` fails: \{parsed.err.trim(chars="\n ")}",
      fix: "fix the syntax it names",
    })
  }
  let (shellcheck, shellcheck_out) = match program_maybe("shellcheck", [file]) {
    None => ("absent", "")
    Some(ran) if ran.code == 0 => ("clean", "")
    Some(ran) => {
      faults.push({
        code: Found,
        message: "`shellcheck` finds issues",
        fix: "read `shellcheck_output` and fix each",
      })
      ("findings", session_tail(ran.out + ran.err, 40))
    }
  }
  let library = match @core.wizard_library(text) {
    None => "no marker"
    lib if lib ==
      @core.wizard_library(@core.pinned("engineering/wizard/template.sh")) =>
      "identical"
    _ => "differs"
  }
  let (total, calls) = @core.wizard_stages(text)
  let executable = @fs.can_execute(file)
  let undo = []
  let mut changed = false
  if write && !executable && faults.is_empty() {
    succeeded(
      program("chmod", ["+x", file], why="it makes the script executable"),
      "chmod +x",
    )
    |> ignore
    changed = true
    undo.push("chmod -x \{@core.shell_word(absolute_path(file))}")
  }
  let json : Map[String, Json] = {
    "file": Json::string(absolute_path(file)),
    "bash_n": Json::string(if parsed.code == 0 { "ok" } else { "failed" }),
    "shellcheck": Json::string(shellcheck),
    "shellcheck_output": Json::string(shellcheck_out),
    "library": Json::string(library),
    "total_stages": match total {
      Some(n) => Json::number(n.to_double())
      None => Json::null()
    },
    "stage_calls": Json::number(calls.to_double()),
    "executable": Json::boolean(executable || changed),
    "write": Json::boolean(write),
    "changed": Json::boolean(changed),
    "undo": @core.json_texts(undo),
  }
  if !executable && !write {
    json["next"] = Json::string(
      "Not executable yet: once every check passes, run it again with `--write` to `chmod +x` it.",
    )
  }
  @core.report(Json::object(json), faults)
}

///|
/// Every file under `dir`, relative to it, hidden ones left out.
async fn wiki_files(dir : String, prefix : String) -> Array[String] {
  let out = []
  for name in names(join(dir, prefix)) {
    let rel = if prefix == "" { name } else { prefix + "/" + name }
    if is_dir(join(dir, rel)) {
      out.append(wiki_files(dir, rel))
    } else {
      out.push(rel)
    }
  }
  out
}

///|
/// `wiki lint`: the wiki under `dir` held to chief-of-staff's Remember.
async fn wiki_lint_dir(dir : String) -> Json {
  if !is_dir(if dir == "" { "." } else { dir }) {
    @core.refuse(
      Unreadable,
      "`\{dir}` is not a directory",
      "give `--dir` the wiki's folder",
    )
  }
  let files = wiki_files(dir, "")
  let pages = []
  for f in files {
    if f.has_suffix(".md") {
      match read_maybe(join(dir, f)) {
        Some(text) => pages.push((f, text))
        None => ()
      }
    }
  }
  if pages.is_empty() {
    @core.refuse(
      NotConfigured,
      "no markdown pages under `\{dir}`",
      "give `--dir` the wiki's folder",
    )
  }
  let (json, faults) = @core.wiki_lint(pages, files)
  @core.report(json, faults)
}
