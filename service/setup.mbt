///|
/// The configuration files under `dir`, as `setup` reads them.
async fn setup_docs(dir : String) -> @core.SetupDocs {
  {
    tracker: read_maybe(join(dir, "docs/agents/issue-tracker.md")),
    labels: read_maybe(join(dir, "docs/agents/triage-labels.md")),
    domain: read_maybe(join(dir, "docs/agents/domain.md")),
    claude: read_maybe(join(dir, "CLAUDE.md")),
    agents: read_maybe(join(dir, "AGENTS.md")),
    glossary_map: @fs.exists(join(dir, "GLOSSARY-MAP.md")),
  }
}

///|
/// The tracker the repository at `dir` configured, refused
/// `not_configured` without one.
async fn configured_tracker(dir : String) -> String {
  match setup_docs(dir).tracker {
    Some(doc) => @core.tracker_kind(doc)
    None =>
      @core.refuse(
        NotConfigured,
        "no `docs/agents/issue-tracker.md`: the issue tracker is not configured",
        "run /setup-matt-pocock-skills (`\{@core.binary} setup explore`, then `\{@core.binary} setup write`)",
      )
  }
}

///|
async fn setup(op : @core.Op) -> Json {
  let dir = op.value("dir")
  match op.verb {
    "check" => {
      let need = op.values("need")
      for n in need {
        if n != "tracker" && n != "labels" {
          @core.refuse(
            Usage,
            "`--need` is `\{n}`",
            "give `--need tracker` or `--need labels`",
          )
        }
      }
      let default = op.value("default")
      if default != "" && default != "local" {
        @core.refuse(
          Usage,
          "`--default` is `\{default}`",
          "give `--default local`, or leave it out",
        )
      }
      @core.setup_check(setup_docs(dir), need, default == "local")
    }
    "explore" => setup_explore(dir, op.count("contexts", default=1))
    "remote" =>
      setup_remote(dir, op.need("url", "repository URL"), op.flag("write"))
    "migrate" => setup_migrate(dir, op.flag("write"))
    "write" => {
      let tracker = op.choice("tracker", ["github", "gitlab", "local", "other"])
      let labels = match op.value("labels") {
        "" => None
        spec => Some(@core.label_overrides(spec))
      }
      let layout = op.choice("layout", ["single", "multi"], default="single")
      let docs = setup_docs(dir)
      let changes = @core.setup_files(
        tracker,
        labels,
        layout,
        op.value("file"),
        docs.claude,
        docs.agents,
        docs,
      ).map(c => c.at(dir))
      wrote(changes, op.flag("write"))
    }
    _ => setup_labels(dir)
  }
}

///|
/// `setup explore`: step 1 of the setup skill, read-only.
async fn setup_explore(dir : String, contexts : Int32) -> Json {
  let (git_ok, remotes) = match git(dir, ["remote", "-v"]) {
    Err(_) => (false, [])
    Ok(ran) if ran.code != 0 => (true, [])
    Ok(ran) => {
      let seen : Array[(String, String)] = []
      for line in lines(ran.out) {
        let words = line.split("\t").map(w => w.to_owned()).collect()
        if words.length() >= 2 {
          let name = words[0]
          let url = words[1].split(" ").next().unwrap_or("").to_owned()
          if !seen.iter().any(p => p.0 == name) {
            seen.push((name, url))
          }
        }
      }
      (true, seen)
    }
  }
  let hosts = remotes.map(r => @core.host_kind(r.1))
  let tracker = if hosts.contains("github") {
    Json::string("github")
  } else if hosts.contains("gitlab") {
    Json::string("gitlab")
  } else {
    Json::null()
  }
  let has = async fn(path : String) -> Bool { @fs.exists(join(dir, path)) }
  let claude = read_maybe(join(dir, "CLAUDE.md"))
  let agents = read_maybe(join(dir, "AGENTS.md"))
  let block = if claude.bind(@core.agent_skills_block) is Some(_) {
    Json::string("CLAUDE.md")
  } else if agents.bind(@core.agent_skills_block) is Some(_) {
    Json::string("AGENTS.md")
  } else {
    Json::null()
  }
  let adrs = []
  if is_dir(join(dir, "docs/adr")) {
    adrs.push("docs/adr")
  }
  for name in names(join(dir, "src")) {
    if is_dir(join(dir, "src/\{name}/docs/adr")) {
      adrs.push("src/\{name}/docs/adr")
    }
  }
  let home = env_var("HOME")
  let triage = []
  for
    place in [
      join(dir, ".claude/skills/triage"),
      join(dir, ".agents/skills/triage"),
      home + "/.claude/skills/triage",
      home + "/.agents/skills/triage",
    ] {
    if home != "" || !place.has_prefix("/.") {
      if is_dir(place) {
        triage.push(place)
      }
    }
  }
  let legacy = []
  for name in ["CONTEXT.md", "CONTEXT-MAP.md"] {
    if has(name) {
      legacy.push(name)
    }
  }
  {
    "git": Json::boolean(git_ok),
    "remotes": Json::array(
      remotes.map(r => {
        "name": Json::string(r.0),
        "url": Json::string(r.1),
        "host": Json::string(@core.host_kind(r.1)),
      }),
    ),
    "claude_md": Json::boolean(claude is Some(_)),
    "agents_md": Json::boolean(agents is Some(_)),
    "agent_skills": block,
    "glossary": Json::boolean(has("GLOSSARY.md")),
    "glossary_map": Json::boolean(has("GLOSSARY-MAP.md")),
    "legacy": @core.json_texts(legacy),
    "adr_dirs": @core.json_texts(adrs),
    "agents_docs": @core.json_texts(names(join(dir, "docs/agents"))),
    "scratch": Json::boolean(is_dir(join(dir, ".scratch"))),
    "triage_installed": Json::boolean(!triage.is_empty()),
    "triage_dirs": @core.json_texts(triage),
    "recommend": {
      "tracker": tracker,
      "tracker_menu": if tracker is Null {
        @core.json_texts(["github", "gitlab", "local", "other"])
      } else {
        Json::array([])
      },
      "section_b": Json::boolean(!triage.is_empty()),
      "layout": Json::string(if contexts > 1 { "multi" } else { "single" }),
      "offer_migrate": Json::boolean(!legacy.is_empty()),
    },
    "next": Json::string(
      "Summarise what is present and missing, then take sections A, B and C in order, one answer each, leading with `recommend`. Section B only when `triage_installed`. How many bounded contexts there are is your judgement: give it with `--contexts`.",
    ),
  }
}

///|
/// `setup remote`: wires `origin` to `url` and checks the tracker sees it.
async fn setup_remote(dir : String, url : String, write : Bool) -> Json {
  let host = @core.host_kind(url)
  let view = match host {
    "github" => ["gh", "repo", "view"]
    "gitlab" => ["glab", "repo", "view"]
    _ =>
      @core.refuse(
        Invalid,
        "`\{url}` is not a GitHub or GitLab repository",
        "give the repository's GitHub or GitLab URL; another host needs no reachable repo",
      )
  }
  let is_repo = match git(dir, ["rev-parse", "--git-dir"]) {
    Err(why) =>
      @core.refuse(
        NoGit,
        "`git` cannot be run: \{why}",
        "install git, or put it on PATH",
      )
    Ok(ran) => ran.code == 0
  }
  let origin = if is_repo {
    match git(dir, ["remote", "get-url", "origin"]) {
      Ok(ran) if ran.code == 0 => Some(ran.out.trim(chars="\n ").to_owned())
      _ => None
    }
  } else {
    None
  }
  if origin is Some(o) && o != url {
    @core.refuse(
      Conflict,
      "`origin` already points at `\{o}`",
      "ask the person which repository is meant; this command never moves an existing `origin`",
    )
  }
  let commands = []
  let undo = []
  if !is_repo {
    commands.push(["git", "init"])
    undo.push("rm -rf -- \{@core.shell_word(absolute_path(join(dir, ".git")))}")
  }
  if origin is None {
    commands.push(["git", "remote", "add", "origin", url])
    undo.insert(
      0,
      "git -C \{@core.shell_word(absolute_path(dir))} remote remove origin",
    )
  }
  let shown = commands.map(c => c.map(@core.shell_word).join(" "))
  if write {
    for c in commands {
      git_out(dir, c[1:].to_owned()) |> ignore
    }
  }
  let base : Map[String, Json] = {
    "url": Json::string(url),
    "host": Json::string(host),
    "write": Json::boolean(write),
    "commands": @core.json_texts(shown),
    "undo": @core.json_texts(undo),
  }
  if !write {
    base["next"] = Json::string(
      "This is a preview: nothing was run. Run it again with `--write` to wire the remote and check it.",
    )
    return Json::object(base)
  }
  let ran = program(
    view[0],
    view[1:].to_owned(),
    why="it checks the tracker reaches the repository",
    dir~,
  )
  if ran.code != 0 {
    @core.refuse(
      ProgramFailed,
      "`\{view.join(" ")}` cannot see the repository: \{(ran.err + ran.out).trim(chars="\n ")}",
      "tell the person what is missing (a login: `\{view[0]} auth login`; the repository itself; access to it); the remote stays wired, undo: \{undo.join("; ")}",
    )
  }
  base["view"] = Json::string(ran.out.trim(chars="\n ").to_owned())
  Json::object(base)
}

///|
/// `setup migrate`: the legacy `CONTEXT` files moved to their `GLOSSARY`
/// names with `git mv`, and `docs/agents/domain.md` rewritten.
async fn setup_migrate(dir : String, write : Bool) -> Json {
  let moves = []
  for
    pair in [
      ("CONTEXT.md", "GLOSSARY.md"),
      ("CONTEXT-MAP.md", "GLOSSARY-MAP.md"),
    ] {
    if @fs.exists(join(dir, pair.0)) {
      if @fs.exists(join(dir, pair.1)) {
        @core.refuse(
          Conflict,
          "`\{pair.1}` already exists beside `\{pair.0}`",
          "merge the two by hand: moving one over the other would lose text",
        )
      }
      moves.push(pair)
    }
  }
  let domain_path = join(dir, "docs/agents/domain.md")
  let changes = match read_maybe(domain_path) {
    Some(text) =>
      match
        @core.change_to(domain_path, Some(text), @core.rename_context(text)) {
        Some(c) => [c]
        None => []
      }
    None => []
  }
  if !moves.is_empty() {
    repo_top(dir) |> ignore
  }
  let top = dir
  let shown = moves.map(m => "git mv \{m.0} \{m.1}")
  if write {
    for m in moves {
      git_out(top, ["mv", m.0, m.1]) |> ignore
    }
  }
  let answer = wrote(changes, write, extra={ "moves": @core.json_texts(shown) })
  guard answer is Object(object) else { return answer }
  let undo = match object.get("undo") {
    Some(Array(lines)) => lines.copy()
    _ => []
  }
  for m in moves.rev() {
    undo.push(
      Json::string(
        "git -C \{@core.shell_word(absolute_path(top))} mv \{m.1} \{m.0}",
      ),
    )
  }
  object["undo"] = Json::array(undo)
  object["changed"] = Json::boolean(
    write && (!moves.is_empty() || !changes.is_empty()),
  )
  Json::object(object)
}

///|
/// `setup labels`: the configured labels the tracker lacks, and the
/// commands that create them.
async fn setup_labels(dir : String) -> Json {
  let tracker = configured_tracker(dir)
  let tool = match tracker {
    "github" => "gh"
    "gitlab" => "glab"
    _ =>
      @core.refuse(
        Invalid,
        "a `\{tracker}` tracker has no labels to create",
        "on a local tracker the labels are `Status:` lines: there is nothing to create",
      )
  }
  let labels = match setup_docs(dir).labels {
    Some(doc) => @core.label_map(doc)
    None =>
      @core.refuse(
        NotConfigured,
        "no `docs/agents/triage-labels.md`: the triage labels are not configured",
        "run `\{@core.binary} setup write --labels default` first",
      )
  }
  let listing = if tool == "gh" {
    ["label", "list", "--limit", "1000", "--json", "name", "--jq", ".[].name"]
  } else {
    ["label", "list", "--per-page", "100", "--output", "json"]
  }
  let ran = succeeded(
    program(tool, listing, why="it lists the tracker's labels", dir~),
    "\{tool} \{listing.join(" ")}",
  )
  let existing = if tool == "gh" {
    lines(ran.out)
  } else {
    let parsed : Json = @json.parse(ran.out) catch { _ => Json::null() }
    match parsed {
      Array(items) =>
        items
        .iter()
        .filter_map(fn(i : Json) -> String? {
          match i {
            Object(o) =>
              match o.get("name") {
                Some(String(n)) => Some(n)
                _ => None
              }
            _ => None
          }
        })
        .collect()
      _ => []
    }
  }
  let missing = []
  for pair in labels {
    if !existing.contains(pair.1) && !missing.contains(pair.1) {
      missing.push(pair.1)
    }
  }
  {
    "tracker": Json::string(tracker),
    "existing": @core.json_texts(existing),
    "missing": @core.json_texts(missing),
    "commands": @core.json_texts(
      missing.map(l => "\{tool} label create \{@core.shell_word(l)}"),
    ),
    "next": Json::string(
      if missing.is_empty() {
        "Every configured label exists: nothing to create."
      } else {
        "Run `commands` yourself: this tool never writes to a remote tracker. Run `setup labels` again after, to see none missing."
      },
    ),
  }
}
