///|
/// A repository with one commit on `main`, its author configured in it, and
/// `origin/HEAD` naming `origin/main` at that commit: what the integration
/// commands read, with no remote to reach.
async fn repair_repo(files : Array[(String, String)]) -> String {
  let dir = repo(files)
  git(dir, ["config", "user.name", "Fixture"]) |> ignore
  git(dir, ["config", "user.email", "fixture@example.com"]) |> ignore
  git(dir, ["update-ref", "refs/remotes/origin/main", "HEAD"]) |> ignore
  git(dir, [
    "symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/main",
  ])
  |> ignore
  dir
}

///|
/// Commits `text` at `path` in `dir`.
async fn repair_commit_file(dir : String, path : String, text : String) -> Unit {
  put(dir, path, text)
  git(dir, ["add", "-A"]) |> ignore
  git(dir, ["commit", "-q", "-m", "change " + path]) |> ignore
}

///|
async test "diagnose loop answers the template with its region and captured lines replaced, and parses the output back" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let steps = file_of(
    "# the export bug\nstep \"Open the app and sign in.\"\n\ncapture ERRORED \"Click \\\"Export\\\". Did it throw? (y/n)\"\ncapture ERROR_MSG \"Paste the error ($HOME stays as typed):\"\n",
  )
  let out_path = dir + "/hitl.sh"
  let (code, out, err) = run([
    "diagnose", "loop", steps, "--out", out_path, "--write",
  ])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "captures"), ["ERRORED", "ERROR_MSG"])
  let script = text_of(dir, "hitl.sh")
  let template = @core.pinned(@core.diagnose_loop_template)
  // The header and both helpers, byte for byte, up to the region.
  let head_end = template.find("# --- edit below").unwrap()
  assert_eq(script[:head_end].to_owned(), template[:head_end].to_owned())
  assert_true(
    script.contains(
      "\nstep \"Open the app and sign in.\"\n\ncapture ERRORED \"Click \\\"Export\\\". Did it throw? (y/n)\"\n",
    ),
  )
  assert_true(
    script.contains(
      "capture ERROR_MSG \"Paste the error (\\$HOME stays as typed):\"",
    ),
  )
  assert_true(
    script.has_suffix(
      "printf '\\n--- Captured ---\\n'\nprintf 'ERRORED=%s\\n' \"$ERRORED\"\nprintf 'ERROR_MSG=%s\\n' \"$ERROR_MSG\"\n",
    ),
  )
  assert_true(!script.contains("localhost:3000"))
  // The person runs it: answers on stdin stand in for them here.
  let answers = file_of("\ny\nboom: $HOME\n")
  let ran = @process.run(
    "/bin/bash",
    [out_path],
    stdin=FromFile(answers),
    stdout=Collect,
    stderr=Collect,
    accepted_exit_code=_ => true,
  )
  let output = file_of(ran.stdout_text())
  let (code, out, _) = run(["diagnose", "loop", "--parse", output])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "captured"), {
    "ERRORED": "y",
    "ERROR_MSG": "boom: $HOME",
  })
  // A preview writes nothing.
  let (_, out, _) = run(["diagnose", "loop", steps, "--out", dir + "/other.sh"])
  assert_eq(field(out, "write"), false)
  assert_eq(text_of(dir, "other.sh"), "")
}

///|
async test "diagnose loop refuses capture names that are no shell identifier, the helper's own, and lines of neither shape, all at once" {
  @scratch.hold()
  defer @scratch.release()
  let steps = file_of(
    "capture 1ST \"q\"\ncapture answer \"q\"\ncapture OK \"q\"\ncapture OK \"again\"\nstep unquoted\nclick here\n",
  )
  let (code, out, _) = run([
    "diagnose",
    "loop",
    steps,
    "--out",
    scratch() + "/x.sh",
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), [
    "invalid", "invalid", "invalid", "bad_input", "bad_input",
  ])
  // Output with no captured line.
  let (code, out, _) = run([
    "diagnose",
    "loop",
    "--parse",
    file_of("it crashed\n"),
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), ["bad_input"])
}

///|
async test "diagnose repeat answers each verdict, the rate, determinism and speed, saves the first red as the symptom and compares later runs" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  // Red every other run: a flaky bug at 50%.
  let flaky = "n=$(cat count 2>/dev/null || echo 0); n=$((n+1)); echo $n > count; echo \"run $n\"; if [ $((n % 2)) = 1 ]; then echo 'TypeError: x is undefined' >&2; exit 1; fi"
  let (code, out, err) = run([
    "diagnose",
    "repeat",
    "--run",
    flaky,
    "--runs",
    "4",
    "--dir",
    dir,
    "--symptom",
    dir + "/symptom.txt",
    "--write",
  ])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "verdicts"), { "red": 2, "green": 2 })
  assert_eq(field(out, "reproduction_rate"), 0.5)
  assert_eq(field(out, "deterministic"), false)
  assert_eq(field(out, "fast"), true)
  let runs = items(field(out, "runs"))
  assert_eq(runs.map(r => str(at(r, "verdict"))), [
    "red", "green", "red", "green",
  ])
  assert_eq(at(runs[0], "tail"), ["run 1", "TypeError: x is undefined"])
  assert_eq(text_of(dir, "symptom.txt"), "run 1\nTypeError: x is undefined\n")
  // Later: the symptom compared, and `--expect green` once fixed.
  put(dir, "symptom.txt", "TypeError: x is undefined\n")
  let (code, out, _) = run([
    "diagnose",
    "repeat",
    "--run",
    "echo fixed",
    "--runs",
    "3",
    "--dir",
    dir,
    "--symptom",
    dir + "/symptom.txt",
    "--expect",
    "green",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "symptom_runs"), 0)
  assert_eq(field(out, "deterministic"), true)
}

///|
async test "diagnose repeat refuses runs off --expect: found, exit 8, and no command: usage" {
  let (code, out, _) = run([
    "diagnose", "repeat", "--run", "echo still broken; exit 3", "--runs", "2", "--expect",
    "green",
  ])
  assert_eq(code, 8)
  assert_eq(codes(out), ["found"])
  assert_eq(field(out, "verdicts"), { "red": 2, "green": 0 })
  let (code, out, _) = run(["diagnose", "repeat"])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
  let (code, out, _) = run([
    "diagnose", "repeat", "--run", "true", "--runs", "0",
  ])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
async test "diagnose tag answers a fresh prefix, the same in preview and write, recorded under .git, unique against the tree" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("app.js", "console.log('hi')\n")])
  let env = path_with([])
  let (code, out, err) = run(["diagnose", "tag", "--dir", dir], env~)
  assert_eq((code, err), (0, ""), msg=out)
  let tag = str(field(out, "tag"))
  assert_eq(tag.length(), 4)
  assert_eq(field(out, "write"), false)
  let (_, out, _) = run(["diagnose", "tag", "--dir", dir, "--write"], env~)
  assert_eq(str(field(out, "tag")), tag)
  assert_eq(text_of(dir, ".git/diagnose-tags"), tag + "\n")
  // The next is another, and one already in the tree is never issued.
  let (_, out, _) = run(["diagnose", "tag", "--dir", dir], env~)
  let next = str(field(out, "tag"))
  assert_true(next != tag)
  put(dir, "app.js", "console.log('[DEBUG-\{next}] x')\n")
  let (_, out, _) = run(["diagnose", "tag", "--dir", dir], env~)
  assert_true(str(field(out, "tag")) != next)
  assert_true(str(field(out, "tag")) != tag)
}

///|
async test "diagnose tag refuses without git: no_git; outside a repository: not_a_repo" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(
    ["diagnose", "tag", "--dir", scratch()],
    env=isolated([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_git"])
  let (code, out, _) = run(
    ["diagnose", "tag", "--dir", scratch()],
    env=path_with([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["not_a_repo"])
}

///|
async test "diagnose cleanup answers a clean tree once the tagged lines are gone" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("app.js", "console.log('hi')\n")])
  let env = path_with([])
  let (code, out, _) = run(["diagnose", "cleanup", "--dir", dir], env~)
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "clean"), true)
  assert_eq(field(out, "leftovers"), [])
}

///|
async test "diagnose cleanup refuses leftovers of a recorded tag and the generic prefix, untracked too: found, exit 8, deleting none" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("app.js", "console.log('hi')\n")])
  let env = path_with([])
  let (_, out, _) = run(["diagnose", "tag", "--dir", dir, "--write"], env~)
  let tag = str(field(out, "tag"))
  put(
    dir,
    "app.js",
    "console.log('hi')\nconsole.log('[DEBUG-\{tag}] cart', cart)\n",
  )
  put(dir, "new.py", "print('[DEBUG-zz] untagged')\n")
  let (code, out, _) = run(["diagnose", "cleanup", "--dir", dir], env~)
  assert_eq(code, 8)
  assert_eq(codes(out), ["found"])
  assert_eq(field(out, "tags"), [tag])
  let left = items(field(out, "leftovers")).map(l => {
    (str(at(l, "path")), at(l, "line"), str(at(l, "tag")), at(l, "recorded"))
  })
  assert_eq(left, [("app.js", 2, tag, true), ("new.py", 1, "", false)])
  assert_true(text_of(dir, "new.py") != "")
  let (code, out, _) = run(
    ["diagnose", "cleanup", "--dir", dir],
    env=isolated([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_git"])
}

///|
async test "diagnose mutation answers the diff against a pristine copy and against a ref" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("cart.js", "return total\n")])
  let env = path_with([])
  put(dir, "cart.pristine.js", "return total\n")
  put(dir, "cart.js", "return total + 1\n")
  let (code, out, err) = run(
    [
      "diagnose", "mutation", "cart.js", "--pristine", "cart.pristine.js", "--dir",
      dir,
    ],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "landed"), true)
  assert_true(str(field(out, "diff")).contains("+return total + 1"))
  let (code, out, _) = run(
    ["diagnose", "mutation", "cart.js", "--ref", "HEAD", "--dir", dir],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_true(str(field(out, "diff")).contains("-return total\n"))
}

///|
async test "diagnose mutation refuses an empty diff: the mutation never landed, empty_change, exit 7" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("cart.js", "return total\n")])
  let env = path_with([])
  put(dir, "cart.pristine.js", "return total\n")
  let (code, out, _) = run(
    [
      "diagnose", "mutation", "cart.js", "--pristine", "cart.pristine.js", "--dir",
      dir,
    ],
    env~,
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["empty_change"])
  let (code, out, _) = run(
    ["diagnose", "mutation", "cart.js", "--ref", "HEAD", "--dir", dir],
    env~,
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["empty_change"])
  let (_, out, _) = run(
    ["diagnose", "mutation", "cart.js", "--ref", "nope", "--dir", dir],
    env~,
  )
  assert_eq(codes(out), ["bad_ref"])
  let (_, out, _) = run(
    ["diagnose", "mutation", "cart.js", "--ref", "HEAD", "--dir", dir],
    env=isolated([]),
  )
  assert_eq(codes(out), ["no_git"])
  let (code, out, _) = run(
    ["diagnose", "mutation", "cart.js", "--dir", dir],
    env~,
  )
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
async test "tickets mark answers the status set, the board after, and an undo that takes it back" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "tickets.json", tickets)
  let file = dir + "/tickets.json"
  let (code, out, err) = run([
    "tickets", "mark", file, "--id", "pay", "--status", "done", "--dry-run",
  ])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "before"), "open")
  assert_eq(field(out, "changed"), true)
  assert_eq(text_of(dir, "tickets.json"), tickets)
  let (code, out, _) = run([
    "tickets", "mark", file, "--id", "pay", "--status", "done",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(at(field(out, "board"), "ready"), [
    { "id": "mail", "title": "Mail a receipt" },
  ])
  let (_, board, _) = run(["tickets", "ready", file])
  assert_eq(at(@json.parse(board), "done"), 2)
  // Marked again: nothing changes.
  let (_, again, _) = run([
    "tickets", "mark", file, "--id", "pay", "--status", "done",
  ])
  assert_eq(field(again, "changed"), false)
  // Its undo restores the status.
  let undo = str(items(field(out, "undo"))[0])
  let words = undo.split(" ").map(w => w.to_owned()).collect()
  let (code, _, _) = run(words[1:].to_owned())
  assert_eq(code, 0)
  let (_, board, _) = run(["tickets", "ready", file])
  assert_eq(at(@json.parse(board), "done"), 1)
}

///|
async test "tickets mark refuses an id the list lacks: no_such_id, exit 5; stdin: needs_file; a bad status: usage" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "tickets.json", tickets)
  let file = dir + "/tickets.json"
  let (code, out, _) = run([
    "tickets", "mark", file, "--id", "ship", "--status", "done",
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["no_such_id"])
  assert_eq(text_of(dir, "tickets.json"), tickets)
  let (_, out, _) = run(
    ["tickets", "mark", "-", "--id", "pay", "--status", "done"],
    stdin=file,
  )
  assert_eq(codes(out), ["needs_file"])
  let (code, _, _) = run([
    "tickets", "mark", file, "--id", "pay", "--status", "merged",
  ])
  assert_eq(code, 2)
}

///|
async test "integration branch answers the branch made from origin/HEAD, previewed first" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("a.txt", "a\n")])
  let env = path_with([])
  let (code, out, err) = run(
    ["integration", "branch", "--branch", "spec-12", "--dir", dir],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "from"), "origin/main")
  assert_eq(git(dir, ["branch", "--list", "spec-12"]), "")
  let (code, out, _) = run(
    ["integration", "branch", "--branch", "spec-12", "--dir", dir, "--write"],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(
    git(dir, ["rev-parse", "spec-12"]),
    git(dir, ["rev-parse", "origin/main"]),
  )
  assert_eq(git(dir, ["branch", "--show-current"]), "main\n")
}

///|
async test "integration branch refuses an existing branch: conflict; no origin/HEAD: not_configured; no git: no_git" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("a.txt", "a\n")])
  let env = path_with([])
  let (code, out, _) = run(
    ["integration", "branch", "--branch", "main", "--dir", dir],
    env~,
  )
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  let bare = repo([("a.txt", "a\n")])
  let (_, out, _) = run(
    ["integration", "branch", "--branch", "spec-12", "--dir", bare],
    env~,
  )
  assert_eq(codes(out), ["not_configured"])
  let (_, out, _) = run(
    ["integration", "branch", "--branch", "bad..name", "--dir", dir],
    env~,
  )
  assert_eq(codes(out), ["invalid"])
  let (_, out, _) = run(
    ["integration", "branch", "--branch", "spec-12", "--dir", dir],
    env=isolated([]),
  )
  assert_eq(codes(out), ["no_git"])
}

///|
async test "integration worktree answers create on the integration tip, check based or reset onto it, and remove of those it made" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("a.txt", "a\n")])
  let env = path_with([])
  git(dir, ["branch", "spec-12"]) |> ignore
  let (code, out, err) = run(
    [
      "integration", "worktree", "create", "--branch", "spec-12", "--ticket", "pay",
      "--dir", dir, "--write",
    ],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "branch"), "spec-12-pay")
  let path = str(field(out, "path"))
  assert_true(path.contains("/.git/mattpocock-cli-worktrees/pay"))
  assert_true(text_of(path, "a.txt") == "a\n")
  assert_true(
    text_of(dir, ".git/mattpocock-cli-worktrees.json").contains(
      "\"spec-12-pay\"",
    ),
  )
  let (code, out, _) = run(
    ["integration", "worktree", "check", "--branch", "spec-12", "--dir", path],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "based"), true)
  // The integration branch moves on: the worktree is behind, then reset.
  git(dir, ["switch", "-q", "spec-12"]) |> ignore
  repair_commit_file(dir, "b.txt", "b\n")
  git(dir, ["switch", "-q", "main"]) |> ignore
  git(path, ["reset", "-q", "--hard", "main~0"]) |> ignore
  git(path, ["config", "user.name", "Fixture"]) |> ignore
  repair_commit_file(path, "c.txt", "elsewhere\n")
  let (code, out, _) = run(
    ["integration", "worktree", "check", "--branch", "spec-12", "--dir", path],
    env~,
  )
  assert_eq(code, 8, msg=out)
  assert_eq(field(out, "based"), false)
  let (code, out, _) = run(
    [
      "integration", "worktree", "check", "--branch", "spec-12", "--dir", path, "--write",
    ],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "reset"), true)
  assert_eq(text_of(path, "b.txt"), "b\n")
  // Remove: previewed, then done; the branch stays.
  let (code, out, _) = run(
    ["integration", "worktree", "remove", "--all", "--dir", dir, "--write"],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "kept_branches"), ["spec-12-pay"])
  assert_eq(text_of(path, "a.txt"), "")
  assert_eq(text_of(dir, ".git/mattpocock-cli-worktrees.json"), "")
  assert_true(git(dir, ["branch", "--list", "spec-12-pay"]) != "")
}

///|
async test "integration worktree refuses removing one with uncommitted changes: conflict, removing none; a second create: conflict" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("a.txt", "a\n")])
  let env = path_with([])
  git(dir, ["branch", "spec-12"]) |> ignore
  let (_, out, _) = run(
    [
      "integration", "worktree", "create", "--branch", "spec-12", "--ticket", "pay",
      "--dir", dir, "--write",
    ],
    env~,
  )
  let path = str(field(out, "path"))
  let (code, out, _) = run(
    [
      "integration", "worktree", "create", "--branch", "spec-12", "--ticket", "pay",
      "--dir", dir,
    ],
    env~,
  )
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  put(path, "a.txt", "edited\n")
  let (code, out, _) = run(
    ["integration", "worktree", "remove", "--all", "--dir", dir, "--write"],
    env~,
  )
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  assert_eq(text_of(path, "a.txt"), "edited\n")
  let (_, out, _) = run(
    [
      "integration", "worktree", "create", "--branch", "nope", "--ticket", "x", "--dir",
      dir,
    ],
    env~,
  )
  assert_eq(codes(out), ["bad_ref"])
  let (code, out, _) = run(["integration", "worktree", "--dir", dir], env~)
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
async test "integration merge answers a merge both ways: the tip into an implementer's branch, and its branch into the integration branch" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("a.txt", "a\n")])
  let env = path_with([])
  git(dir, ["branch", "spec-12"]) |> ignore
  git(dir, ["switch", "-q", "-c", "spec-12-pay"]) |> ignore
  repair_commit_file(dir, "pay.txt", "pay\n")
  git(dir, ["switch", "-q", "spec-12"]) |> ignore
  repair_commit_file(dir, "cart.txt", "cart\n")
  git(dir, ["switch", "-q", "spec-12-pay"]) |> ignore
  // The implementer: the integration tip into its branch.
  let (code, out, err) = run(
    [
      "integration", "merge", "--from", "spec-12", "--into", "spec-12-pay", "--dir",
      dir,
    ],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "conflicts"), [])
  assert_eq(text_of(dir, "cart.txt"), "")
  let (code, out, _) = run(
    ["integration", "merge", "--from", "spec-12", "--dir", dir, "--write"],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "changed"), true)
  assert_eq(text_of(dir, "cart.txt"), "cart\n")
  // The merger: its branch into the integration branch.
  git(dir, ["switch", "-q", "spec-12"]) |> ignore
  let (code, out, _) = run(
    [
      "integration", "merge", "--from", "spec-12-pay", "--into", "spec-12", "--dir",
      dir, "--write",
    ],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(text_of(dir, "pay.txt"), "pay\n")
  let (_, out, _) = run(
    ["integration", "merge", "--from", "spec-12-pay", "--dir", dir],
    env~,
  )
  assert_eq(field(out, "up_to_date"), true)
}

///|
async test "integration merge refuses a conflict and aborts it: conflict, exit 5, the tree as it was" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("a.txt", "a\n")])
  let env = path_with([])
  git(dir, ["switch", "-q", "-c", "spec-12-pay"]) |> ignore
  repair_commit_file(dir, "a.txt", "pay\n")
  git(dir, ["switch", "-q", "main"]) |> ignore
  repair_commit_file(dir, "a.txt", "cart\n")
  let (code, out, _) = run(
    ["integration", "merge", "--from", "spec-12-pay", "--dir", dir],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "conflicts"), ["a.txt"])
  let (code, out, _) = run(
    ["integration", "merge", "--from", "spec-12-pay", "--dir", dir, "--write"],
    env~,
  )
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  assert_eq(text_of(dir, "a.txt"), "cart\n")
  assert_eq(git(dir, ["status", "--porcelain"]), "")
  let (_, out, _) = run(
    [
      "integration", "merge", "--from", "spec-12-pay", "--into", "spec-12", "--dir",
      dir,
    ],
    env~,
  )
  assert_eq(codes(out), ["conflict"])
}

///|
async test "integration pr answers the push and draft PR lines closing the spec and tickets, and the review comments and ready lines" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("a.txt", "a\n")])
  let env = path_with([])
  git(dir, ["switch", "-q", "-c", "spec-12"]) |> ignore
  repair_commit_file(dir, "pay.txt", "pay\n")
  let (code, out, err) = run(
    [
      "integration", "pr", "open", "--branch", "spec-12", "--spec", "12", "--ticket",
      "13", "--ticket", "#14", "--host", "github", "--dir", dir,
    ],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "closes"), ["#12", "#13", "#14"])
  assert_eq(field(out, "ahead"), 1)
  assert_eq(field(out, "commands"), [
    "git push -u origin spec-12", "gh pr create --draft --base main --head spec-12 --title 'Implement spec #12' --body 'Closes #12\nCloses #13\nCloses #14\n'",
  ])
  // GitLab, from `origin`'s URL.
  git(dir, ["remote", "add", "origin", "https://gitlab.com/acme/shop.git"])
  |> ignore
  let (_, out, _) = run(
    [
      "integration", "pr", "open", "--branch", "spec-12", "--spec", "12", "--dir",
      dir,
    ],
    env~,
  )
  assert_true(
    str(items(field(out, "commands"))[1]).has_prefix(
      "glab mr create --draft --source-branch spec-12 --target-branch main",
    ),
  )
  let report = file_of("Standards: clean.\n")
  let (code, out, _) = run(
    [
      "integration", "pr", "ready", "--pr", "7", "--report", report, "--host", "github",
    ],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "commands"), [
    "gh pr comment 7 --body-file \{report}",
    "gh pr ready 7",
  ])
}

///|
async test "integration pr refuses a branch with no commit ahead: empty_change, exit 7; a host it cannot tell: not_configured" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repair_repo([("a.txt", "a\n")])
  let env = path_with([])
  git(dir, ["branch", "spec-12"]) |> ignore
  let (code, out, _) = run(
    [
      "integration", "pr", "open", "--branch", "spec-12", "--spec", "12", "--host",
      "github", "--dir", dir,
    ],
    env~,
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["empty_change"])
  // Ahead of the local `main` alone: `origin/main`, which has it, is the base.
  git(dir, ["switch", "-q", "spec-12"]) |> ignore
  repair_commit_file(dir, "pay.txt", "pay\n")
  git(dir, ["update-ref", "refs/remotes/origin/main", "spec-12"]) |> ignore
  let (_, out, _) = run(
    [
      "integration", "pr", "open", "--branch", "spec-12", "--spec", "12", "--host",
      "github", "--dir", dir,
    ],
    env~,
  )
  assert_eq(codes(out), ["empty_change"])
  let (code, out, _) = run(
    [
      "integration", "pr", "open", "--branch", "spec-12", "--spec", "12", "--dir",
      dir,
    ],
    env~,
  )
  assert_eq(code, 5)
  assert_eq(codes(out), ["not_configured"])
  let (_, out, _) = run(
    [
      "integration", "pr", "ready", "--pr", "7", "--host", "github", "--report",
      "/nonexistent/report.md",
    ],
    env~,
  )
  assert_eq(codes(out), ["unreadable"])
}
