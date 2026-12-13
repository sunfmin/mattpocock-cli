///|
/// A `jq` stand-in: prints the payload's `.tool_input.command`, as the hook
/// asks of it.
let craft_jq : String =
  #|case "$1" in --version) echo jq-stand-in; exit 0;; esac
  #|sed -n 's/.*"command":"\([^"]*\)".*/\1/p'

///|
async test "guardrails install answers the hook and its entry, writes them once, keeping other settings" {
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
  let dir = scratch()
  let (code, _, _) = run([
    "guardrails", "install", "--scope", "project", "--dir", dir, "--write",
  ])
  assert_eq(code, 0)
  let (code, out, err) = run(
    ["guardrails", "verify", "--scope", "project", "--dir", dir],
    env=path_with([fake("jq", craft_jq)]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "blocked"), true)
  assert_eq(field(out, "exit"), 2)
  assert_eq(field(out, "jq"), "jq-stand-in")
  assert_eq(field(out, "registered"), true)
  assert_true(str(field(out, "stderr")).has_prefix("BLOCKED"), msg=out)
}

///|
async test "guardrails verify refuses without jq, without a script, and a script that lets a push through" {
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
    env=path_with([fake("jq", craft_jq)]),
  )
  assert_eq(code, 7, msg=out)
  assert_eq(codes(out), ["program_failed"])
}
