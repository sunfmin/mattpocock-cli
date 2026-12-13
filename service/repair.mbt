///|
/// The commands of this section: `diagnose`, `integration`, `tickets`.
async fn repair_op(op : @core.Op) -> Json {
  match (op.command, op.verb) {
    ("diagnose", "loop") => diagnose_loop(op)
    ("diagnose", "repeat") => diagnose_repeat(op)
    ("diagnose", "tag") => diagnose_tag(op)
    ("diagnose", "cleanup") => diagnose_cleanup(op)
    ("diagnose", "mutation") => diagnose_mutation(op)
    ("tickets", "mark") => tickets_mark(op)
    ("integration", "branch") => integration_branch(op)
    ("integration", "worktree") => integration_worktree(op)
    ("integration", "merge") => integration_merge(op)
    ("integration", "pr") => integration_pr(op)
    _ => op.unknown()
  }
}

///|
/// The refusal when git cannot be run.
fn[T] repair_no_git(why : String) -> T raise {
  @core.refuse(
    NoGit,
    "`git` cannot be run: \{why}",
    "install git, or put it on PATH; `\{@core.binary} doctor` checks",
  )
}

///|
/// `git -C dir args`, its exit code whatever it is; refused `no_git`.
async fn repair_git(dir : String, args : Array[String]) -> Ran {
  match git(dir, args) {
    Err(why) => repair_no_git(why)
    Ok(ran) => ran
  }
}

///|
/// `text` trimmed of line ends and spaces.
fn repair_trim(text : String) -> String {
  text.trim(chars="\n\r ").to_owned()
}

///|
/// The repository's shared git directory, absolute: where the records this
/// section keeps live, outside every work tree.
async fn repair_common_dir(top : String) -> String {
  let dir = repair_trim(
    git_out(top, ["rev-parse", "--path-format=absolute", "--git-common-dir"]),
  )
  dir
}

///|
/// The commit `rev` names in `dir`'s repository, refused `bad_ref`.
async fn repair_commit(dir : String, rev : String, what : String) -> String {
  let ran = repair_git(dir, [
    "rev-parse",
    "--verify",
    "--quiet",
    rev + "^{commit}",
  ])
  if ran.code != 0 {
    @core.refuse(
      BadRef,
      "`\{rev}` does not resolve to a commit: \{what}",
      "give a branch or commit the repository has; `git branch -a` lists them",
    )
  }
  repair_trim(ran.out)
}

///|
/// `diagnose loop`: the human-in-the-loop script, or with `--parse` the
/// captured values of its output.
async fn diagnose_loop(op : @core.Op) -> Json {
  let parse = op.value("parse")
  if parse != "" {
    let captured = @core.diagnose_captured(read_need(parse))
    if captured.is_empty() {
      @core.refuse(
        BadInput,
        "`\{parse}` ends with no `KEY=VALUE` line",
        "give the whole output of the script, run to its end: it prints the captured values last",
      )
    }
    let values : Map[String, Json] = Map([])
    for pair in captured {
      values[pair.0] = Json::string(pair.1)
    }
    return {
      "captured": Json::object(values),
      "order": @core.json_texts(captured.map(p => p.0)),
    }
  }
  let file = op.value("file")
  if file == "" {
    @core.refuse(
      Usage,
      "`diagnose loop` takes the steps' file (`-` for stdin), or `--parse <output>`",
      "run `\{@core.binary} diagnose --help`",
    )
  }
  let out = op.need("out", "script path")
  let lines = @core.diagnose_loop_lines(read_need(file))
  let script = @core.diagnose_loop_script(
    @core.pinned(@core.diagnose_loop_template),
    lines,
  )
  let changes = match @core.change_to(out, read_maybe(out), script) {
    Some(change) => [change]
    None => []
  }
  let captures = lines.filter_map(l => {
    match l {
      Capture(name, _) => Some(name)
      Step(_) => None
    }
  })
  wrote(changes, op.flag("write"), extra={
    "script": Json::string(absolute_path(out)),
    "captures": @core.json_texts(captures),
    "run": Json::string("bash \{@core.shell_word(absolute_path(out))}"),
    "then": Json::string(
      "Run the script in the person's terminal (they follow its prompts), save its output, then `\{@core.binary} diagnose loop --parse <output>` reads the captured values back.",
    ),
  })
}

///|
/// `diagnose repeat`: the given command run `--runs` times, each verdict.
async fn diagnose_repeat(op : @core.Op) -> Json {
  let command = op.need("run", "command")
  let runs = op.count("runs", default=10)
  let tail = op.count("tail", default=5)
  let expect = if op.value("expect") == "" {
    ""
  } else {
    op.choice("expect", ["red", "green"])
  }
  let dir = op.value("dir")
  let symptom_file = op.value("symptom")
  let symptom = if symptom_file == "" {
    None
  } else {
    read_maybe(symptom_file).map(repair_trim)
  }
  let done = []
  let mut first_red : String? = None
  for _ in 0..<runs {
    let start = @env.now()
    guard program_maybe("/bin/sh", ["-c", command], dir~) is Some(ran) else {
      @core.refuse(
        NoProgram,
        "`/bin/sh` cannot run in `\{dir}`",
        "give `--dir` a directory that exists",
      )
    }
    let ms = (@env.now() - start).reinterpret_as_int64()
    let lines = @core.text_lines(ran.out + ran.err)
    let last = lines[if lines.length() > tail {
      lines.length() - tail
    } else {
      0
    }:].to_owned()
    if ran.code != 0 && first_red is None {
      first_red = Some(last.join("\n"))
    }
    done.push(@core.DiagnoseRun::{
      code: ran.code,
      ms,
      tail: last,
      symptom: symptom.map(s => (ran.out + ran.err).contains(s)),
    })
  }
  let (object, faults) = @core.diagnose_repeat_report(command, done, expect)
  let answer = if symptom_file != "" &&
    symptom is None &&
    first_red is Some(red) {
    // Phase 2: the first red output, kept for later runs to compare with.
    let change = @core.FileChange::Create(path=symptom_file, text=red + "\n")
    object["symptom"] = Json::string(red)
    wrote([change], op.flag("write"), extra=object)
  } else {
    if symptom is Some(s) {
      object["symptom"] = Json::string(s)
    }
    Json::object(object)
  }
  @core.report(answer, faults)
}

///|
/// The tags `diagnose tag` recorded in the repository at `top`, and the
/// record's path.
async fn diagnose_record(top : String) -> (String, String?) {
  let path = repair_common_dir(top) + "/diagnose-tags"
  (path, read_maybe(path))
}

///|
/// `diagnose tag`: a fresh `[DEBUG-xxxx]` prefix, recorded.
async fn diagnose_tag(op : @core.Op) -> Json {
  let top = repo_top(op.value("dir"))
  let (record, text) = diagnose_record(top)
  let recorded = @core.diagnose_recorded(text.unwrap_or(""))
  let found = repair_git(top, [
    "grep", "--untracked", "-I", "-h", "-o", "-i", "-E", "DEBUG-[0-9a-f]{4}",
  ])
  let taken = recorded + @core.diagnose_tags_in(found.out)
  guard @core.diagnose_tag_pick(top + "\n" + recorded.join("\n"), taken)
    is Some(tag) else {
    @core.refuse(
      Conflict,
      "every 4-hex tag is taken in `\{top}`",
      "run `\{@core.binary} diagnose cleanup` and remove the leftovers first",
    )
  }
  let before = text.unwrap_or("")
  let after = if before == "" || before.has_suffix("\n") {
    before + tag + "\n"
  } else {
    before + "\n" + tag + "\n"
  }
  let changes = match @core.change_to(record, text, after) {
    Some(change) => [change]
    None => []
  }
  wrote(changes, op.flag("write"), extra={
    "tag": Json::string(tag),
    "prefix": Json::string("[DEBUG-\{tag}]"),
    "record": Json::string(record),
  })
}

///|
/// `diagnose cleanup`: every debug line left in the work tree.
async fn diagnose_cleanup(op : @core.Op) -> Json {
  let top = repo_top(op.value("dir"))
  let recorded = @core.diagnose_recorded(diagnose_record(top).1.unwrap_or(""))
  let patterns = ["-e", "\\[DEBUG-"]
  for tag in recorded {
    patterns.append(["-e", "DEBUG-" + tag])
  }
  let ran = repair_git(
    top,
    ["grep", "--untracked", "-I", "-n", "--null", "-i", "-E"] + patterns,
  )
  if ran.code > 1 {
    @core.refuse(
      ProgramFailed,
      "`git grep` exited \{ran.code}: \{repair_trim(ran.err)}",
      "read what it printed, fix that, and run the command again",
    )
  }
  let leftovers = @core.diagnose_leftovers(ran.out, recorded)
  @core.report(
    {
      "tags": @core.json_texts(recorded),
      "leftovers": Json::array(leftovers.map(l => ToJson::to_json(l))),
      "clean": Json::boolean(leftovers.is_empty()),
    },
    if leftovers.is_empty() {
      []
    } else {
      [
        {
          code: Found,
          message: "\{leftovers.length()} debug lines remain, the first `\{leftovers[0].path}:\{leftovers[0].line}`",
          fix: "remove each line `leftovers` names (this command never deletes them), then run it again",
        },
      ]
    },
  )
}

///|
/// `diagnose mutation`: the diff a forced mutation made, refused when empty.
async fn diagnose_mutation(op : @core.Op) -> Json {
  let file = op.value("file")
  if file == "" {
    @core.refuse(
      Usage,
      "`diagnose mutation` takes the mutated file: `diagnose mutation <file> --pristine <copy>`",
      "give the file the mutation was forced in",
    )
  }
  let pristine = op.value("pristine")
  let rev = op.value("ref")
  let dir = op.value("dir")
  if (pristine == "") == (rev == "") {
    @core.refuse(
      Usage,
      "`diagnose mutation` takes one of `--pristine <copy>` and `--ref <rev>`",
      "give the pristine copy you saved, or the commit holding the code before the mutation",
    )
  }
  if read_maybe(join(dir, file)) is None {
    @core.refuse(
      Unreadable,
      "`\{file}` cannot be read",
      "give the mutated file's path",
    )
  }
  let (against, ran) = if pristine != "" {
    if read_maybe(join(dir, pristine)) is None {
      @core.refuse(
        Unreadable,
        "`\{pristine}` cannot be read",
        "give the pristine copy's path",
      )
    }
    (pristine, repair_git(dir, ["diff", "--no-index", "--", pristine, file]))
  } else {
    repair_commit(dir, rev, "the code before the mutation") |> ignore
    (rev, repair_git(dir, ["diff", rev, "--", file]))
  }
  if ran.code > 1 || (rev != "" && ran.code != 0) {
    @core.refuse(
      ProgramFailed,
      "`git diff` exited \{ran.code}: \{repair_trim(ran.err)}",
      "read what it printed, fix that, and run the command again",
    )
  }
  if ran.out == "" {
    @core.refuse(
      EmptyChange,
      "`\{file}` holds what `\{against}` holds: the forced mutation never landed",
      "make the mutation again, check it saved, and watch the test go red against it before trusting the red",
    )
  }
  {
    "file": Json::string(file),
    "against": Json::string(against),
    "landed": Json::boolean(true),
    "diff": Json::string(ran.out),
  }
}

///|
/// `tickets mark`: a ticket's status set in its list, reversible.
async fn tickets_mark(op : @core.Op) -> Json {
  let file = op.value("file")
  let id = op.need("id", "id")
  let status = op.choice("status", ["open", "claimed", "done"])
  let dry_run = op.flag("dry-run")
  if file == "" || file == "-" {
    @core.refuse(
      NeedsFile,
      "`tickets mark` writes its list back, and cannot write stdin",
      "give the ticket list's file",
    )
  }
  let before_text = read_need(file)
  let json = @json.parse(before_text) catch {
    e =>
      @core.refuse(
        BadInput,
        "`\{file}` is not JSON: \{e}",
        "write it as one JSON object, as `\{@core.binary} tickets --help` shows",
      )
  }
  let (after, before) = @core.tickets_mark(json, id, status)
  let changed = before != status
  let path = absolute_path(file)
  if changed {
    apply(
      [Edit(path~, before=before_text, after=after.stringify(indent=2) + "\n")],
      !dry_run,
    )
  }
  let board = match @core.Tickets::read(after) {
    Ok(list) => ToJson::to_json(list.board())
    Err(_) => Json::null()
  }
  {
    "file": Json::string(path),
    "id": Json::string(id),
    "status": Json::string(status),
    "before": Json::string(before),
    "changed": Json::boolean(changed),
    "dry_run": Json::boolean(dry_run),
    "undo": if changed {
      @core.json_texts([
        @core.command_line([
          "tickets", "mark", path, "--id", id, "--status", before,
        ]),
      ])
    } else {
      Json::null()
    },
    "board": board,
  }
}

///|
/// The default branch: `origin/HEAD`'s, as `(name, ref)`; `None` without
/// one.
async fn integration_default(top : String) -> (String, String)? {
  let ran = repair_git(top, [
    "symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD",
  ])
  let full = repair_trim(ran.out)
  if ran.code != 0 || full == "" {
    return None
  }
  let name = full.strip_prefix("origin/").map(s => s.to_owned()).unwrap_or(full)
  Some((name, full))
}

///|
/// Refused `invalid` when `name` is not a branch name git takes.
async fn integration_branch_name(top : String, name : String) -> Unit {
  let ran = repair_git(top, ["check-ref-format", "--branch", name])
  if ran.code != 0 {
    @core.refuse(
      Invalid,
      "`\{name}` is not a branch name git takes",
      "name it with letters, digits, `-` and `/`, such as `spec-12-checkout`",
    )
  }
}

///|
/// Whether the branch `name` exists in the repository at `top`.
async fn integration_has_branch(top : String, name : String) -> Bool {
  repair_git(top, ["show-ref", "--verify", "--quiet", "refs/heads/" + name]).code ==
  0
}

///|
/// `integration branch`: the integration branch made from the default
/// branch.
async fn integration_branch(op : @core.Op) -> Json {
  let top = repo_top(op.value("dir"))
  let name = op.need("branch", "integration branch")
  integration_branch_name(top, name)
  if integration_has_branch(top, name) {
    @core.refuse(
      Conflict,
      "the branch `\{name}` exists",
      "choose another name; or, to go on with it, skip this step",
    )
  }
  let from = match op.value("from") {
    "" =>
      match integration_default(top) {
        Some((_, full)) => full
        None =>
          @core.refuse(
            NotConfigured,
            "`refs/remotes/origin/HEAD` is not set: the default branch is unknown",
            "give `--from <default branch>`, or run `git remote set-head origin --auto`",
          )
      }
    from => from
  }
  let commit = repair_commit(top, from, "the default branch")
  let command = ["git", "branch", name, commit]
  let write = op.flag("write")
  if write {
    git_out(top, command[1:].to_owned()) |> ignore
  }
  let object : Map[String, Json] = {
    "branch": Json::string(name),
    "from": Json::string(from),
    "commit": Json::string(commit),
    "write": Json::boolean(write),
    "commands": @core.json_texts([
      "git -C \{@core.shell_word(top)} " +
      command[1:].map(@core.shell_word).join(" "),
    ]),
    "undo": @core.json_texts([
      "git -C \{@core.shell_word(top)} branch -D \{@core.shell_word(name)}",
    ]),
  }
  if !write {
    object["next"] = Json::string(
      "This is a preview: nothing was run. Run it again with `--write` to make the branch.",
    )
  }
  Json::object(object)
}

///|
/// `integration worktree`: `create`, `check` or `remove` an implementer's
/// worktree.
async fn integration_worktree(op : @core.Op) -> Json {
  match op.value("action") {
    "create" => integration_worktree_create(op)
    "check" => integration_worktree_check(op)
    "remove" => integration_worktree_remove(op)
    other =>
      @core.refuse(
        Usage,
        "`integration worktree` takes `create`, `check` or `remove`, not `\{other}`",
        "run `\{@core.binary} integration --help`",
      )
  }
}

///|
/// The manifest's path in the repository at `top`, its text, and the
/// worktrees it records.
async fn integration_manifest_at(
  top : String,
) -> (String, String?, Array[@core.IntegrationWorktree]) {
  let path = repair_common_dir(top) + "/mattpocock-cli-worktrees.json"
  let text = read_maybe(path)
  (path, text, @core.integration_manifest(text))
}

///|
/// The manifest change that records `after`: removed once empty.
fn integration_manifest_change(
  path : String,
  text : String?,
  after : Array[@core.IntegrationWorktree],
) -> Array[@core.FileChange] {
  match (text, after) {
    (Some(before), []) => [Delete(path~, before~)]
    (None, []) => []
    _ =>
      match
        @core.change_to(path, text, @core.integration_manifest_text(after)) {
        Some(change) => [change]
        None => []
      }
  }
}

///|
/// `integration worktree create --ticket <id>`: a worktree and branch based
/// on the integration branch's tip, recorded in the manifest.
async fn integration_worktree_create(op : @core.Op) -> Json {
  let top = repo_top(op.value("dir"))
  let base = op.need("branch", "integration branch")
  let ticket = op.need("ticket", "ticket id")
  if !integration_has_branch(top, base) {
    @core.refuse(
      BadRef,
      "no branch `\{base}`",
      "make it first: `\{@core.binary} integration branch --branch \{base} --write`",
    )
  }
  let branch = base + "-" + ticket
  integration_branch_name(top, branch)
  let (manifest, text, worktrees) = integration_manifest_at(top)
  let path = manifest
    .strip_suffix(".json")
    .map(s => s.to_owned())
    .unwrap_or(manifest) +
    "/" +
    ticket
  if worktrees.iter().any(w => w.ticket == ticket) ||
    integration_has_branch(top, branch) ||
    @fs.exists(path) {
    @core.refuse(
      Conflict,
      "ticket `\{ticket}` has a worktree or branch already (`\{branch}`)",
      "work in it (`\{path}`), or remove it first: `\{@core.binary} integration worktree remove --ticket \{ticket} --write`",
    )
  }
  let changes = integration_manifest_change(
    manifest,
    text,
    worktrees + [{ ticket, branch, path, base, }],
  )
  let write = op.flag("write")
  apply(changes, false)
  let command = ["worktree", "add", "-b", branch, path, base]
  if write {
    git_out(top, command) |> ignore
    apply(changes, true)
  }
  let q = @core.shell_word
  let undo = [
      "git -C \{q(top)} worktree remove \{q(path)}",
      "git -C \{q(top)} branch -D \{q(branch)}",
    ] +
    changes.map(c => c.undo())
  let object : Map[String, Json] = {
    "ticket": Json::string(ticket),
    "branch": Json::string(branch),
    "path": Json::string(path),
    "base": Json::string(base),
    "write": Json::boolean(write),
    "commands": @core.json_texts([
      "git -C \{q(top)} " + command.map(q).join(" "),
    ]),
    "manifest": Json::string(manifest),
    "undo": @core.json_texts(undo),
  }
  if !write {
    object["next"] = Json::string(
      "This is a preview: nothing was run. Run it again with `--write` to make the worktree.",
    )
  }
  Json::object(object)
}

///|
/// `integration worktree check`: whether the worktree at `--dir` is based
/// on the integration branch's tip; with `--write`, reset onto it when not.
async fn integration_worktree_check(op : @core.Op) -> Json {
  let dir = op.value("dir")
  let top = repo_top(dir)
  let base = op.need("branch", "integration branch")
  let tip = repair_commit(top, base, "the integration branch")
  let head = repair_commit(top, "HEAD", "the worktree's commit")
  let merge_base = repair_trim(repair_git(top, ["merge-base", "HEAD", tip]).out)
  let based = merge_base == tip
  let q = @core.shell_word
  let reset = "git -C \{q(top)} reset --keep \{q(tip)}"
  let object : Map[String, Json] = {
    "worktree": Json::string(top),
    "branch": Json::string(base),
    "tip": Json::string(tip),
    "head": Json::string(head),
    "merge_base": Json::string(merge_base),
    "based": Json::boolean(based),
  }
  if based {
    return Json::object(object)
  }
  if !op.flag("write") {
    object["commands"] = @core.json_texts([reset])
    return @core.report(Json::object(object), [
      {
        code: Found,
        message: "the worktree is not based on `\{base}`'s tip \{tip}",
        fix: "reset onto it: run again with `--write` (it runs `\{reset}`, keeping no uncommitted change it would lose)",
      },
    ])
  }
  let ran = repair_git(top, ["reset", "--keep", tip])
  if ran.code != 0 {
    @core.refuse(
      Conflict,
      "`git reset --keep` refused: \{repair_trim(ran.err)}",
      "commit or set aside the uncommitted changes, then run it again",
    )
  }
  object["based"] = Json::boolean(true)
  object["reset"] = Json::boolean(true)
  object["undo"] = @core.json_texts(["git -C \{q(top)} reset --keep \{q(head)}"])
  Json::object(object)
}

///|
/// `integration worktree remove --all|--ticket <id>`: the worktrees it
/// made, removed; refused, removing none, when one holds uncommitted work.
async fn integration_worktree_remove(op : @core.Op) -> Json {
  let top = repo_top(op.value("dir"))
  let tickets = op.values("ticket")
  let all = op.flag("all")
  if all == !tickets.is_empty() {
    @core.refuse(
      Usage,
      "`integration worktree remove` takes `--all` or `--ticket <id>`",
      "give `--all` once every ticket is merged",
    )
  }
  let (manifest, text, worktrees) = integration_manifest_at(top)
  let gone = worktrees.filter(w => all || tickets.contains(w.ticket))
  let faults : Array[@core.Fault] = []
  for t in tickets {
    if !worktrees.iter().any(w => w.ticket == t) {
      faults.push({
        code: NoSuchId,
        message: "no worktree for ticket `\{t}` in the manifest",
        fix: "`\{@core.binary} integration worktree remove --all` lists those it made",
      })
    }
  }
  for w in gone {
    if is_dir(w.path) {
      let status = repair_git(w.path, ["status", "--porcelain"])
      if repair_trim(status.out) != "" {
        faults.push({
          code: Conflict,
          message: "`\{w.path}` (ticket `\{w.ticket}`) has uncommitted changes",
          fix: "commit them or set them aside there, then run it again; nothing was removed",
        })
      }
    }
  }
  if !faults.is_empty() {
    raise @core.Refuse(FixedArray::from_array(faults))
  }
  let changes = integration_manifest_change(
    manifest,
    text,
    worktrees.filter(w => !gone.contains(w)),
  )
  apply(changes, false)
  let q = @core.shell_word
  let commands = []
  for w in gone {
    if is_dir(w.path) {
      commands.push(["worktree", "remove", w.path])
    }
  }
  let write = op.flag("write")
  if write {
    for c in commands {
      git_out(top, c) |> ignore
    }
    apply(changes, true)
  }
  let undo = gone.map(w => {
      "git -C \{q(top)} worktree add \{q(w.path)} \{q(w.branch)}"
    }) +
    changes.map(c => c.undo())
  let object : Map[String, Json] = {
    "removed": Json::array(gone.map(w => ToJson::to_json(w))),
    "write": Json::boolean(write),
    "commands": @core.json_texts(
      commands.map(c => "git -C \{q(top)} " + c.map(q).join(" ")),
    ),
    "undo": @core.json_texts(undo),
    "kept_branches": @core.json_texts(gone.map(w => w.branch)),
  }
  if !write {
    object["next"] = Json::string(
      "This is a preview: nothing was run. Run it again with `--write` to remove them; their branches stay.",
    )
  }
  Json::object(object)
}

///|
/// `integration merge --from <branch>`: `from` merged into the branch
/// checked out at `--dir`; refused, and aborted, on conflict.
async fn integration_merge(op : @core.Op) -> Json {
  let top = repo_top(op.value("dir"))
  let from = op.need("from", "branch")
  let into = repair_trim(repair_git(top, ["branch", "--show-current"]).out)
  let want = op.value("into")
  if want != "" && want != into {
    @core.refuse(
      Conflict,
      "`\{top}` has `\{if into == "" { "a detached HEAD" } else { into }}` checked out, not `\{want}`",
      "run it in the worktree that has `\{want}` checked out, or `git switch \{want}` there first",
    )
  }
  let source = repair_commit(top, from, "the branch to merge")
  let head = repair_commit(top, "HEAD", "the branch to merge into")
  let q = @core.shell_word
  let object : Map[String, Json] = {
    "from": Json::string(from),
    "into": Json::string(into),
    "head": Json::string(head),
  }
  if repair_git(top, ["merge-base", "--is-ancestor", source, "HEAD"]).code == 0 {
    object["changed"] = Json::boolean(false)
    object["up_to_date"] = Json::boolean(true)
    return Json::object(object)
  }
  if repair_trim(
      repair_git(top, ["status", "--porcelain", "--untracked-files=no"]).out,
    ) !=
    "" {
    @core.refuse(
      Conflict,
      "`\{top}` has uncommitted changes",
      "commit them first: a merge starts from a clean tree",
    )
  }
  let merge = "git -C \{q(top)} merge --no-edit \{q(from)}"
  let write = op.flag("write")
  if !write {
    // A dry merge: the conflicts it would meet, touching nothing.
    let tree = repair_git(top, [
      "merge-tree", "--write-tree", "--name-only", "--no-messages", "HEAD", source,
    ])
    let conflicts = if tree.code == 1 {
      @core.text_lines(tree.out)[1:].to_owned()
    } else {
      []
    }
    object["write"] = Json::boolean(false)
    object["commands"] = @core.json_texts([merge])
    object["conflicts"] = @core.json_texts(conflicts)
    object["next"] = Json::string(
      if conflicts.is_empty() {
        "This is a preview: nothing was run. Run it again with `--write` to merge."
      } else {
        "This merge would conflict: run with `--write` and it refuses, aborting; leave the resolution to an agent."
      },
    )
    return Json::object(object)
  }
  let ran = repair_git(top, ["merge", "--no-edit", from])
  if ran.code != 0 {
    let conflicted = @core.text_lines(
      repair_git(top, ["diff", "--name-only", "--diff-filter=U"]).out,
    )
    repair_git(top, ["merge", "--abort"]) |> ignore
    @core.refuse(
      Conflict,
      "merging `\{from}` into `\{into}` conflicts\{if conflicted.is_empty() { ": " + repair_trim(ran.err + ran.out) } else { " in " + conflicted.map(c => "`" + c + "`").join(", ")}}; the merge was aborted",
      "hand the resolution to an agent: in `\{top}`, `git merge \{from}`, resolve each file, commit",
    )
  }
  object["write"] = Json::boolean(true)
  object["changed"] = Json::boolean(true)
  object["merged"] = Json::string(repair_commit(top, "HEAD", "the merge"))
  object["commands"] = @core.json_texts([merge])
  object["undo"] = @core.json_texts(["git -C \{q(top)} reset --keep \{q(head)}"])
  Json::object(object)
}

///|
/// `integration pr open|ready`: the exact lines that open the draft PR or
/// MR, or comment the review on it and mark it ready. It runs none of them.
async fn integration_pr(op : @core.Op) -> Json {
  let action = op.value("action")
  if action != "open" && action != "ready" {
    @core.refuse(
      Usage,
      "`integration pr` takes `open` or `ready`, not `\{action}`",
      "run `\{@core.binary} integration --help`",
    )
  }
  let dir = op.value("dir")
  let host = match op.value("host") {
    "" => {
      let origin = match git(dir, ["remote", "get-url", "origin"]) {
        Ok(ran) if ran.code == 0 => repair_trim(ran.out)
        _ => ""
      }
      @core.host_kind(origin)
    }
    _ => op.choice("host", ["github", "gitlab"])
  }
  if host != "github" && host != "gitlab" {
    @core.refuse(
      NotConfigured,
      "`origin` is neither on GitHub nor on GitLab",
      "give `--host github` or `--host gitlab`; or, with no PR surface, close each ticket the tracker's way",
    )
  }
  if action == "ready" {
    let pr = op.need("pr", "number")
    let reports = []
    for path in op.values("report") {
      reports.push((absolute_path(path), read_need(path)))
    }
    return {
      "host": Json::string(host),
      "pr": Json::string(pr),
      "commands": @core.json_texts(
        @core.integration_pr_ready(host, pr, reports),
      ),
      "next": Json::string(
        "Rewrite the PR's body first (keeping its closing lines), then run these in the person's workflow; this command ran none of them.",
      ),
    }
  }
  let top = repo_top(dir)
  let branch = op.need("branch", "integration branch")
  let tip = repair_commit(top, branch, "the integration branch")
  let base = match op.value("base") {
    "" =>
      match integration_default(top) {
        Some((name, _)) => name
        None =>
          @core.refuse(
            NotConfigured,
            "`refs/remotes/origin/HEAD` is not set: the default branch is unknown",
            "give `--base <default branch>`, or run `git remote set-head origin --auto`",
          )
      }
    b => b
  }
  let against = if repair_git(top, [
      "rev-parse",
      "--verify",
      "--quiet",
      "origin/" + base + "^{commit}",
    ]).code ==
    0 {
    "origin/" + base
  } else {
    base
  }
  let base_commit = repair_commit(top, against, "the PR's base")
  let ahead = repair_trim(
    git_out(top, ["rev-list", "--count", base_commit + ".." + tip]),
  )
  if ahead == "0" {
    @core.refuse(
      EmptyChange,
      "`\{branch}` has no commit ahead of `\{against}`: a PR cannot open yet",
      "open it after the first merge into `\{branch}` (`\{@core.binary} integration merge`)",
    )
  }
  let closes = []
  let faults : Array[@core.Fault] = []
  for given in op.values("spec") + op.values("ticket") {
    match @core.integration_issue_ref(given) {
      Some(r) => if !closes.contains(r) { closes.push(r) }
      None =>
        faults.push({
          code: Invalid,
          message: "`\{given}` is not an issue number",
          fix: "give the spec's and tickets' issue numbers, such as `12` or `#12`",
        })
    }
  }
  if op.values("spec").is_empty() {
    faults.push({
      code: Usage,
      message: "`integration pr open` takes `--spec <number>`",
      fix: "give the spec's issue number; and each ticket's with `--ticket`",
    })
  }
  if !faults.is_empty() {
    raise @core.Refuse(FixedArray::from_array(faults))
  }
  let title = match op.value("title") {
    "" => "Implement spec \{closes[0]}"
    t => t
  }
  {
    "host": Json::string(host),
    "branch": Json::string(branch),
    "base": Json::string(base),
    "ahead": Json::number(
      @core.text_lines(git_out(top, ["rev-list", base_commit + ".." + tip]))
      .length()
      .to_double(),
    ),
    "closes": @core.json_texts(closes),
    "commands": @core.json_texts(
      @core.integration_pr_open(host, branch, base, title, closes),
    ),
    "next": Json::string(
      "Run these in the person's workflow (a push and a draft PR are remote writes this tool never makes). Rewriting the PR's body comes later, keeping the closing lines.",
    ),
  }
}
