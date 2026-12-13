///|
/// The commands of this section: `tracker`. Each reads the configured
/// tracker and does what its doc prescribes: reads run, remote writes are
/// answered as `commands` for the person's workflow to run, and a local
/// tracker's files are written here, previewed without `--write`.
async fn tracker_op(op : @core.Op) -> Json {
  let dir = op.value("dir")
  let tracker = configured_tracker(dir)
  if tracker == "other" {
    @core.refuse(
      Invalid,
      "the configured tracker is neither GitHub, GitLab nor local markdown",
      "follow `docs/agents/issue-tracker.md` by hand: its operations are prose this tool cannot run",
    )
  }
  match op.verb {
    "read" => tracker_read(op, dir, tracker)
    "publish" => tracker_publish(op, dir, tracker)
    "link" => tracker_link(op, dir, tracker)
    "comment" => tracker_comment(op, dir, tracker)
    "close" => tracker_close(op, dir, tracker)
    "claim" => tracker_claim(op, dir, tracker)
    _ => tracker_export(op, dir, tracker)
  }
}

///|
/// The value of `key` in the object `json`; null when it has none.
fn tracker_get(json : Json, key : String) -> Json {
  match json {
    Object(o) => o.get(key).unwrap_or(Json::null())
    _ => Json::null()
  }
}

///|
/// The string `key` holds in `json`; a number as its digits; empty
/// otherwise.
fn tracker_str(json : Json, key : String) -> String {
  match tracker_get(json, key) {
    String(s) => s
    Number(n, ..) => n.to_int().to_string()
    _ => ""
  }
}

///|
/// The items of a JSON list, or of the `nodes` list of an object.
fn tracker_items(json : Json) -> Array[Json] {
  match json {
    Array(items) => items
    Object(_) =>
      match tracker_get(json, "nodes") {
        Array(items) => items
        _ => []
      }
    _ => []
  }
}

///|
/// The name of a person or label object: `login`, `username` or `name`; a
/// string as it is.
fn tracker_name(json : Json) -> String {
  match json {
    String(s) => s
    _ =>
      for key in ["login", "username", "name"] {
        let s = tracker_str(json, key)
        if s != "" {
          break s
        }
      } nobreak {
        ""
      }
  }
}

///|
/// The names of the list `key` holds in `json`.
fn tracker_names(json : Json, key : String) -> Array[String] {
  tracker_items(tracker_get(json, key)).map(tracker_name)
}

///|
/// Runs a read of `tool` and answers its JSON; refused `no_such_id` when it
/// fails (what it reads is not there), `no_program` without the tool.
async fn tracker_json(
  dir : String,
  tool : String,
  args : Array[String],
  why~ : String,
) -> Json {
  let ran = program(tool, args, why~, dir~)
  let line = tool + " " + args.join(" ")
  if ran.code != 0 {
    @core.refuse(
      NoSuchId,
      "`\{line}` exited \{ran.code}: \{(ran.err + ran.out).trim(chars="\n ")}",
      "check the number is the tracker's, and that `\{tool}` is logged in (`\{tool} auth status`)",
    )
  }
  @json.parse(ran.out) catch {
    _ =>
      @core.refuse(
        ProgramFailed,
        "`\{line}` did not answer JSON: \{ran.out.trim(chars="\n ")}",
        "upgrade `\{tool}`: this read needs its JSON output",
      )
  }
}

///|
/// A read of `tool` that may fail: its JSON, or `None` when it exits
/// non-zero or answers no JSON. Refused `no_program` without the tool.
async fn tracker_json_maybe(
  dir : String,
  tool : String,
  args : Array[String],
  why~ : String,
) -> Json? {
  let ran = program(tool, args, why~, dir~)
  if ran.code != 0 {
    return None
  }
  Some(@json.parse(ran.out)) catch {
    _ => None
  }
}

///|
/// The output of a read of `tool`, refused `no_such_id` when it fails.
async fn tracker_text(
  dir : String,
  tool : String,
  args : Array[String],
  why~ : String,
) -> String {
  let ran = program(tool, args, why~, dir~)
  if ran.code != 0 {
    @core.refuse(
      NoSuchId,
      "`\{tool} \{args.join(" ")}` exited \{ran.code}: \{(ran.err + ran.out).trim(chars="\n ")}",
      "check the number is the tracker's, and that `\{tool}` is logged in (`\{tool} auth status`)",
    )
  }
  ran.out.trim_end(chars="\n").to_owned()
}

///|
/// The shell line of `words`, each quoted.
fn tracker_line(words : Array[String]) -> String {
  words.map(@core.shell_word).join(" ")
}

///|
/// The text `--body` names: a file, or `-` for stdin.
async fn tracker_body(op : @core.Op) -> String {
  read_need(op.need("body", "file, or - for stdin"))
}

///|
/// The feature directory `--feature` names under `.scratch/`, refused
/// `usage` without it and `invalid` for a name that is not a slug.
fn tracker_feature(op : @core.Op) -> String raise @core.Refuse {
  let feature = op.need("feature", "feature-slug")
  if !@core.is_slug(feature) {
    @core.refuse(
      Invalid,
      "`\{feature}` is not a slug",
      "name the feature in lowercase letters, digits and `-`, as its `.scratch/` directory is",
    )
  }
  ".scratch/" + feature
}

///|
/// The local ticket file `id` names: a path under `dir`, or under the
/// feature's directory `spec`, `map` or a ticket's number `NN`. Refused
/// `no_such_id` when there is none.
async fn tracker_local_path(dir : String, op : @core.Op, id : String) -> String {
  if id.has_suffix(".md") || id.contains("/") {
    let path = join(dir, id)
    if read_maybe(path) is Some(_) {
      return path
    }
  } else {
    let feature = tracker_feature(op)
    if id == "spec" || id == "map" {
      let path = join(dir, "\{feature}/\{id}.md")
      if read_maybe(path) is Some(_) {
        return path
      }
    } else {
      let n = @core.tracker_number(id)
      let want = @core.tracker_int(n) catch { _ => -1 }
      let issues = join(dir, feature + "/issues")
      for name in names(issues) {
        let prefix = match name.find("-") {
          Some(i) => name[:i].to_owned()
          None => ""
        }
        let got = @core.tracker_int(prefix) catch { _ => -2 }
        if got == want && name.has_suffix(".md") {
          return issues + "/" + name
        }
      }
    }
  }
  @core.refuse(
    NoSuchId,
    "no local ticket `\{id}`",
    "give a ticket file's path, or `--feature <slug>` and its number, `spec` or `map`",
  )
}

///|
/// The number of a local ticket file, its name's `NN` prefix.
fn tracker_local_number(path : String) -> String {
  let name = match path.rev_find("/") {
    Some(i) => path[i + 1:].to_owned()
    None => path
  }
  match name.find("-") {
    Some(i) => name[:i].to_owned()
    None => name.trim_end(chars=".md").to_owned()
  }
}

///|
/// The text under a ticket's `## Comments` heading; none when it has none.
fn tracker_local_comments(text : String) -> Array[String] {
  let out = []
  let mut inside = false
  for line in @core.text_lines(text) {
    if line.has_prefix("## ") {
      inside = line.trim_end(chars=" ") == "## Comments"
      continue
    }
    if inside {
      out.push(line)
    }
  }
  let body = out.join("\n").trim(chars="\n").to_owned()
  if body == "" {
    []
  } else {
    [body]
  }
}

// --- read -------------------------------------------------------------------

///|
/// `tracker read`: an issue, a PR or MR, or a local ticket file, whole.
async fn tracker_read(op : @core.Op, dir : String, tracker : String) -> Json {
  let id = op.need("id", "issue number, or ticket file")
  let kind = op.choice("kind", ["auto", "issue", "pr", "mr"], default="auto")
  match tracker {
    "local" => {
      let path = tracker_local_path(dir, op, id)
      let text = read_need(path)
      let t = @core.tracker_ticket(text)
      {
        "tracker": "local",
        "kind": "ticket",
        "id": Json::string(id),
        "path": Json::string(absolute_path(path)),
        "title": Json::string(t.title),
        "body": Json::string(text),
        "state": Json::string(t.status),
        "type": Json::string(t.kind),
        "labels": Json::array([]),
        "comments": @core.json_texts(tracker_local_comments(text)),
        "blockers": Json::array(
          t.blocked_by
          .iter()
          .map(b => ({ "id": Json::string(b), "state": Json::null() } : Json))
          .collect(),
        ),
        "part_of": Json::null(),
        "diff": Json::null(),
      }
    }
    "github" => tracker_read_github(dir, @core.tracker_number(id), kind)
    _ => tracker_read_gitlab(dir, @core.tracker_number(id), kind)
  }
}

///|
/// The fields every read answers, from what the tracker answered.
fn tracker_read_json(
  tracker : String,
  kind : String,
  n : String,
  view : Json,
  body : String,
  comments : Array[Json],
  blockers : Array[Json],
  diff : String?,
  created~ : String,
  updated~ : String,
  url~ : String,
) -> Json {
  let labels = tracker_names(view, "labels")
  let part_of = @core.tracker_part_of(body)
  {
    "tracker": Json::string(tracker),
    "kind": Json::string(kind),
    "id": Json::string("#" + n),
    "title": Json::string(tracker_str(view, "title")),
    "body": Json::string(body),
    "state": Json::string(tracker_str(view, "state").to_lower()),
    "labels": @core.json_texts(labels),
    "type": Json::string(@core.tracker_type(labels)),
    "author": Json::string(tracker_name(tracker_get(view, "author"))),
    "created": Json::string(tracker_str(view, created)),
    "updated": Json::string(tracker_str(view, updated)),
    "assignees": @core.json_texts(tracker_names(view, "assignees")),
    "comments": Json::array(comments),
    "blockers": Json::array(blockers),
    "part_of": if part_of == "" {
      Json::null()
    } else {
      Json::string(part_of)
    },
    "url": Json::string(tracker_str(view, url)),
    "diff": match diff {
      Some(d) => Json::string(d)
      None => Json::null()
    },
  }
}

///|
/// The blockers a body's `Blocked by:` line lists, their state unread.
fn tracker_line_blockers(body : String) -> Array[Json] {
  @core.tracker_blockers(@core.tracker_field_value(body, "blocked by")).map(b => {
    ({ "id": Json::string(b), "state": Json::null() } : Json)
  })
}

///|
/// `tracker read` on GitHub: a bare number read as a PR first, then as an
/// issue, as the tracker doc says GitHub's one number space needs.
async fn tracker_read_github(dir : String, n : String, kind : String) -> Json {
  let fields = "number,title,body,state,labels,comments,author,createdAt,updatedAt,assignees,url"
  let mut found = "issue"
  let mut view = Json::null()
  if kind != "issue" {
    match
      tracker_json_maybe(
        dir,
        "gh",
        ["pr", "view", n, "--json", fields],
        why="it reads the pull request",
      ) {
      Some(v) => {
        found = "pr"
        view = v
      }
      None =>
        if kind == "pr" || kind == "mr" {
          @core.refuse(
            NoSuchId,
            "`gh pr view \{n}` found no pull request #\{n}",
            "check the number, or leave out `--kind` to read it as an issue",
          )
        }
    }
  }
  if found == "issue" {
    view = tracker_json(
      dir,
      "gh",
      ["issue", "view", n, "--json", fields],
      why="it reads the issue",
    )
  }
  let body = tracker_str(view, "body")
  let comments = tracker_items(tracker_get(view, "comments")).map(c => {
    (
      {
        "author": Json::string(tracker_name(tracker_get(c, "author"))),
        "body": Json::string(tracker_str(c, "body")),
        "created": Json::string(tracker_str(c, "createdAt")),
      } : Json)
  })
  let mut blockers : Array[Json] = []
  let mut diff = None
  if found == "pr" {
    diff = Some(
      tracker_text(dir, "gh", ["pr", "diff", n], why="it reads the PR's diff"),
    )
  } else {
    match
      tracker_json_maybe(
        dir,
        "gh",
        ["issue", "view", n, "--json", "blockedBy"],
        why="it reads the issue's blockers",
      ) {
      Some(v) =>
        blockers = tracker_items(tracker_get(v, "blockedBy")).map(b => {
          (
            {
              "id": Json::string("#" + tracker_str(b, "number")),
              "state": Json::string(tracker_str(b, "state").to_lower()),
            } : Json)
        })
      None => ()
    }
    if blockers.is_empty() {
      blockers = tracker_line_blockers(body)
    }
  }
  tracker_read_json(
    "github",
    found,
    n,
    view,
    body,
    comments,
    blockers,
    diff,
    created="createdAt",
    updated="updatedAt",
    url="url",
  )
}

///|
/// `tracker read` on GitLab: an issue, or with `--kind mr` a merge request
/// (GitLab numbers them apart), its notes and its blocking links.
async fn tracker_read_gitlab(dir : String, n : String, kind : String) -> Json {
  let mr = kind == "mr" || kind == "pr"
  let surface = if mr { "mr" } else { "issue" }
  let view = tracker_json(
    dir,
    "glab",
    [surface, "view", n, "-F", "json"],
    why="it reads the \{surface}",
  )
  let path = if mr { "merge_requests" } else { "issues" }
  let notes = tracker_json_maybe(
    dir,
    "glab",
    ["api", "projects/:id/\{path}/\{n}/notes?sort=asc&per_page=100"],
    why="it reads the comments",
  ).unwrap_or(Json::array([]))
  let comments : Array[Json] = []
  for note in tracker_items(notes) {
    if tracker_get(note, "system") != Json::boolean(true) {
      comments.push({
        "author": Json::string(tracker_name(tracker_get(note, "author"))),
        "body": Json::string(tracker_str(note, "body")),
        "created": Json::string(tracker_str(note, "created_at")),
      })
    }
  }
  let body = tracker_str(view, "description")
  let mut blockers : Array[Json] = []
  let mut diff = None
  if mr {
    diff = Some(
      tracker_text(dir, "glab", ["mr", "diff", n], why="it reads the MR's diff"),
    )
  } else {
    let links = tracker_json_maybe(
      dir,
      "glab",
      ["api", "projects/:id/issues/\{n}/links"],
      why="it reads the issue's blocking links",
    ).unwrap_or(Json::array([]))
    for link in tracker_items(links) {
      if tracker_str(link, "link_type") == "is_blocked_by" {
        blockers.push({
          "id": Json::string("#" + tracker_str(link, "iid")),
          "state": Json::string(tracker_str(link, "state")),
        })
      }
    }
    if blockers.is_empty() {
      blockers = tracker_line_blockers(body)
    }
  }
  tracker_read_json(
    "gitlab",
    if mr {
      "mr"
    } else {
      "issue"
    },
    n,
    view,
    body,
    comments,
    blockers,
    diff,
    created="created_at",
    updated="updated_at",
    url="web_url",
  )
}

// --- publish ----------------------------------------------------------------

///|
/// The ticket list `file` holds, refused as `tickets` refuses one.
async fn tracker_tickets(file : String) -> @core.Tickets {
  let text = read_need(file)
  let json : Json = @json.parse(text) catch {
    _ =>
      @core.refuse(
        BadInput,
        "`\{file}` is not JSON",
        "give the `mattpocock-cli.tickets` file the tickets were planned in",
      )
  }
  match @core.Tickets::read(json) {
    Ok(t) => t
    Err(faults) => raise @core.Refuse(faults)
  }
}

///|
/// The GitHub repository `gh` files into, checked as the tracker doc's
/// last convention says: never `mattpocock/skills` unless the user owns it,
/// and a repository not the user's only once they confirmed it.
async fn tracker_github_repo(dir : String, confirmed : String) -> String {
  let repo = tracker_text(
      dir,
      "gh",
      ["repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner"],
      why="it checks which repository an issue would be filed into",
    )
    .trim(chars=" \n")
    .to_owned()
  let login = tracker_text(
      dir,
      "gh",
      ["api", "user", "--jq", ".login"],
      why="it checks whose the repository is",
    )
    .trim(chars=" \n")
    .to_owned()
  let owner = match repo.find("/") {
    Some(i) => repo[:i].to_owned()
    None => repo
  }
  if repo.to_lower() == "mattpocock/skills" && login.to_lower() != "mattpocock" {
    @core.refuse(
      Invalid,
      "`gh` would file into `mattpocock/skills`, the repository these skills come from",
      "file only into the person's own repository: in a fork, `gh repo set-default` it to the fork",
    )
  }
  if owner.to_lower() != login.to_lower() && confirmed != repo {
    @core.refuse(
      Conflict,
      "`gh` would file into `\{repo}`, which is not `\{login}`'s own",
      "ask the person whether to file into `\{repo}`; once they confirm, run again with `--confirm-repo \{repo}`",
    )
  }
  repo
}

///|
/// Whether the `gh` on PATH has the native sub-issue and blocking flags.
async fn tracker_gh_native(dir : String) -> Bool {
  let ran = succeeded(
    program("gh", ["--version"], why="it reads which flags gh has", dir~),
    "gh --version",
  )
  @core.tracker_gh_native(ran.out)
}

///|
/// The title of the issue `n`, for a published ticket's `## Parent`.
async fn tracker_title(dir : String, tracker : String, n : String) -> String {
  if tracker == "github" {
    tracker_text(
      dir,
      "gh",
      ["issue", "view", n, "--json", "title", "--jq", ".title"],
      why="it reads the parent issue's title",
    )
  } else {
    tracker_str(
      tracker_json(
        dir,
        "glab",
        ["issue", "view", n, "-F", "json"],
        why="it reads the parent issue's title",
      ),
      "title",
    )
  }
}

///|
/// `tracker publish`: an issue (or a batch, blockers first) on GitHub or
/// GitLab as the command lines that create it, or a local file written.
async fn tracker_publish(op : @core.Op, dir : String, tracker : String) -> Json {
  let labels = op.values("label")
  let from = op.value("from")
  if tracker == "local" {
    return tracker_publish_local(op, dir, labels, from)
  }
  let parent = match op.value("parent") {
    "" => ""
    p => @core.tracker_number(p)
  }
  // Each issue: the ticket's id (none for one issue), title and body.
  let issues : Array[(String, String, String)] = []
  if from != "" {
    let tickets = tracker_tickets(from)
    let heading = if parent == "" {
      ""
    } else {
      "\{tracker_title(dir, tracker, parent)} #\{parent}"
    }
    for t in @core.tracker_publish_order(tickets) {
      issues.push((t.id, t.title, @core.tracker_issue_body(t, heading)))
    }
  } else {
    issues.push(("", op.need("title", "title"), tracker_body(op)))
  }
  let commands = []
  let mut repo = Json::null()
  if tracker == "github" {
    let name = tracker_github_repo(dir, op.value("confirm-repo"))
    repo = Json::string(name)
    let native = parent != "" && tracker_gh_native(dir)
    for issue in issues {
      let body = if parent != "" && !native {
        @core.tracker_lead(issue.2, ["Part of #\{parent}"])
      } else {
        issue.2
      }
      let words = [
        "gh",
        "issue",
        "create",
        "--repo",
        name,
        "--title",
        issue.1,
        "--body",
        body,
      ]
      for l in labels {
        words.push("--label")
        words.push(l)
      }
      if parent != "" && native {
        words.push("--parent")
        words.push(parent)
      }
      commands.push(tracker_line(words))
    }
  } else {
    for issue in issues {
      let body = if parent != "" {
        @core.tracker_lead(issue.2, ["Part of #\{parent}"])
      } else {
        issue.2
      }
      let words = [
        "glab",
        "issue",
        "create",
        "--title",
        issue.1,
        "--description",
        body,
      ]
      if !labels.is_empty() {
        words.push("--label")
        words.push(labels.join(","))
      }
      if parent != "" {
        words.push("--linked-issues")
        words.push(parent)
        words.push("--link-type")
        words.push("relates_to")
      }
      commands.push(tracker_line(words))
    }
  }
  {
    "tracker": Json::string(tracker),
    "repo": repo,
    "issues": Json::array(
      issues.mapi((i, issue) => {
        (
          {
            "id": Json::string(issue.0),
            "title": Json::string(issue.1),
            "command": Json::string(commands[i]),
          } : Json)
      }),
    ),
    "commands": @core.json_texts(commands),
    "next": Json::string(
      "Run `commands` yourself, in order (blockers first): this tool never writes to a remote tracker. Note each issue's number as it is created; then wire the blocking edges with `\{@core.binary} tracker link`" +
      (if from != "" { " --from \{from} --ids <id>=<number>,…" } else { "" }) +
      ".",
    ),
  }
}

///|
/// `tracker publish` on a local tracker: a spec, a map, or a ticket file
/// numbered after the last, under `.scratch/<feature>/`.
async fn tracker_publish_local(
  op : @core.Op,
  dir : String,
  labels : Array[String],
  from : String,
) -> Json {
  if from != "" {
    @core.refuse(
      Invalid,
      "a local tracker's tickets are files: `--from` publishes to a real tracker",
      "run `\{@core.binary} tickets write \{from} --feature <slug>`",
    )
  }
  if op.value("parent") != "" {
    @core.refuse(
      Invalid,
      "a local ticket belongs to its feature's directory: it has no parent issue",
      "leave out `--parent`; give `--feature` the parent's directory",
    )
  }
  let feature = tracker_feature(op)
  let shape = op.choice("as", ["issue", "spec", "map"], default="issue")
  let title = op.need("title", "title")
  let body = tracker_body(op).trim(chars="\n").to_owned()
  let fields = []
  let mut status = ""
  for l in labels {
    if l.has_prefix("wayfinder:") {
      if l != "wayfinder:map" {
        fields.push("Type: " + l[10:].to_owned())
      }
    } else if status == "" {
      status = l
      fields.push("Status: " + l)
    }
  }
  let (path, heading) = if shape == "issue" {
    let issues = join(dir, feature + "/issues")
    let slug = @core.slug(title)
    let mut last = 0
    let mut same = ""
    for name in names(issues) {
      if name.has_suffix(".md") {
        let n = @core.tracker_int(tracker_local_number(name)) catch { _ => 0 }
        if n > last {
          last = n
        }
        if name.has_suffix("-" + slug + ".md") {
          same = name
        }
      }
    }
    if same != "" {
      (issues + "/" + same, "\{tracker_local_number(same)}: \{title}")
    } else {
      let nn = (last + 1).to_string().pad_start(2, '0')
      (issues + "/\{nn}-\{slug}.md", "\{nn}: \{title}")
    }
  } else {
    (join(dir, "\{feature}/\{shape}.md"), title)
  }
  let head = if fields.is_empty() { "" } else { fields.join("\n") + "\n\n" }
  let text = "# \{heading}\n\n\{head}\{body}\n"
  let changes = match @core.change_to(path, read_maybe(path), text) {
    Some(c) => [c]
    None => []
  }
  wrote(changes, op.flag("write"), extra={
    "tracker": "local",
    "path": Json::string(absolute_path(path)),
  })
}

// --- link -------------------------------------------------------------------

///|
/// The blocking edges `--edge <child>=<blocker>,…` and `--from` with `--ids`
/// give, each child once with its blockers.
fn tracker_edges_given(
  op : @core.Op,
  from : @core.Tickets?,
) -> Array[(String, Array[String])] raise @core.Refuse {
  let edges : Array[(String, Array[String])] = []
  let add = fn(child : String, blockers : Array[String]) {
    for e in edges {
      if e.0 == child {
        for b in blockers {
          if !e.1.contains(b) {
            e.1.push(b)
          }
        }
        return
      }
    }
    edges.push((child, blockers))
  }
  for e in op.values("edge") {
    guard e.find("=") is Some(i) && i > 0 else {
      @core.refuse(
        Usage,
        "`--edge \{e}` is not `<child>=<blocker>,…`",
        "give each edge as `--edge 12=10,11`: the child, then the issues blocking it",
      )
    }
    let child = @core.tracker_number(e[:i].to_owned())
    let blockers = []
    for b in e[i + 1:].to_owned().split(",") {
      blockers.push(@core.tracker_number(b.to_owned()))
    }
    add(child, blockers)
  }
  if from is Some(tickets) {
    for e in @core.tracker_edges(tickets, tracker_ids(op)) {
      add(e.0, e.1)
    }
  }
  edges
}

///|
/// The ticket ids `--ids <id>=<number>,…` maps to issue numbers.
fn tracker_ids(op : @core.Op) -> Array[(String, String)] raise @core.Refuse {
  let out = []
  for given in op.values("ids") {
    for pair in given.split(",") {
      let pair = pair.trim(chars=" ").to_owned()
      guard pair.find("=") is Some(i) && i > 0 else {
        @core.refuse(
          Usage,
          "`--ids` holds `\{pair}`, not `<ticket id>=<issue number>`",
          "give `--ids t1=12,t2=13`: each ticket's id and the number its issue got",
        )
      }
      out.push((pair[:i].to_owned(), pair[i + 1:].to_owned()))
    }
  }
  out
}

///|
/// `tracker link`: the blocking edges and sub-issue links, wired with real
/// numbers once every issue exists, never touching the parent's state or
/// body.
async fn tracker_link(op : @core.Op, dir : String, tracker : String) -> Json {
  let from = match op.value("from") {
    "" => None
    file => Some(tracker_tickets(file))
  }
  let edges = tracker_edges_given(op, from)
  let parent = match op.value("parent") {
    "" => ""
    p => @core.tracker_number(p)
  }
  let children = []
  for c in op.values("child") {
    let c = @core.tracker_number(c)
    if !children.contains(c) {
      children.push(c)
    }
  }
  if parent != "" && from is Some(_) {
    for pair in tracker_ids(op) {
      let c = @core.tracker_number(pair.1)
      if !children.contains(c) {
        children.push(c)
      }
    }
  }
  if parent != "" &&
    (children.contains(parent) || edges.iter().any(e => e.0 == parent)) {
    @core.refuse(
      Invalid,
      "#\{parent} is the parent: linking would modify it",
      "never close or modify the parent issue; link only its children",
    )
  }
  if children.length() > 0 && parent == "" {
    @core.refuse(
      Usage,
      "`--child` makes sub-issues of `--parent`, which was not given",
      "give `--parent <number>`",
    )
  }
  if edges.is_empty() && children.is_empty() {
    @core.refuse(
      Usage,
      "`tracker link` was given no edge and no child",
      "give `--edge <child>=<blocker>,…`, `--from <tickets.json> --ids <id>=<number>,…`, or `--parent <n> --child <n>`",
    )
  }
  if tracker == "local" {
    if parent != "" {
      @core.refuse(
        Invalid,
        "a local ticket belongs to its feature's directory: it has no parent issue",
        "leave out `--parent` and `--child`",
      )
    }
    return tracker_link_local(op, dir, edges)
  }
  let how = if tracker == "github" {
    match
      op.choice("method", ["auto", "native", "api", "text"], default="auto") {
      "auto" => if tracker_gh_native(dir) { "native" } else { "api" }
      m => m
    }
  } else {
    match op.choice("method", ["auto", "native", "text"], default="auto") {
      "auto" => "native"
      m => m
    }
  }
  let commands = []
  match (tracker, how) {
    ("github", "native") => {
      for e in edges {
        commands.push(
          tracker_line([
            "gh",
            "issue",
            "edit",
            e.0,
            "--add-blocked-by",
            e.1.join(","),
          ]),
        )
      }
      for c in children {
        commands.push(
          tracker_line(["gh", "issue", "edit", parent, "--add-sub-issue", c]),
        )
      }
    }
    ("github", "api") => {
      let repo = tracker_text(
          dir,
          "gh",
          ["repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner"],
          why="it names the repository in the REST calls",
        )
        .trim(chars=" \n")
        .to_owned()
      let ids : Map[String, String] = Map([])
      let all = []
      for e in edges {
        all.append(e.1)
      }
      all.append(children)
      for n in all {
        if !ids.contains(n) {
          ids[n] = tracker_text(
              dir,
              "gh",
              ["api", "repos/\{repo}/issues/\{n}", "--jq", ".id"],
              why="the REST call takes each issue's database id",
            )
            .trim(chars=" \n")
            .to_owned()
        }
      }
      for e in edges {
        for b in e.1 {
          commands.push(
            tracker_line([
              "gh",
              "api",
              "--method",
              "POST",
              "repos/\{repo}/issues/\{e.0}/dependencies/blocked_by",
              "-F",
              "issue_id=\{ids[b]}",
            ]),
          )
        }
      }
      for c in children {
        commands.push(
          tracker_line([
            "gh",
            "api",
            "--method",
            "POST",
            "repos/\{repo}/issues/\{parent}/sub_issues",
            "-F",
            "sub_issue_id=\{ids[c]}",
          ]),
        )
      }
    }
    ("gitlab", "native") => {
      for e in edges {
        commands.push(
          tracker_line([
            "glab",
            "issue",
            "note",
            e.0,
            "--message",
            "/blocked_by " + e.1.map(b => "#" + b).join(" "),
          ]),
        )
      }
      for c in children {
        commands.push(
          tracker_line([
            "glab",
            "issue",
            "note",
            c,
            "--message",
            "/relate #\{parent}",
          ]),
        )
      }
    }
    _ => {
      // A `Blocked by:` line, and `Part of` for a child, at the top of each
      // child's body.
      let touched = []
      for e in edges {
        touched.push(e.0)
      }
      for c in children {
        if !touched.contains(c) {
          touched.push(c)
        }
      }
      for c in touched {
        let lines = []
        if children.contains(c) {
          lines.push("Part of #\{parent}")
        }
        for e in edges {
          if e.0 == c {
            lines.push("Blocked by: " + e.1.map(b => "#" + b).join(", "))
          }
        }
        if tracker == "github" {
          let body = tracker_text(
            dir,
            "gh",
            ["issue", "view", c, "--json", "body", "--jq", ".body"],
            why="it reads the child's body to put the lines at its top",
          )
          commands.push(
            tracker_line([
              "gh",
              "issue",
              "edit",
              c,
              "--body",
              @core.tracker_lead(body, lines),
            ]),
          )
        } else {
          let body = tracker_str(
            tracker_json(
              dir,
              "glab",
              ["issue", "view", c, "-F", "json"],
              why="it reads the child's description to put the lines at its top",
            ),
            "description",
          )
          commands.push(
            tracker_line([
              "glab",
              "issue",
              "update",
              c,
              "--description",
              @core.tracker_lead(body, lines),
            ]),
          )
        }
      }
    }
  }
  {
    "tracker": Json::string(tracker),
    "method": Json::string(how),
    "edges": Json::array(
      edges.map(e => {
        (
          {
            "child": Json::string("#" + e.0),
            "blocked_by": @core.json_texts(e.1.map(b => "#" + b)),
          } : Json)
      }),
    ),
    "children": @core.json_texts(children.map(c => "#" + c)),
    "commands": @core.json_texts(commands),
    "next": Json::string(
      "Run `commands` yourself, in order: this tool never writes to a remote tracker. The parent's state and body stay as they are.",
    ),
  }
}

///|
/// `tracker link` on a local tracker: each child's `Blocked by:` line set
/// to its blockers' numbers, those it listed kept.
async fn tracker_link_local(
  op : @core.Op,
  dir : String,
  edges : Array[(String, Array[String])],
) -> Json {
  let changes = []
  for e in edges {
    let path = tracker_local_path(dir, op, e.0)
    let text = read_need(path)
    let blockers = @core.tracker_ticket(text).blocked_by.iter().collect()
    for b in e.1 {
      let n = tracker_local_number(tracker_local_path(dir, op, b))
      if !blockers.contains(n) {
        blockers.push(n)
      }
    }
    match
      @core.change_to(
        path,
        Some(text),
        @core.tracker_set_field(text, "Blocked by", blockers.join(", ")),
      ) {
      Some(c) => changes.push(c)
      None => ()
    }
  }
  wrote(changes, op.flag("write"), extra={ "tracker": "local" })
}

// --- comment and close ------------------------------------------------------

///|
/// The surface `--kind` names on this tracker: `issue`, or `pr` on GitHub
/// and `mr` on GitLab.
fn tracker_surface(
  op : @core.Op,
  tracker : String,
) -> String raise @core.Refuse {
  match op.choice("kind", ["issue", "pr", "mr"], default="issue") {
    "issue" => "issue"
    _ => if tracker == "gitlab" { "mr" } else { "pr" }
  }
}

///|
/// The line that posts `body` as a comment on `n`.
fn tracker_comment_line(
  tracker : String,
  surface : String,
  n : String,
  body : String,
) -> String {
  if tracker == "github" {
    tracker_line(["gh", surface, "comment", n, "--body", body])
  } else {
    tracker_line(["glab", surface, "note", n, "--message", body])
  }
}

///|
/// `tracker comment`: posts a comment, the triage disclaimer first with
/// `--triage`.
async fn tracker_comment(op : @core.Op, dir : String, tracker : String) -> Json {
  let id = op.need("id", "issue number, or ticket file")
  let body = @core.tracker_comment_body(tracker_body(op), op.flag("triage"))
  if tracker == "local" {
    let path = tracker_local_path(dir, op, id)
    let text = read_need(path)
    let changes = match
      @core.change_to(
        path,
        Some(text),
        @core.tracker_append_comment(text, body),
      ) {
      Some(c) => [c]
      None => []
    }
    return wrote(changes, op.flag("write"), extra={
      "tracker": "local",
      "body": Json::string(body),
    })
  }
  let n = @core.tracker_number(id)
  let line = tracker_comment_line(
    tracker,
    tracker_surface(op, tracker),
    n,
    body,
  )
  {
    "tracker": Json::string(tracker),
    "body": Json::string(body),
    "commands": @core.json_texts([line]),
    "next": Json::string(
      "Run `commands` yourself: this tool never writes to a remote tracker.",
    ),
  }
}

///|
/// The label a triage role has here: `triage-labels.md`'s, else the role.
async fn tracker_role_label(dir : String, role : String) -> String {
  if !@core.triage_roles.contains(role) {
    @core.refuse(
      Usage,
      "`--role` is `\{role}`, not a triage role",
      "give one of \{@core.triage_roles.iter().map(r => "`" + r + "`").collect().join(", ")}",
    )
  }
  match setup_docs(dir).labels {
    Some(doc) =>
      for pair in @core.label_map(doc) {
        if pair.0 == role {
          break pair.1
        }
      } nobreak {
        role
      }
    None => role
  }
}

///|
/// `tracker close`: the explanation posted first, then the close, as both
/// tracker docs order it; with `--role`, that triage label applied between.
async fn tracker_close(op : @core.Op, dir : String, tracker : String) -> Json {
  let id = op.need("id", "issue number, or ticket file")
  let body = @core.tracker_comment_body(tracker_body(op), op.flag("triage"))
  let label = match op.value("role") {
    "" => ""
    role => tracker_role_label(dir, role)
  }
  if tracker == "local" {
    let path = tracker_local_path(dir, op, id)
    let text = read_need(path)
    let after = @core.tracker_set_field(
      @core.tracker_append_comment(text, body),
      "Status",
      if label == "" {
        "resolved"
      } else {
        label
      },
    )
    let changes = match @core.change_to(path, Some(text), after) {
      Some(c) => [c]
      None => []
    }
    return wrote(changes, op.flag("write"), extra={
      "tracker": "local",
      "body": Json::string(body),
    })
  }
  let n = @core.tracker_number(id)
  let surface = tracker_surface(op, tracker)
  let state = if tracker == "github" {
    tracker_text(
      dir,
      "gh",
      [surface, "view", n, "--json", "state", "--jq", ".state"],
      why="it reads whether the \{surface} is already closed",
    )
  } else {
    tracker_str(
      tracker_json(
        dir,
        "glab",
        [surface, "view", n, "-F", "json"],
        why="it reads whether the \{surface} is already closed",
      ),
      "state",
    )
  }
  let closed = ["closed", "merged"].contains(
    state.trim(chars=" \n").to_owned().to_lower(),
  )
  let commands = [tracker_comment_line(tracker, surface, n, body)]
  if label != "" {
    commands.push(
      if tracker == "github" {
        tracker_line(["gh", surface, "edit", n, "--add-label", label])
      } else {
        tracker_line(["glab", surface, "update", n, "--label", label])
      },
    )
  }
  if !closed {
    commands.push(
      if tracker == "github" {
        tracker_line(["gh", surface, "close", n])
      } else {
        tracker_line(["glab", surface, "close", n])
      },
    )
  }
  {
    "tracker": Json::string(tracker),
    "body": Json::string(body),
    "already_closed": Json::boolean(closed),
    "commands": @core.json_texts(commands),
    "next": Json::string(
      "Run `commands` yourself, in order: the comment before the close, since a close drops or takes no comment. This tool never writes to a remote tracker.",
    ),
  }
}

// --- claim ------------------------------------------------------------------

///|
/// Where a session's claims are recorded:
/// `$XDG_STATE_HOME/mattpocock-cli/claims/<session>.json`, by default under
/// `~/.local/state`.
fn tracker_claims_path(session : String) -> String {
  let state = match env_var("XDG_STATE_HOME") {
    "" => env_var("HOME") + "/.local/state"
    s => s
  }
  "\{state}/mattpocock-cli/claims/\{session}.json"
}

///|
/// `tracker claim`: the ticket assigned to the person, its claim recorded
/// for the session.
async fn tracker_claim(op : @core.Op, dir : String, tracker : String) -> Json {
  let id = op.need("id", "issue number, or ticket file")
  let session = op.need("session", "session id")
  if !session
    .iter()
    .all(c => {
      (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      "-_.".contains_char(c)
    }) ||
    session.has_prefix(".") {
    @core.refuse(
      Invalid,
      "`--session \{session}` is not a session id",
      "give letters, digits, `-`, `_` or `.`: the id of this agent session",
    )
  }
  let changes = []
  let commands = []
  let (key, kind) = if tracker == "local" {
    let path = tracker_local_path(dir, op, id)
    let text = read_need(path)
    let t = @core.tracker_ticket(text)
    if t.status.to_lower() == "claimed" || @core.tracker_closed_status(t.status) {
      @core.refuse(
        Conflict,
        "`\{id}` is already `\{t.status}`",
        "take another ticket from the frontier (`\{@core.binary} tickets ready`)",
      )
    }
    match
      @core.change_to(
        path,
        Some(text),
        @core.tracker_set_field(text, "Status", "claimed"),
      ) {
      Some(c) => changes.push(c)
      None => ()
    }
    (absolute_path(path), t.kind)
  } else {
    let n = @core.tracker_number(id)
    let view = if tracker == "github" {
      tracker_json(
        dir,
        "gh",
        ["issue", "view", n, "--json", "assignees,labels,state"],
        why="it reads whether the ticket is already claimed",
      )
    } else {
      tracker_json(
        dir,
        "glab",
        ["issue", "view", n, "-F", "json"],
        why="it reads whether the ticket is already claimed",
      )
    }
    let assignees = tracker_names(view, "assignees")
    if !assignees.is_empty() {
      @core.refuse(
        Conflict,
        "#\{n} is already assigned to \{assignees.join(", ")}: the assignee is the claim",
        "take another ticket from the frontier (`\{@core.binary} tickets ready`)",
      )
    }
    if tracker_str(view, "state").to_lower() == "closed" {
      @core.refuse(
        Conflict,
        "#\{n} is closed",
        "take another ticket from the frontier (`\{@core.binary} tickets ready`)",
      )
    }
    commands.push(
      if tracker == "github" {
        tracker_line(["gh", "issue", "edit", n, "--add-assignee", "@me"])
      } else {
        tracker_line(["glab", "issue", "update", n, "--assignee", "@me"])
      },
    )
    ("#" + n, @core.tracker_type(tracker_names(view, "labels")))
  }
  let record = tracker_claims_path(session)
  let before = read_maybe(record)
  match
    @core.change_to(
      record,
      before,
      @core.tracker_claim_record(before, session, key, kind),
    ) {
    Some(c) => changes.push(c)
    None => ()
  }
  wrote(changes, op.flag("write"), extra={
    "tracker": Json::string(tracker),
    "id": Json::string(key),
    "type": Json::string(kind),
    "record": Json::string(record),
    "commands": @core.json_texts(commands),
  })
}

// --- export -----------------------------------------------------------------

///|
/// `tracker export`: a map's or spec's children as the ticket list
/// `tickets ready` reads, in map order, with their blockers.
async fn tracker_export(op : @core.Op, dir : String, tracker : String) -> Json {
  let (items, out) = match tracker {
    "local" => {
      let feature = tracker_feature(op)
      (tracker_export_local(dir, feature), feature + "/tickets.json")
    }
    "github" => {
      let n = @core.tracker_number(op.need("id", "map or spec issue number"))
      (tracker_export_github(dir, n), ".scratch/issue-\{n}/tickets.json")
    }
    _ => {
      let n = @core.tracker_number(op.need("id", "map or spec issue number"))
      (tracker_export_gitlab(dir, n), ".scratch/issue-\{n}/tickets.json")
    }
  }
  let json = @core.tracker_export(items)
  match @core.Tickets::read(json) {
    Ok(_) => ()
    Err(faults) => raise @core.Refuse(faults)
  }
  let path = join(
    dir,
    match op.value("out") {
      "" => out
      o => o
    },
  )
  let changes = match
    @core.change_to(path, read_maybe(path), json.stringify(indent=2) + "\n") {
    Some(c) => [c]
    None => []
  }
  wrote(changes, op.flag("write"), extra={
    "tracker": Json::string(tracker),
    "path": Json::string(absolute_path(path)),
    "tickets": tracker_get(json, "tickets"),
    "next": Json::string(
      "Run `\{@core.binary} tickets ready \{absolute_path(path)}` for the frontier.",
    ),
  })
}

///|
/// A local effort's tickets: `.scratch/<feature>/issues/NN-*.md` by number.
async fn tracker_export_local(
  dir : String,
  feature : String,
) -> Array[@core.TrackerItem] {
  let issues = join(dir, feature + "/issues")
  let files = names(issues).filter(n => n.has_suffix(".md"))
  // By number: a String sorts shorter first.
  files.sort_by_key(n => {
    @core.tracker_int(tracker_local_number(n)) catch {
      _ => 0
    }
  })
  if files.is_empty() {
    @core.refuse(
      NoSuchId,
      "no ticket files under `\{feature}/issues/`",
      "check `--feature`; the tickets are written by `\{@core.binary} tickets write`",
    )
  }
  let ids = files.map(tracker_local_number)
  let by_value = fn(b : String) -> String {
    let v = @core.tracker_int(b) catch { _ => return b }
    for id in ids {
      let w = @core.tracker_int(id) catch { _ => continue }
      if v == w {
        return id
      }
    }
    b
  }
  let out = []
  for i, name in files {
    let t = @core.tracker_ticket(read_need(issues + "/" + name))
    out.push(@core.TrackerItem::{
      id: ids[i],
      title: t.title,
      closed: @core.tracker_closed_status(t.status),
      assigned: t.status.to_lower() == "claimed",
      blocked_by: FixedArray::from_array(
        t.blocked_by.iter().map(by_value).collect(),
      ),
    })
  }
  out
}

///|
/// The items of `children` (each `(number, view)`), with their blockers:
/// `native` answers a child's native blockers' views (none when it has
/// none), else its body's `Blocked by:` line names them. A blocker outside
/// the children is added after them, so the list's edges resolve.
async fn tracker_export_items(
  children : Array[(String, Json)],
  native : Array[Array[Json]],
  read : async (String) -> Json,
) -> Array[@core.TrackerItem] {
  let inside = children.map(c => c.0)
  let outside : Array[(String, Json)] = []
  let items = []
  for i, child in children {
    let blockers = []
    let views = native[i]
    if views.is_empty() {
      let body = match tracker_str(child.1, "body") {
        "" => tracker_str(child.1, "description")
        b => b
      }
      for
        b in @core.tracker_blockers(
          @core.tracker_field_value(body, "blocked by"),
        ) {
        let n = b.trim_start(chars="#").to_owned()
        blockers.push(n)
        if !inside.contains(n) && !outside.iter().any(o => o.0 == n) {
          outside.push((n, read(n)))
        }
      }
    } else {
      for v in views {
        let n = match tracker_str(v, "number") {
          "" => tracker_str(v, "iid")
          s => s
        }
        blockers.push(n)
        if !inside.contains(n) && !outside.iter().any(o => o.0 == n) {
          outside.push((n, v))
        }
      }
    }
    items.push(tracker_item(child.0, child.1, blockers))
  }
  for o in outside {
    items.push(tracker_item(o.0, o.1, []))
  }
  items
}

///|
/// One exported item of issue `n`, from its view.
fn tracker_item(
  n : String,
  view : Json,
  blockers : Array[String],
) -> @core.TrackerItem {
  {
    id: "#" + n,
    title: tracker_str(view, "title"),
    closed: tracker_str(view, "state").to_lower() == "closed",
    assigned: !tracker_names(view, "assignees").is_empty(),
    blocked_by: FixedArray::from_array(blockers.map(b => "#" + b)),
  }
}

///|
/// A GitHub map's children: its sub-issues, else its task list's issues.
async fn tracker_export_github(
  dir : String,
  n : String,
) -> Array[@core.TrackerItem] {
  let repo = tracker_text(
      dir,
      "gh",
      ["repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner"],
      why="it names the repository in the REST calls",
    )
    .trim(chars=" \n")
    .to_owned()
  let subs = tracker_items(
    tracker_json_maybe(
      dir,
      "gh",
      ["api", "repos/\{repo}/issues/\{n}/sub_issues?per_page=100"],
      why="it reads the map's sub-issues",
    ).unwrap_or(Json::array([])),
  )
  let children = []
  if subs.is_empty() {
    let body = tracker_text(
      dir,
      "gh",
      ["issue", "view", n, "--json", "body", "--jq", ".body"],
      why="it reads the map's task list",
    )
    for c in @core.tracker_task_refs(body) {
      children.push((c, tracker_github_view(dir, c)))
    }
  } else {
    for s in subs {
      children.push((tracker_str(s, "number"), s))
    }
  }
  if children.is_empty() {
    @core.refuse(
      NoSuchId,
      "#\{n} has no sub-issues and no task list of issues",
      "check `--id` names the map or spec whose children are the tickets",
    )
  }
  let native = []
  for c in children {
    native.push(
      tracker_items(
        tracker_json_maybe(
          dir,
          "gh",
          ["api", "repos/\{repo}/issues/\{c.0}/dependencies/blocked_by"],
          why="it reads each ticket's native blockers",
        ).unwrap_or(Json::array([])),
      ),
    )
  }
  tracker_export_items(children, native, async fn(b) {
    tracker_github_view(dir, b)
  })
}

///|
async fn tracker_github_view(dir : String, n : String) -> Json {
  tracker_json(
    dir,
    "gh",
    ["issue", "view", n, "--json", "number,title,state,assignees,body"],
    why="it reads each ticket",
  )
}

///|
/// A GitLab map's children: the issues linked to it (`relates_to`).
async fn tracker_export_gitlab(
  dir : String,
  n : String,
) -> Array[@core.TrackerItem] {
  let links = tracker_items(
    tracker_json(
      dir,
      "glab",
      ["api", "projects/:id/issues/\{n}/links"],
      why="it reads the map's linked issues",
    ),
  )
  let children = []
  for l in links {
    if tracker_str(l, "link_type") == "relates_to" {
      children.push((tracker_str(l, "iid"), l))
    }
  }
  if children.is_empty() {
    @core.refuse(
      NoSuchId,
      "#\{n} has no linked child issues",
      "check `--id` names the map whose children are the tickets",
    )
  }
  let native = []
  for c in children {
    let blockers = []
    for
      l in tracker_items(
        tracker_json_maybe(
          dir,
          "glab",
          ["api", "projects/:id/issues/\{c.0}/links"],
          why="it reads each ticket's blocking links",
        ).unwrap_or(Json::array([])),
      ) {
      if tracker_str(l, "link_type") == "is_blocked_by" {
        blockers.push(l)
      }
    }
    native.push(blockers)
  }
  tracker_export_items(children, native, async fn(b) {
    tracker_json(
      dir,
      "glab",
      ["issue", "view", b, "-F", "json"],
      why="it reads each blocker",
    )
  })
}
