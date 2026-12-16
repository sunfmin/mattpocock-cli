///|
/// The text of `path`; `None` when it is not there or cannot be read.
async fn read_maybe(path : String) -> String? {
  try {
    if @fs.exists(path) && @fs.kind(path) == Regular {
      Some(@fs.read_text(path))
    } else {
      None
    }
  } catch {
    _ => None
  }
}

///|
/// The text of `path`, refused `unreadable` when it cannot be read; `-`
/// reads stdin.
async fn read_need(path : String) -> String {
  match read_text(path) {
    Ok(text) => text
    Err(fault) => raise @core.Refuse([fault])
  }
}

///|
/// Whether `path` is a directory.
async fn is_dir(path : String) -> Bool {
  try @fs.exists(path) && @fs.kind(path) == Directory catch {
    _ => false
  }
}

///|
/// The names in the directory `dir`, sorted; none when it is not one.
async fn names(dir : String, hidden~ : Bool = false) -> Array[String] {
  try {
    if is_dir(dir) {
      @fs.readdir(dir, include_hidden=hidden, sort=true)
    } else {
      []
    }
  } catch {
    _ => []
  }
}

///|
/// `dir/name`, or `name` when `dir` is `.`.
fn join(dir : String, name : String) -> String {
  if dir == "." || dir == "" {
    name
  } else if name.has_prefix("/") {
    name
  } else {
    dir.trim_end(chars="/").to_owned() + "/" + name
  }
}

///|
/// `path` as an absolute path, against the working directory when it is
/// relative; `.` and `..` segments folded.
fn absolute_path(path : String) -> String {
  let base = if path.has_prefix("/") {
    ""
  } else {
    @env.current_dir().unwrap_or(".")
  }
  let parts = []
  for part in (base + "/" + path).split("/") {
    match part.to_owned() {
      "" | "." => ()
      ".." => parts.pop() |> ignore
      p => parts.push(p)
    }
  }
  "/" + parts.join("/")
}

///|
/// The value of the environment variable `name`; empty when unset.
fn env_var(name : String) -> String {
  @env.get_env_var(name).unwrap_or("")
}

///|
/// Runs `body` in a new temporary directory of its own, named for `what`,
/// and removes it when `body` returns or raises: no command leaves one
/// behind.
async fn[T] in_tmpdir(what : String, body : async (String) -> T) -> T {
  let tmp = @fs.tmpdir(prefix="\{@core.binary}-\{what}-")
  defer (@fs.remove(tmp, recursive=true, allow_missing=true) catch { _ => () })
  body(tmp)
}

///|
/// Runs `program` with `args` in `dir`, its stdin `input` when given;
/// `None` when it cannot be run at all (not on `PATH`).
async fn program_maybe(
  program : String,
  args : Array[String],
  dir~ : String = ".",
  input? : String,
) -> Ran? {
  try {
    let run = async fn(stdin : @process.ProcessInput) {
      @process.run(
        program,
        args,
        cwd=dir,
        stdin~,
        stdout=Collect,
        stderr=Collect,
        accepted_exit_code=_ => true,
      )
    }
    let ran = match input {
      None => run(Empty)
      Some(text) =>
        in_tmpdir("stdin", tmp => {
          @fs.write_text(tmp + "/in", text, create_mode=CreateOrTruncate)
          run(FromFile(tmp + "/in"))
        })
    }
    Some({
      code: ran.exit_code,
      out: ran.stdout_text(),
      err: ran.stderr_text(),
    })
  } catch {
    _ => None
  }
}

///|
/// Runs `program` as `program_maybe` does, refused `no_program` when it
/// cannot be run; `why` says what the command needs it for.
async fn program(
  program : String,
  args : Array[String],
  why~ : String,
  dir~ : String = ".",
  input? : String,
) -> Ran {
  match program_maybe(program, args, dir~, input?) {
    Some(ran) => ran
    None =>
      @core.refuse(
        NoProgram,
        "`\{program}` is not on PATH: \{why}",
        "install `\{program}`, or put it on PATH; `\{@core.binary} doctor` checks",
      )
  }
}

///|
/// `ran`, refused `program_failed` when it exited non-zero.
fn succeeded(ran : Ran, what : String) -> Ran raise {
  if ran.code != 0 {
    @core.refuse(
      ProgramFailed,
      "`\{what}` exited \{ran.code}: \{(ran.err + ran.out).trim(chars="\n ")}",
      "read what it printed, fix that, and run the command again",
    )
  }
  ran
}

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
/// The output and exit code of `git -C dir args`, whatever the code, `env`
/// set over the inherited environment; refused `no_git` when git cannot run.
async fn git_ran(
  dir : String,
  args : Array[String],
  env~ : Map[String, String] = Map([]),
) -> Ran {
  match git(dir, args, env~) {
    Ok(ran) => ran
    Err(why) =>
      @core.refuse(
        NoGit,
        "`git` cannot be run: \{why}",
        "install git, or put it on PATH; `\{@core.binary} doctor` checks",
      )
  }
}

///|
/// The output of `git -C dir args`, `env` set over the inherited
/// environment, refused `no_git` when git cannot run
/// and `program_failed` when it fails.
async fn git_out(
  dir : String,
  args : Array[String],
  env~ : Map[String, String] = Map([]),
) -> String {
  succeeded(git_ran(dir, args, env~), "git " + args.join(" ")).out
}

///|
/// The top of the git repository holding `dir`, refused `not_a_repo` or
/// `no_git`.
async fn repo_top(dir : String) -> String {
  let ran = git_ran(dir, ["rev-parse", "--show-toplevel"])
  if ran.code != 0 {
    @core.refuse(
      NotARepo,
      "`\{dir}` is not in a git repository: \{ran.err.trim(chars="\n ")}",
      "run it inside the repository, or give `--dir`",
    )
  }
  ran.out.trim(chars="\n ").to_owned()
}

///|
/// The commit `rev` names in the repository at `dir`, refused `no_git`, or
/// `bad_ref` with `message` and `fix`.
async fn commit_of(
  dir : String,
  rev : String,
  message : String,
  fix : String,
) -> String {
  let ran = git_ran(dir, ["rev-parse", "--verify", "--quiet", rev + "^{commit}"])
  if ran.code != 0 {
    @core.refuse(BadRef, message, fix)
  }
  ran.out.trim(chars="\n ").to_owned()
}

///|
/// The text each change's path holds now, checked against what the change
/// was decided on; then, when `write`, the changes made. Refused, changing
/// nothing, when a file to create is there with other text, or a file to
/// edit or remove holds other text than was read.
async fn apply(changes : Array[@core.FileChange], write : Bool) -> Unit {
  let faults = []
  for change in changes {
    let now = read_maybe(change.path())
    match change {
      Create(path~, text~) =>
        if now is Some(t) && t != text {
          faults.push(@core.Fault::{
            code: WouldOverwrite,
            message: "`\{path}` is there with other text",
            fix: "move it aside, or choose another name; nothing was written",
          })
        }
      Edit(path~, before~, ..) | Delete(path~, before~) =>
        if now != Some(before) {
          faults.push({
            code: EditedSince,
            message: "`\{path}` changed while the command ran",
            fix: "run the command again",
          })
        }
    }
  }
  if !faults.is_empty() {
    raise @core.Refuse(FixedArray::from_array(faults))
  }
  if !write {
    return
  }
  for change in changes {
    try {
      match change {
        Create(path~, text~) | Edit(path~, after=text, ..) => {
          match path.rev_find("/") {
            Some(i) if i > 0 =>
              @fs.mkdir(path[:i], recursive=true, allow_existing=true)
            _ => ()
          }
          write_whole(path, text)
        }
        Delete(path~, ..) => @fs.remove(path)
      }
    } catch {
      e =>
        @core.refuse(
          Unreadable,
          "`\{change.path()}` cannot be written: \{e}",
          "make it writable, then run the command again",
        )
    }
  }
}

///|
/// Applies `changes` (when `write`) and answers them with `extra`.
async fn wrote(
  changes : Array[@core.FileChange],
  write : Bool,
  extra~ : Map[String, Json] = Map([]),
) -> Json {
  let changes = changes.map(c => {
    match c {
      Create(path~, text~) =>
        @core.FileChange::Create(path=absolute_path(path), text~)
      Edit(path~, before~, after~) =>
        @core.FileChange::Edit(path=absolute_path(path), before~, after~)
      Delete(path~, before~) =>
        @core.FileChange::Delete(path=absolute_path(path), before~)
    }
  })
  apply(changes, write)
  @core.changes_json(changes, write, extra)
}
