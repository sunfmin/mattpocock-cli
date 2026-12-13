///|
/// The commands of this section: `review aggregate`, `spec assemble`, `pr
/// assemble`, `design prompts`, `architecture hotspots|report`, `file
/// open`, `branch capture`, `prototype shell`.
async fn author_op(op : @core.Op) -> Json {
  match (op.command, op.verb) {
    ("review", "aggregate") => author_review_aggregate(op)
    ("spec", "assemble") =>
      author_rendered(op, @core.spec_assemble(read_need(op.value("from"))), {
        "sections": @core.json_texts(@core.spec_sections()),
        "then": Json::string(
          "Publish it to the tracker with the `ready-for-agent` label: `\{@core.binary} tracker publish` (its `--help` first).",
        ),
      })
    ("pr", "assemble") =>
      author_rendered(op, @core.pr_assemble(read_need(op.value("from"))), {
        "then": Json::string(
          "Check its words against GLOSSARY.md (`\{@core.binary} vocab check`), then give it as the PR's body.",
        ),
      })
    ("design", "prompts") => author_design_prompts(op)
    ("architecture", "hotspots") => author_hotspots(op)
    ("architecture", "report") => author_report(op)
    ("file", "open") => author_file_open(op)
    ("branch", "capture") => author_branch_capture(op)
    ("prototype", "shell") => author_prototype_shell(op)
    _ =>
      @core.refuse(
        Usage,
        "no command `\{op.name()}`",
        "run `\{@core.binary} \{op.command} --help`, then the command with what it takes",
      )
  }
}

///|
/// A rendered body: answered as `body`, and with `--out` the file written
/// (previewed without `--write`).
async fn author_rendered(
  op : @core.Op,
  body : String,
  extra : Map[String, Json],
) -> Json {
  extra["body"] = Json::string(body)
  match op.value("out") {
    "" => Json::object(extra)
    out => {
      let changes = match @core.change_to(out, read_maybe(out), body) {
        Some(change) => [change]
        None => []
      }
      extra["path"] = Json::string(absolute_path(out))
      wrote(changes, op.flag("write"), extra~)
    }
  }
}

///|
/// `review aggregate`: the two sub-agents' reports under `## Standards`
/// and `## Spec`.
async fn author_review_aggregate(op : @core.Op) -> Json {
  let standards = read_need(op.need("standards", "file|-"))
  let spec = match op.value("spec") {
    "" => None
    file => Some(read_need(file))
  }
  let text = @core.review_aggregate(standards, spec)
  {
    "text": Json::string(text),
    "spec": Json::boolean(spec is Some(_)),
    "next": Json::string(
      "Present `text` as it is. End with a one-line summary: the findings per axis and the worst within each axis; pick no winner across axes.",
    ),
  }
}

///|
/// `design prompts`: one sub-agent prompt per design constraint.
async fn author_design_prompts(op : @core.Op) -> Json {
  let agents = op.choice("agents", ["3", "4"], default="3")
  let brief = read_need(op.value("brief"))
  let prompts = @core.design_prompts(
    brief,
    if agents == "4" {
      4
    } else {
      3
    },
    repo_terms(op.value("dir")),
  )
  {
    "prompts": Json::array(
      prompts.mapi((i, p) => {
        "agent": Json::number((i + 1).to_double()),
        "constraint": Json::string(p.0),
        "prompt": Json::string(p.1),
      }),
    ),
    "next": Json::string(
      "Show the person the problem space (step 1), then spawn one sub-agent per prompt, in parallel, each with a fresh context; present the designs in turn and compare them by depth, locality and seam placement.",
    ),
  }
}

///|
/// `architecture hotspots`: the files and directories most touched over
/// the last commits.
async fn author_hotspots(op : @core.Op) -> Json {
  let n = op.count("commits", default=200)
  let top = op.count("top", default=10)
  let dir = op.value("dir")
  let top_dir = repo_top(dir)
  match git(top_dir, ["rev-parse", "--verify", "-q", "HEAD"]) {
    Ok(ran) if ran.code == 0 => ()
    _ =>
      @core.refuse(
        EmptyChange,
        "the repository has no commits: there is no history to rank",
        "take the direction the person named, or explore the code as it is",
      )
  }
  let log = git_out(top_dir, [
    "log",
    "--name-only",
    "--format=%x1e",
    "-n",
    n.to_string(),
  ])
  let spots = @core.hotspots(log)
  let pairs = fn(items : Array[(String, Int32)]) {
    Json::array(
      items
      .iter()
      .take(top)
      .map(p => {
        let item : Json = {
          "path": Json::string(p.0),
          "touches": Json::number(p.1.to_double()),
        }
        item
      })
      .collect(),
    )
  }
  let share = if spots.touches == 0 {
    0.0
  } else {
    (spots.top_touches.to_double() * 100.0 / spots.touches.to_double()).round() /
    100.0
  }
  {
    "commits": Json::number(spots.commits.to_double()),
    "touches": Json::number(spots.touches.to_double()),
    "files": pairs(spots.files),
    "directories": pairs(spots.directories),
    "scatter": {
      "top": Json::number(@core.hotspots_scatter_top.to_double()),
      "touches": Json::number(spots.top_touches.to_double()),
      "share": Json::number(share),
    },
    "command": Json::string("git log --name-only --format=%x1e -n \{n}"),
    "next": Json::string(
      "Let the top paths pull your attention first. `scatter.share` is the part of all touches the 10 most touched files hold: when it is low and no path stands out, the changes are scattered; widen the net.",
    ),
  }
}

///|
/// The OS temp directory: `$TMPDIR`, else `/tmp`, else `%TEMP%`.
async fn author_tmpdir() -> String {
  let dir = match env_var("TMPDIR") {
    "" =>
      if is_dir("/tmp") {
        "/tmp"
      } else {
        match env_var("TEMP") {
          "" =>
            @core.refuse(
              NotConfigured,
              "no temp directory: `$TMPDIR` is unset, there is no `/tmp`, and `%TEMP%` is unset",
              "set `TMPDIR` to a directory, then run it again",
            )
          temp => temp
        }
      }
    tmp => tmp
  }
  dir.trim_end(chars="/\\").to_owned()
}

///|
/// The output of `date` in `format`, refused `no_program` without it.
async fn author_date(format : String) -> String {
  let ran = succeeded(
    program(
      "date",
      ["+" + format],
      why="the report's file name and header carry the date",
    ),
    "date",
  )
  ran.out.trim(chars="\n ").to_owned()
}

///|
/// `architecture report`: the HTML-REPORT scaffold rendered with each
/// candidate's card, written under the temp directory.
async fn author_report(op : @core.Op) -> Json {
  let input = read_need(op.value("from"))
  let dir = op.value("dir")
  let base = match git(dir, ["rev-parse", "--show-toplevel"]) {
    Ok(ran) if ran.code == 0 => ran.out.trim(chars="\n ").to_owned()
    _ => absolute_path(dir)
  }
  let repo = match base.rev_find("/") {
    Some(i) => base[i + 1:].to_owned()
    None => base
  }
  let html = @core.report_html(input, repo, author_date("%Y-%m-%d"))
  let path = author_tmpdir() +
    "/architecture-review-" +
    author_date("%Y%m%d-%H%M%S") +
    ".html"
  let changes = match @core.change_to(path, read_maybe(path), html) {
    Some(change) => [change]
    None => []
  }
  wrote(changes, op.flag("write"), extra={
    "path": Json::string(path),
    "then": Json::string(
      "Open it for the person (`\{@core.binary} file open \{@core.shell_word(path)}`), tell them its absolute path, and ask: \"Which of these would you like to explore?\" Propose no interfaces yet.",
    ),
  })
}

///|
/// The platform `file open` runs on: `--platform`, else `windows` when
/// `OS` is `Windows_NT`, `wsl` under WSL, `macos` where macOS's system
/// folder is, else `linux`.
async fn author_platform(op : @core.Op) -> String {
  match
    op.choice(
      "platform",
      ["auto", "macos", "linux", "wsl", "windows"],
      default="auto",
    ) {
    "auto" =>
      if env_var("OS") == "Windows_NT" {
        "windows"
      } else if env_var("WSL_DISTRO_NAME") != "" || env_var("WSL_INTEROP") != "" {
        "wsl"
      } else if is_dir("/System/Library/CoreServices") {
        "macos"
      } else {
        "linux"
      }
    platform => platform
  }
}

///|
/// `file open`: opens a file for the person with the platform's opener and
/// answers its absolute path.
async fn author_file_open(op : @core.Op) -> Json {
  let file = op.need("file", "path")
  let path = absolute_path(file)
  if !(@fs.exists(path) catch { _ => false }) {
    @core.refuse(
      Unreadable,
      "`\{path}` is not there",
      "give the path of the file to open",
    )
  }
  let platform = author_platform(op)
  let (opener, args) = @core.file_opener(platform)
  let words = args + [path]
  succeeded(
    program(opener, words, why="it opens a file on \{platform}"),
    "\{opener} \{path}",
  )
  |> ignore
  {
    "path": Json::string(path),
    "platform": Json::string(platform),
    "command": Json::string(([opener] + words.map(@core.shell_word)).join(" ")),
    "opened": Json::boolean(true),
    "next": Json::string("Tell the person the absolute path: \{path}"),
  }
}

///|
/// Runs git in `dir` with `env` set on top of the inherited environment.
async fn author_git_env(
  dir : String,
  args : Array[String],
  env : Map[String, String],
) -> Ran {
  let ran = try {
    let ran = @process.run(
      "git",
      ["-C", dir] + args,
      extra_env=env,
      stdin=Empty,
      stdout=Collect,
      stderr=Collect,
      accepted_exit_code=_ => true,
    )
    { code: ran.exit_code, out: ran.stdout_text(), err: ran.stderr_text(), }
  } catch {
    e =>
      @core.refuse(
        NoGit,
        "`git` cannot be run: \{e}",
        "install git, or put it on PATH; `\{@core.binary} doctor` checks",
      )
  }
  succeeded(ran, "git " + args.join(" "))
}

///|
/// The commit `rev` names in `dir`; `None` when it names none.
async fn author_rev(dir : String, rev : String) -> String? {
  match git(dir, ["rev-parse", "--verify", "-q", rev]) {
    Ok(ran) if ran.code == 0 => Some(ran.out.trim(chars="\n ").to_owned())
    _ => None
  }
}

///|
/// The tree of `base` with `paths` added as the work tree holds them, made
/// in a temporary index: the person's index and branch are not touched. A
/// preview (`write` false) keeps its objects in a scratch store that reads
/// the repository's `objects`, so the repository is left as it was.
async fn author_capture_tree(
  dir : String,
  base : String,
  paths : Array[String],
  objects : String,
  write : Bool,
) -> String {
  let scratch = @fs.tmpdir(prefix="mattpocock-cli-capture-")
  let env : Map[String, String] = { "GIT_INDEX_FILE": scratch + "/index" }
  if !write {
    env["GIT_OBJECT_DIRECTORY"] = scratch + "/objects"
    env["GIT_ALTERNATE_OBJECT_DIRECTORIES"] = objects
  }
  let made = try {
    @fs.mkdir(scratch + "/objects", recursive=true, allow_existing=true)
    author_git_env(dir, ["read-tree", base], env) |> ignore
    author_git_env(dir, ["add", "-f", "--"] + paths, env) |> ignore
    Ok(
      author_git_env(dir, ["write-tree"], env).out.trim(chars="\n ").to_owned(),
    )
  } catch {
    e => Err(e)
  }
  @fs.remove(scratch, recursive=true, allow_missing=true) catch {
    _ => ()
  }
  match made {
    Ok(tree) => tree
    Err(e) => raise e
  }
}

///|
/// `branch capture`: commits the paths onto a throwaway branch cut from
/// the base, through a temporary index, without switching the person's
/// branch; answers the push and the comment for the person to run.
async fn author_branch_capture(op : @core.Op) -> Json {
  let branch = op.need("branch", "prototype/<name>|research/<name>")
  @core.branch_check(branch)
  let paths = op.values("path")
  if paths.is_empty() {
    @core.refuse(
      Usage,
      "`branch capture` takes `--path <path>`, once per file or directory to capture",
      "give each path of the prototype or the findings",
    )
  }
  let dir = op.value("dir")
  let top = repo_top(dir)
  let base = op.value("base")
  let base_commit = match author_rev(dir, base + "^{commit}") {
    Some(sha) => sha
    None =>
      @core.refuse(
        BadRef,
        "`\{base}` names no commit",
        "give `--base` the branch the capture is cut from: `main` by default",
      )
  }
  let missing = []
  for p in paths {
    if !(@fs.exists(join(dir, p)) catch { _ => false }) {
      missing.push(p)
    }
  }
  if !missing.is_empty() {
    @core.refuse(
      Unreadable,
      "not there: \{missing.map(p => "`" + p + "`").join(", ")}",
      "give paths that exist, relative to `--dir`",
    )
  }
  let write = op.flag("write")
  let objects = git_out(dir, [
      "rev-parse", "--path-format=absolute", "--git-common-dir",
    ])
    .trim(chars="\n ")
    .to_owned() +
    "/objects"
  let tree = author_capture_tree(dir, base_commit, paths, objects, write)
  let base_tree = author_rev(dir, base_commit + "^{tree}").unwrap_or("")
  if tree == base_tree {
    @core.refuse(
      EmptyChange,
      "the paths hold nothing `\{base}` lacks: there is nothing to capture",
      "give the paths of the prototype or the findings",
    )
  }
  let head_ref = "refs/heads/" + branch
  let (state, commit) = match author_rev(dir, head_ref) {
    Some(existing) => {
      if author_rev(dir, existing + "^{tree}") != Some(tree) {
        @core.refuse(
          Conflict,
          "`\{branch}` already exists with other content",
          "choose another name, or remove it once nothing needs it (`git branch -D \{branch}`)",
        )
      }
      ("same", Some(existing))
    }
    None =>
      if write {
        let message = match op.value("message") {
          "" => "Capture \{branch}: throwaway, never merged"
          m => m
        }
        let commit = author_git_env(
            dir,
            ["commit-tree", tree, "-p", base_commit, "-m", message],
            Map([]),
          ).out
          .trim(chars="\n ")
          .to_owned()
        author_git_env(dir, ["update-ref", head_ref, commit, ""], Map([]))
        |> ignore
        ("new", Some(commit))
      } else {
        ("new", None)
      }
  }
  let remote = op.value("remote")
  let url = match git(top, ["remote", "get-url", remote]) {
    Ok(ran) if ran.code == 0 => ran.out.trim(chars="\n ").to_owned()
    _ => ""
  }
  let web = if url == "" { None } else { @core.branch_web(url) }
  let tracker = match setup_docs(top).tracker {
    Some(doc) => @core.tracker_kind(doc)
    None => if url == "" { "local" } else { @core.host_kind(url) }
  }
  let pointer = @core.branch_pointer(branch, commit.unwrap_or("<commit>"), web)
  let commands = [
    "git push \{@core.shell_word(remote)} \{@core.shell_word(branch)}",
  ]
  let issue = op.value("issue")
  let comment = if issue == "" {
    None
  } else {
    @core.branch_comment(tracker, issue, pointer)
  }
  if comment is Some(line) {
    commands.push(line)
  }
  let next = if !write && state == "new" {
    "This is a preview: no commit and no branch were made. Show it to the person; once they approve, run the same command with `--write`."
  } else if issue == "" {
    "Run `commands` in your own workflow (this tool never pushes), open no PR, and leave `pointer` on the issue the capture belongs to."
  } else if comment is None {
    "Run `commands` in your own workflow (this tool never pushes), open no PR, and add `pointer` to the ticket: the tracker is `\{tracker}`."
  } else {
    "Run `commands` in your own workflow, in order: this tool never pushes and never comments. Open no PR: the branch is never merged."
  }
  {
    "branch": Json::string(branch),
    "base": Json::string(base),
    "base_commit": Json::string(base_commit),
    "tree": Json::string(tree),
    "paths": @core.json_texts(paths),
    "state": Json::string(state),
    "commit": match commit {
      Some(c) => Json::string(c)
      None => Json::null()
    },
    "write": Json::boolean(write),
    "changed": Json::boolean(write && state == "new"),
    "tracker": Json::string(tracker),
    "pointer": Json::string(pointer),
    "commands": @core.json_texts(commands),
    "undo": @core.json_texts(
      match (state, commit) {
        ("new", Some(c)) => ["git update-ref -d \{head_ref} \{c}"]
        _ => []
      },
    ),
    "next": Json::string(next),
  }
}

///|
/// `prototype shell`: the one-file HTML shell around a pure logic module.
async fn author_prototype_shell(op : @core.Op) -> Json {
  let logic = read_need(op.need("module", "file"))
  let out = op.need("out", "path.html")
  let html = @core.prototype_shell(read_need(op.value("from")), logic)
  let changes = match @core.change_to(out, read_maybe(out), html) {
    Some(change) => [change]
    None => []
  }
  wrote(changes, op.flag("write"), extra={
    "path": Json::string(absolute_path(out)),
    "then": Json::string(
      "Hand the file over, or open it for the person (`\{@core.binary} file open \{@core.shell_word(out)}`). It opens by double-click: nothing to install.",
    ),
  })
}
