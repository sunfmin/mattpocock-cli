///|
/// The commands of this section: `guardrails`, `shoehorn`, `exercises`, `teach`, `quiz`, `doc`, `ground`, `factory`, `skill`.
async fn craft_op(op : @core.Op) -> Json {
  match (op.command, op.verb) {
    ("guardrails", "install") => guardrails_install(op)
    ("guardrails", _) => guardrails_verify(op)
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
