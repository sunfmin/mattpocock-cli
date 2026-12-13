///|
/// Answers every command: the one function the binary carries a `Request`
/// to. `commands` and `tests` are the binary's command names and its
/// suite's test names, which `coverage` holds the inventory to.
pub async fn handle(
  request : @core.Request,
  commands~ : Array[String],
  tests~ : Array[String],
) -> @core.Answer {
  match request {
    Doctor => doctor()
    Grill(verb) => grill(verb)
    Tickets(verb) => tickets(verb)
    Review(base~, dir~) => review(base, dir)
    Coverage => Coverage(@inventory.coverage(commands, tests))
    Upstream(checkout~, rev~) => upstream(checkout, rev)
    Op(op) => ops(op)
  }
}

///|
/// `doctor`: whether this host can run every command. Each program a
/// command runs, and the commands that refuse `no_git` or `no_program`
/// without it; the rest work.
async fn doctor() -> @core.Answer {
  let findings = []
  match git(".", ["--version"]) {
    Err(_) =>
      findings.push(@core.Finding::{
        finding: "`git` is not on PATH: `review prepare`, `upstream diff`, `integration`, `branch capture`, `architecture hotspots`, `diagnose tag|cleanup|mutation` and `setup remote|migrate` refuse `no_git`; help, grill, tickets and coverage work without it",
        fix: "install git, such as `brew install git`, or put it on PATH",
      })
    Ok(_) => ()
  }
  for needed in doctor_programs {
    let (name, commands) = needed
    let found = match program_maybe("/bin/sh", ["-c", "command -v \{name}"]) {
      Some(ran) => ran.code == 0
      None => false
    }
    if !found {
      findings.push({
        finding: "`\{name}` is not on PATH: \{commands} refuse `no_program` without it",
        fix: "install `\{name}` if you use those commands, or put it on PATH",
      })
    }
  }
  Doctor(findings=FixedArray::from_array(findings))
}

///|
/// Each program besides git a command runs, and the commands that need it.
let doctor_programs : Array[(String, String)] = [
  (
    "gh", "on a GitHub tracker, `setup remote|labels`, `tracker`, `triage queue` and `map record`",
  ),
  (
    "glab", "on a GitLab tracker, `setup remote|labels`, `tracker`, `triage queue` and `map record`",
  ),
  ("bash", "`wizard check`"),
  ("shellcheck", "`wizard check` (it skips the lint when absent)"),
  ("jq", "`guardrails verify`"),
  ("claude", "`handoff launch`"),
  ("npx", "`precommit setup|verify`, `deepmodules prove` and `docs examples`"),
  ("pnpm", "`exercises lint`, and `pm add` and `checks run` in a pnpm project"),
  ("npm", "`pm add` and `checks run` in an npm project"),
]

///|
/// What a program printed and its exit code.
priv struct Ran {
  code : Int32
  out : String
  err : String
}

///|
/// Runs `git -C <dir> <args>`, `env` set over the inherited environment;
/// `Err` when git cannot be run at all.
async fn git(
  dir : String,
  args : Array[String],
  env~ : Map[String, String] = Map([]),
) -> Result[Ran, String] {
  try {
    let ran = @process.run(
      "git",
      ["-C", dir] + args,
      extra_env=env,
      stdin=Empty,
      stdout=Collect,
      stderr=Collect,
      accepted_exit_code=_ => true,
    )
    Ok({ code: ran.exit_code, out: ran.stdout_text(), err: ran.stderr_text(), })
  } catch {
    e => Err(e.to_string())
  }
}

///|
/// The refusal when git cannot be run.
fn no_git(why : String) -> @core.Answer {
  @core.Answer::refuse(
    NoGit,
    "`git` cannot be run: \{why}",
    "install git, or put it on PATH; `\{@core.binary} doctor` checks",
  )
}

///|
/// The text of `file`, or of stdin for `-`.
async fn read_text(file : String) -> Result[String, @core.Fault] {
  try {
    if file == "-" {
      Ok(@utf8.decode(@stdio.stdin.read_all()))
    } else {
      Ok(@fs.read_text(file))
    }
  } catch {
    e =>
      Err({
        code: Unreadable,
        message: "`\{file}` cannot be read: \{e}",
        fix: "give a file that exists and can be read, or `-` for stdin",
      })
  }
}

///|
/// The JSON of `file`, or why it is not.
async fn read_json(file : String) -> Result[Json, @core.Fault] {
  match read_text(file) {
    Err(fault) => Err(fault)
    Ok(text) =>
      Ok(@json.parse(text)) catch {
        e =>
          Err({
            code: BadInput,
            message: "`\{file}` is not JSON: \{e}",
            fix: "write it as one JSON object, as the command's `--help` shows",
          })
      }
  }
}

///|
/// `path` made absolute against the working directory, for an `undo` line
/// that runs from anywhere.
async fn absolute(path : String) -> String {
  @fs.realpath(path) catch {
    _ => path
  }
}

///|
/// Writes `text` to `path` whole: beside it, then renamed over it.
async fn write_whole(path : String, text : String) -> Unit {
  let temp = path + ".mattpocock-cli.tmp"
  @fs.write_text(temp, text, create_mode=CreateOrTruncate)
  @fs.rename(temp, path, replace=true)
}

///|
async fn grill(verb : @core.GrillVerb) -> @core.Answer {
  let file = match verb {
    Next(file~) | Settle(file~, ..) | Reopen(file~, ..) => file
  }
  let tree = match decoded(file, @core.Tree::read) {
    Err(refused) => return refused
    Ok(tree) => tree
  }
  let (id, answer, dry_run) = match verb {
    Next(_) => return Frontier(tree.frontier())
    Settle(id~, answer~, dry_run~, ..) => (id, Some(answer), dry_run)
    Reopen(id~, dry_run~, ..) => (id, None, dry_run)
  }
  if file == "-" {
    return @core.Answer::refuse(
      NeedsFile,
      "`grill \{if answer is Some(_) { "settle" } else { "reopen" }}` writes its tree back, and cannot write stdin",
      "give the tree's file in place of `-`",
    )
  }
  match tree.answer(id, answer) {
    Err(fault) => @core.Answer::faults([fault])
    Ok((after, before)) => {
      let changed = before != answer
      let path = absolute(file)
      if changed && !dry_run {
        write_whole(file, ToJson::to_json(after).stringify(indent=2) + "\n") catch {
          e =>
            return @core.Answer::refuse(
              Unreadable,
              "`\{file}` cannot be written: \{e}",
              "make it writable, then run the command again",
            )
        }
      }
      let undo : FixedArray[String]? = if changed {
        Some(
          match before {
            None => [@core.command_line(["grill", "reopen", path, "--id", id])]
            Some(old) =>
              [
                @core.command_line([
                  "grill", "settle", path, "--id", id, "--answer", old,
                ]),
              ]
          },
        )
      } else {
        None
      }
      Settled({
        file: path,
        id,
        answer,
        changed,
        dry_run,
        undo,
        frontier: FixedArray::from_array(
          after.frontier().frontier.iter().map(a => a.id).collect(),
        ),
      })
    }
  }
}

///|
async fn tickets(verb : @core.TicketsVerb) -> @core.Answer {
  let file = match verb {
    Ready(file~) | Plan(file~, ..) | Write(file~, ..) | Remove(file~, ..) =>
      file
  }
  let list = match decoded(file, @core.Tickets::read) {
    Err(refused) => return refused
    Ok(list) => list
  }
  let (feature, dir, label, write, dry_run) = match verb {
    Ready(_) => return Board(list.board())
    Plan(feature~, dir~, label~, ..) => (feature, dir, label, None, true)
    Write(feature~, dir~, label~, dry_run~, ..) =>
      (feature, dir, label, Some(true), dry_run)
    Remove(feature~, dir~, label~, dry_run~, ..) =>
      (feature, dir, label, Some(false), dry_run)
  }
  let planned = match list.plan(feature, label) {
    Err(faults) => return @core.Answer::faults(faults)
    Ok(planned) => planned
  }
  let files = []
  for p in planned {
    let path = dir + "/" + p.path
    let state = if @fs.exists(path) {
      match read_text(path) {
        Ok(text) if text == p.text => "same"
        _ => "differs"
      }
    } else {
      "new"
    }
    files.push(@core.PlanFile::{ file: p, state, })
  }
  guard write is Some(writing) else {
    return Plan({
      feature,
      dir,
      files: FixedArray::from_array(files),
      next: "Show the person the breakdown: each ticket's title, what blocks it, what it delivers. Ask whether the granularity is right, the blocking edges are, and whether any ticket should merge or split. Once they approve, run `tickets write` with the same arguments.",
    })
  }
  if file == "-" {
    return @core.Answer::refuse(
      NeedsFile,
      "`tickets \{if writing { "write" } else { "remove" }}` needs its input again for its undo, and stdin cannot be read twice",
      "save the ticket list to a file and give its path",
    )
  }
  let faults = []
  for f in files {
    if f.state == "differs" {
      faults.push(
        if writing {
          @core.Fault::{
            code: WouldOverwrite,
            message: "`\{dir}/\{f.file.path}` is there with other text",
            fix: "move it aside, or plan under another `--feature`",
          }
        } else {
          {
            code: EditedSince,
            message: "`\{dir}/\{f.file.path}` was edited since it was written",
            fix: "remove it by hand if it should go; edited files are never removed",
          }
        },
      )
    }
  }
  if !faults.is_empty() {
    return @core.Answer::faults(FixedArray::from_array(faults))
  }
  let touched = []
  for f in files {
    let path = dir + "/" + f.file.path
    if writing && f.state == "new" {
      touched.push(path)
      if !dry_run {
        try {
          let parent = path
            .rev_find("/")
            .map(i => path[:i].to_owned())
            .unwrap_or(".")
          @fs.mkdir(parent, recursive=true, allow_existing=true)
          write_whole(path, f.file.text)
        } catch {
          e =>
            return @core.Answer::refuse(
              Unreadable,
              "`\{path}` cannot be written: \{e}",
              "make its directory writable, then run `tickets write` again: it writes only what is missing",
            )
        }
      }
    } else if !writing && f.state == "same" {
      touched.push(path)
      if !dry_run {
        @fs.remove(path) catch {
          e =>
            return @core.Answer::refuse(
              Unreadable,
              "`\{path}` cannot be removed: \{e}",
              "make its directory writable, then run `tickets remove` again",
            )
        }
      }
    }
  }
  if !writing && !dry_run && !touched.is_empty() {
    // The directories a write made, once empty again.
    let issues = "\{dir}/.scratch/\{feature}/issues"
    for d in [issues, "\{dir}/.scratch/\{feature}", "\{dir}/.scratch"] {
      try {
        if @fs.exists(d) && @fs.readdir(d, include_hidden=true).is_empty() {
          @fs.remove(d)
        }
      } catch {
        _ => ()
      }
    }
  }
  let changed = !touched.is_empty()
  let input = absolute(file)
  let target = absolute(dir)
  let undo : FixedArray[String]? = if changed {
    Some([
      @core.command_line([
        "tickets",
        if writing {
          "remove"
        } else {
          "write"
        },
        input,
        "--feature",
        feature,
        "--dir",
        target,
        "--label",
        label,
      ]),
    ])
  } else {
    None
  }
  Wrote({ dry_run, changed, paths: FixedArray::from_array(touched), undo, })
}

///|
async fn review(base : String, dir : String) -> @core.Answer {
  let top = match git(dir, ["rev-parse", "--show-toplevel"]) {
    Err(why) => return no_git(why)
    Ok(ran) if ran.code != 0 =>
      return @core.Answer::refuse(
        NotARepo,
        "`\{dir}` is not in a git repository: \{ran.err.trim(chars="\n ")}",
        "run it inside the repository to review, or give `--dir`",
      )
    Ok(ran) => ran.out.trim(chars="\n ").to_owned()
  }
  let commit = match
    resolve(
      top,
      base,
      "`\{base}` does not resolve to a commit",
      "ask the person for the fixed point: a commit, branch, tag or `HEAD~N` that `git rev-parse` resolves",
    ) {
    Err(refused) => return refused
    Ok(commit) => commit
  }
  let out = async fn(args : Array[String]) -> String {
    match git(top, args) {
      Ok(ran) if ran.code == 0 => ran.out
      _ => ""
    }
  }
  let merge_base = out(["merge-base", commit, "HEAD"])
    .trim(chars="\n ")
    .to_owned()
  let head = out(["rev-parse", "HEAD"]).trim(chars="\n ").to_owned()
  let branch = out(["branch", "--show-current"]).trim(chars="\n ").to_owned()
  let name_status = out([
    "diff", "--merge-base", commit, "--no-renames", "--name-status",
  ])
  let numstat = out([
    "diff", "--merge-base", commit, "--no-renames", "--numstat",
  ])
  let untracked = lines(out(["ls-files", "--others", "--exclude-standard"]))
  let tracked = lines(out(["ls-files"]))
  let log = out(["log", "\{commit}..HEAD", "--format=%H%x1f%s%x1f%b%x1e"])
  let repo : @core.Repo = {
    base,
    commit,
    merge_base,
    head,
    branch,
    name_status,
    numstat,
    untracked: FixedArray::from_array(untracked),
    log,
    files: FixedArray::from_array(tracked + untracked),
  }
  if repo.is_empty() {
    return @core.Answer::refuse(
      EmptyChange,
      "nothing changed since `\{base}`: no diff against its merge base and no untracked file",
      "check the fixed point with the person: an older one, or commit the work first",
    )
  }
  Review(repo.review())
}

///|
fn lines(text : String) -> Array[String] {
  text.split("\n").filter(l => l != "").map(l => l.to_owned()).collect()
}

///|
async fn upstream(checkout : String, rev : String) -> @core.Answer {
  let resolved = match
    resolve(
      checkout,
      rev,
      "`\{rev}` does not resolve to a commit in `\{checkout}`",
      "give a checkout of mattpocock/skills (`--checkout`) and a revision it has (`--rev`); fetch first if it is new",
    ) {
    Err(refused) => return refused
    Ok(commit) => commit
  }
  match
    git(
      checkout,
      ["ls-tree", "-r", resolved, "--"] + @core.upstream_paths.iter().collect(),
    ) {
    Err(why) => no_git(why)
    Ok(ran) if ran.code != 0 =>
      @core.Answer::refuse(
        BadRef,
        "`git ls-tree` refused `\{rev}`: \{ran.err.trim(chars="\n ")}",
        "give a revision of mattpocock/skills",
      )
    Ok(ran) => Diff(@core.diff(ran.out, resolved))
  }
}

///|
/// The input `file` holds, read by `read`, or the refusal of what is wrong
/// with it: unreadable, not JSON, or not of its kind.
async fn[T] decoded(
  file : String,
  read : (Json) -> Result[T, FixedArray[@core.Fault]],
) -> Result[T, @core.Answer] {
  match read_json(file) {
    Err(fault) => Err(@core.Answer::faults([fault]))
    Ok(json) =>
      match read(json) {
        Err(faults) => Err(@core.Answer::faults(faults))
        Ok(value) => Ok(value)
      }
  }
}

///|
/// The commit `rev` names in the repository at `dir`, or the refusal:
/// `no_git`, or `bad_ref` with `message` and `fix`.
async fn resolve(
  dir : String,
  rev : String,
  message : String,
  fix : String,
) -> Result[String, @core.Answer] {
  match git(dir, ["rev-parse", "--verify", "--quiet", rev + "^{commit}"]) {
    Err(why) => Err(no_git(why))
    Ok(ran) if ran.code == 0 => Ok(ran.out.trim(chars="\n ").to_owned())
    Ok(_) => Err(@core.Answer::refuse(BadRef, message, fix))
  }
}
