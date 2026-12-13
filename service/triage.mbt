///|
/// The commands of this section: `triage`, `brief`, `outofscope`, `map`, `paths`.
async fn triage_op(op : @core.Op) -> Json {
  let dir = op.value("dir")
  match (op.command, op.verb) {
    ("triage", "transition") => triage_transition_op(op, dir)
    ("triage", "queue") => triage_queue_op(dir)
    ("triage", "notes") => triage_notes_op(op, dir)
    ("brief", _) => triage_brief_check(op)
    ("paths", _) => triage_paths_check(op)
    ("outofscope", "list") => triage_outofscope_list(dir)
    ("outofscope", _) => triage_outofscope_record(op, dir)
    ("map", "create") => triage_map_create(op, dir)
    ("map", _) => triage_map_record(op, dir)
    _ =>
      @core.refuse(
        Usage,
        "no command `\{op.name()}`",
        "run `\{@core.binary} \{op.command} --help`, then a verb it has",
      )
  }
}

///|
/// The role-to-label map the repository configured, refused
/// `not_configured` without `docs/agents/triage-labels.md`.
async fn triage_label_map(dir : String) -> Array[(String, String)] {
  match setup_docs(dir).labels {
    Some(doc) => @core.label_map(doc)
    None =>
      @core.refuse(
        NotConfigured,
        "no `docs/agents/triage-labels.md`: the role-to-label map is not configured",
        "run /setup-matt-pocock-skills with the triage skill installed (`\{@core.binary} setup write --labels default`)",
      )
  }
}

///|
/// The text an input option names: a file, `-` for stdin; empty when it
/// was not given.
async fn triage_input(op : @core.Op, name : String) -> String {
  match op.value(name) {
    "" => ""
    file => read_need(file)
  }
}

///|
/// The text a check reads: `--text`, else the file positional (`-` for
/// stdin).
async fn triage_checked_text(op : @core.Op) -> String {
  match op.value("text") {
    "" =>
      match op.value("file") {
        "" =>
          @core.refuse(
            Usage,
            "`\{op.name()}` takes a file, `-` for stdin, or `--text <text>`",
            "give the text to check",
          )
        file => read_need(file)
      }
    text => text
  }
}

///|
/// The output of a tracker read, refused `no_program` or `program_failed`.
async fn triage_tool(
  dir : String,
  tool : String,
  args : Array[String],
  why : String,
) -> String {
  succeeded(program(tool, args, why~, dir~), "\{tool} \{args.join(" ")}").out
}

///|
/// The JSON a tracker read answered, refused `program_failed` when it is
/// not JSON.
fn triage_json(text : String, what : String) -> Json raise {
  @json.parse(text) catch {
    _ =>
      @core.refuse(
        ProgramFailed,
        "`\{what}` answered no JSON: \{text.trim(chars="\n ")}",
        "run it yourself to see why, fix that, and run the command again",
      )
  }
}

///|
/// The notes of a GitLab issue or MR, oldest first, read through the API.
async fn triage_glab_notes(
  dir : String,
  kind : String,
  number : String,
) -> Array[Json] {
  let noun = if kind == "pr" { "merge_requests" } else { "issues" }
  let path = "projects/:id/\{noun}/\{number}/notes?sort=asc&per_page=100"
  match
    triage_json(
      triage_tool(dir, "glab", ["api", path], "it reads the notes"),
      "glab api \{path}",
    ) {
    Array(items) => items
    _ => []
  }
}

///|
/// The local issue file `issue` names, under `dir` when it is relative;
/// refused `no_such_id` when it is not there.
async fn triage_local_file(dir : String, issue : String) -> (String, String) {
  let path = join(dir, issue)
  match read_maybe(path) {
    Some(text) => (path, text)
    None =>
      @core.refuse(
        NoSuchId,
        "no issue file `\{path}`",
        "give the path of the issue's file under `.scratch/<feature>/issues/`",
      )
  }
}

///|
/// Issue (or, with `kind` `pr`, PR) `issue` as the configured `tracker`
/// holds it: through `gh` or `glab`, or the local file; with its comments
/// when `comments`.
async fn triage_read(
  dir : String,
  tracker : String,
  kind : String,
  issue : String,
  comments : Bool,
) -> @core.TriageItem {
  match tracker {
    "github" => {
      let n = @core.triage_number(issue, "the issue")
      let noun = if kind == "pr" { "pr" } else { "issue" }
      let fields = if comments {
        "number,title,labels,author,createdAt,comments"
      } else {
        "number,title,labels,author,createdAt"
      }
      let args = [noun, "view", n, "--json", fields]
      let out = triage_tool(dir, "gh", args, "it reads the \{noun}")
      @core.triage_from_gh(triage_json(out, "gh \{args.join(" ")}"), kind)
    }
    "gitlab" => {
      let n = @core.triage_number(issue, "the issue")
      let noun = if kind == "pr" { "mr" } else { "issue" }
      let args = [noun, "view", n, "-F", "json"]
      let out = triage_tool(dir, "glab", args, "it reads the \{noun}")
      let notes = if comments { triage_glab_notes(dir, kind, n) } else { [] }
      @core.triage_from_glab(
        triage_json(out, "glab \{args.join(" ")}"),
        kind,
        notes,
        [],
      )
    }
    "local" => {
      let (path, text) = triage_local_file(dir, issue)
      @core.triage_from_local(path, text)
    }
    _ =>
      @core.refuse(
        Invalid,
        "an `other` tracker is prose: this tool cannot read it",
        "do this step as `docs/agents/issue-tracker.md` describes",
      )
  }
}

///|
/// `issue`, or `pr` with `--pr`.
fn triage_kind(op : @core.Op) -> String {
  if op.flag("pr") {
    "pr"
  } else {
    "issue"
  }
}

///|
/// The category `--category` gives: `bug`, `enhancement`, or empty.
fn triage_category(op : @core.Op) -> String raise {
  match op.value("category") {
    "" => ""
    _ => op.choice("category", ["bug", "enhancement"])
  }
}

///|
/// `triage transition`: a state role applied through the label map, the
/// role invariants and the state machine held.
async fn triage_transition_op(op : @core.Op, dir : String) -> Json {
  let issue = op.need("issue", "number, or issue file")
  let to = op.choice("to", @core.triage_roles.iter().collect())
  let category = triage_category(op)
  let tracker = configured_tracker(dir)
  let map = triage_label_map(dir)
  let comment = match triage_input(op, "comment") {
    "" => ""
    text => @core.triage_disclaimed(text)
  }
  let kind = triage_kind(op)
  let item = triage_read(dir, tracker, kind, issue, false)
  let change = @core.triage_transition(
    item.labels,
    map,
    to,
    category,
    op.flag("override"),
  )
  let object : Map[String, Json] = {
    "tracker": Json::string(tracker),
    "issue": Json::string(item.number),
    "kind": Json::string(kind),
    "title": Json::string(item.title),
    "from": Json::string(change.from),
    "to": Json::string(change.to),
    "add": @core.json_texts(change.add),
    "remove": @core.json_texts(change.remove),
    "close": Json::boolean(change.close),
    "unusual": @core.json_texts(change.unusual),
    "comment": Json::string(comment),
  }
  if tracker == "local" {
    let before = read_need(item.number)
    let after = @core.triage_local_apply(before, change, map, category, comment)
    let changes = match @core.change_to(item.number, Some(before), after) {
      Some(c) => [c]
      None => []
    }
    return wrote(changes, op.flag("write"), extra=object)
  }
  object["commands"] = @core.json_texts(
    @core.triage_commands(tracker, kind, item.number, change, comment),
  )
  object["next"] = Json::string(
    "Confirm with the maintainer what `commands` do (role changes, comment, close), then run them yourself: this tool never writes to a remote tracker.",
  )
  Json::object(object)
}

///|
/// `triage queue`: what needs attention, in three buckets.
async fn triage_queue_op(dir : String) -> Json {
  let docs = setup_docs(dir)
  let tracker = configured_tracker(dir)
  let map = triage_label_map(dir)
  let prs = docs.tracker.map(@core.pr_surface).unwrap_or(false)
  let info = @core.triage_roles[1]
  let info_label = map.filter(p => p.0 == info).map(p => p.1)
  let items : Array[@core.TriageItem] = []
  match tracker {
    "github" => {
      let args = [
        "issue", "list", "--state", "open", "--limit", "1000", "--json", "number,title,labels,author,createdAt,comments",
      ]
      match
        triage_json(
          triage_tool(dir, "gh", args, "it lists the open issues"),
          "gh issue list",
        ) {
        Array(list) =>
          for i in list {
            items.push(@core.triage_from_gh(i, "issue"))
          }
        _ => ()
      }
      if prs {
        let args = [
          "api", "--paginate", "repos/{owner}/{repo}/pulls?state=open&per_page=100",
          "--jq", ".[]",
        ]
        for line in lines(triage_tool(dir, "gh", args, "it lists the open PRs")) {
          let pull = @core.triage_from_pull(triage_json(line, "gh api pulls"))
          if pull.external &&
            pull.labels.iter().any(l => info_label.contains(l)) {
            let view = ["pr", "view", pull.number, "--json", "author,comments"]
            let full = @core.triage_from_gh(
              triage_json(
                triage_tool(dir, "gh", view, "it reads the PR's comments"),
                "gh pr view",
              ),
              "pr",
            )
            items.push({ ..pull, comments: full.comments, })
          } else {
            items.push(pull)
          }
        }
      }
    }
    "gitlab" => {
      let args = ["issue", "list", "-O", "json", "--per-page", "100"]
      match
        triage_json(
          triage_tool(dir, "glab", args, "it lists the open issues"),
          "glab issue list",
        ) {
        Array(list) =>
          for i in list {
            let item = @core.triage_from_glab(i, "issue", [], [])
            if item.labels.iter().any(l => info_label.contains(l)) {
              items.push(
                @core.triage_from_glab(
                  i,
                  "issue",
                  triage_glab_notes(dir, "issue", item.number),
                  [],
                ),
              )
            } else {
              items.push(item)
            }
          }
        _ => ()
      }
      if prs {
        let path = "projects/:id/members/all?per_page=100"
        let members = match
          triage_json(
            triage_tool(
              dir,
              "glab",
              ["api", path],
              "it lists the project's members",
            ),
            "glab api \{path}",
          ) {
          Array(list) =>
            list.map(m => {
              match m {
                Object(o) =>
                  match o.get("username") {
                    Some(String(u)) => u
                    _ => ""
                  }
                _ => ""
              }
            })
          _ => []
        }
        let args = ["mr", "list", "-O", "json", "--per-page", "100"]
        match
          triage_json(
            triage_tool(dir, "glab", args, "it lists the open MRs"),
            "glab mr list",
          ) {
          Array(list) =>
            for m in list {
              let item = @core.triage_from_glab(m, "pr", [], members)
              if item.external &&
                item.labels.iter().any(l => info_label.contains(l)) {
                items.push(
                  @core.triage_from_glab(
                    m,
                    "pr",
                    triage_glab_notes(dir, "pr", item.number),
                    members,
                  ),
                )
              } else {
                items.push(item)
              }
            }
          _ => ()
        }
      }
    }
    "local" => {
      let scratch = join(dir, ".scratch")
      for feature in names(scratch) {
        let issues = scratch + "/" + feature + "/issues"
        for name in names(issues) {
          if !name.has_suffix(".md") {
            continue
          }
          let path = issues + "/" + name
          match read_maybe(path) {
            // A wayfinder ticket (`Type:`) is a decision, not triage work.
            Some(text) if @core.triage_line(text, "Type") == "" =>
              items.push(@core.triage_from_local(path, text))
            _ => ()
          }
        }
      }
    }
    _ =>
      @core.refuse(
        Invalid,
        "an `other` tracker is prose: this tool cannot query it",
        "query it as `docs/agents/issue-tracker.md` describes",
      )
  }
  let answer = @core.triage_queue(items, map, prs)
  match answer {
    Object(o) => {
      o["tracker"] = Json::string(tracker)
      o["next"] = Json::string(
        "Give the maintainer the counts and a one-line summary of each item (yours to write), and let them pick.",
      )
      Json::object(o)
    }
    other => other
  }
}

///|
/// `triage notes`: the prior triage notes of an issue, or the needs-info
/// comment rendered.
async fn triage_notes_op(op : @core.Op, dir : String) -> Json {
  if op.flag("render") {
    let text = @core.triage_notes_render(
      op.values("established"),
      op.values("need"),
      op.value("reporter"),
    )
    return { "comment": Json::string(text) }
  }
  let issue = op.need("issue", "number, or issue file")
  let tracker = configured_tracker(dir)
  let item = triage_read(dir, tracker, triage_kind(op), issue, true)
  match @core.triage_notes(item) {
    Object(o) => {
      o["issue"] = Json::string(item.number)
      o["reporter"] = Json::string(item.author)
      Json::object(o)
    }
    other => other
  }
}

///|
/// `paths check`: the file paths, line numbers and code blocks of a text.
async fn triage_paths_check(op : @core.Op) -> Json {
  let (hits, faults) = @core.paths_findings(triage_checked_text(op))
  @core.report({ "hits": ToJson::to_json(hits) }, faults)
}

///|
/// `brief check`: an agent brief against AGENT-BRIEF.md's template, and
/// `paths check` on it.
async fn triage_brief_check(op : @core.Op) -> Json {
  let text = triage_checked_text(op)
  let missing = @core.brief_faults(text)
  let (hits, found) = @core.paths_findings(text)
  let faults = missing.map(m => @core.Fault::{
    code: Invalid,
    message: m,
    fix: "write the brief as AGENT-BRIEF.md's template shows (`\{@core.binary} help triage/AGENT-BRIEF.md`)",
  })
  @core.report(
    { "missing": @core.json_texts(missing), "hits": ToJson::to_json(hits) },
    faults + found,
  )
}

///|
/// `outofscope list`: every `.out-of-scope/*.md`, with its H1, decision
/// and prior requests.
async fn triage_outofscope_list(dir : String) -> Json {
  let folder = join(dir, ".out-of-scope")
  let out = []
  for name in names(folder) {
    if name.has_suffix(".md") {
      let concept = name[:name.length() - 3].to_owned()
      out.push(@core.outofscope_entry(concept, read_need(folder + "/" + name)))
    }
  }
  {
    "concepts": Json::array(out),
    "next": Json::string(
      "Match the request to a concept by similarity, not keyword (yours to judge); surface a match to the maintainer with its reason.",
    ),
  }
}

///|
/// `outofscope record`: a rejected enhancement recorded, or a reconsidered
/// concept's file removed.
async fn triage_outofscope_record(op : @core.Op, dir : String) -> Json {
  let concept = op.need("concept", "kebab-case concept")
  if !@core.is_kebab(concept) {
    @core.refuse(
      Invalid,
      "the concept `\{concept}` is not kebab-case",
      "name it short and recognisable in kebab-case, as OUT-OF-SCOPE.md says: `dark-mode`, `plugin-system`",
    )
  }
  let path = join(dir, ".out-of-scope/\{concept}.md")
  let before = read_maybe(path)
  let extra : Map[String, Json] = {
    "path": Json::string(".out-of-scope/\{concept}.md"),
  }
  if op.flag("remove") {
    guard before is Some(text) else {
      @core.refuse(
        NoSuchId,
        "no `.out-of-scope/\{concept}.md` to remove",
        "`\{@core.binary} outofscope list` names the concepts there",
      )
    }
    return wrote([Delete(path~, before=text)], op.flag("write"), extra~)
  }
  let reason = if before is None { triage_input(op, "reason") } else { "" }
  let change = @core.outofscope_record(
    concept,
    op.need("issue", "issue number"),
    op.value("title"),
    before,
    op.value("heading"),
    op.value("decision"),
    reason,
  )
  let changes = match change {
    Some(c) => [c.at(dir)]
    None => []
  }
  extra["next"] = Json::string(
    "Post the closing comment on the issue, linking `.out-of-scope/\{concept}.md`, then close it with the wontfix role (`triage transition --to wontfix`).",
  )
  wrote(changes, op.flag("write"), extra~)
}

///|
/// The tracker wayfinder uses: the configured one, else local markdown.
async fn triage_map_tracker(dir : String) -> String {
  match setup_docs(dir).tracker {
    Some(doc) => @core.tracker_kind(doc)
    None => "local"
  }
}

///|
/// A command line from `words`, each quoted for a shell.
fn triage_line_of(words : Array[String]) -> String {
  words.map(@core.shell_word).join(" ")
}

///|
/// `map create`: the map issue's command line, or its local file.
async fn triage_map_create(op : @core.Op, dir : String) -> Json {
  let title = op.need("title", "the map's title")
  let body = @core.map_body(
    op.value("destination"),
    op.value("notes"),
    op.value("fog"),
    op.value("out-of-scope"),
  )
  let tracker = triage_map_tracker(dir)
  match tracker {
    "local" => {
      let effort = match op.value("effort") {
        "" => @core.slug(title)
        e => e
      }
      if !@core.is_kebab(effort) {
        @core.refuse(
          Invalid,
          "the effort `\{effort}` is not kebab-case",
          "give `--effort` in kebab-case: it names `.scratch/<effort>/`",
        )
      }
      let path = ".scratch/\{effort}/map.md"
      wrote(
        [
          @core.FileChange::Create(
            path=join(dir, path),
            text="# \{title}\n\n\{body}",
          ),
        ],
        op.flag("write"),
        extra={ "tracker": Json::string(tracker), "path": Json::string(path) },
      )
    }
    "github" | "gitlab" => {
      let command = if tracker == "github" {
        triage_line_of([
          "gh", "issue", "create", "--title", title, "--label", "wayfinder:map",
          "--body", body,
        ])
      } else {
        triage_line_of([
          "glab", "issue", "create", "--title", title, "--label", "wayfinder:map",
          "--description", body,
        ])
      }
      let tool = if tracker == "github" { "gh" } else { "glab" }
      {
        "tracker": Json::string(tracker),
        "title": Json::string(title),
        "body": Json::string(body),
        "commands": @core.json_texts([command]),
        "next": Json::string(
          "Run `commands` yourself: this tool never writes to a remote tracker. If the tracker lacks the `wayfinder:map` label, `\{tool} label create wayfinder:map` first.",
        ),
      }
    }
    _ =>
      {
        "tracker": Json::string(tracker),
        "title": Json::string(title),
        "body": Json::string(body),
        "commands": @core.json_texts([]),
        "next": Json::string(
          "Create the map as `docs/agents/issue-tracker.md` describes, with this title and body.",
        ),
      }
  }
}

///|
/// `path` relative to the directory of `base`, when it is under it.
fn triage_relative(path : String, base : String) -> String {
  let parent = match base.rev_find("/") {
    Some(i) => base[:i + 1].to_owned()
    None => ""
  }
  if parent != "" && path.has_prefix(parent) {
    path[parent.length():].to_owned()
  } else {
    path
  }
}

///|
/// `map record`: a decision, a cleared fog patch, or a ticket ruled out
/// of scope, written to the map.
async fn triage_map_record(op : @core.Op, dir : String) -> Json {
  let section = op.choice("section", [
    "decisions", "not-yet-specified", "out-of-scope",
  ])
  let map_ref = op.need("map", "map file, or issue number")
  let tracker = triage_map_tracker(dir)
  let write = op.flag("write")
  let remote = tracker == "github" || tracker == "gitlab"
  if !remote && tracker != "local" {
    @core.refuse(
      Invalid,
      "an `other` tracker is prose: this tool cannot edit its map",
      "record it as `docs/agents/issue-tracker.md` describes",
    )
  }
  // The map's body now, and where it lives.
  let (map_path, map_text) = if remote {
    let n = @core.triage_number(map_ref, "`--map`")
    let body = if tracker == "github" {
      let args = ["issue", "view", n, "--json", "body"]
      @core.triage_text_at(
        triage_json(
          triage_tool(dir, "gh", args, "it reads the map"),
          "gh issue view",
        ),
        "body",
      )
    } else {
      let args = ["issue", "view", n, "-F", "json"]
      @core.triage_text_at(
        triage_json(
          triage_tool(dir, "glab", args, "it reads the map"),
          "glab issue view",
        ),
        "description",
      )
    }
    (n, body)
  } else {
    triage_local_file(dir, map_ref)
  }
  if section == "not-yet-specified" {
    let after = @core.map_clear(map_text, op.need("clear", "the patch's line"))
    return triage_map_answer(tracker, map_path, map_text, after, [], [], write)
  }
  // The ticket: its title and link, read from it unless given.
  let ticket = op.need("ticket", "ticket file, or issue number")
  let (ticket_ref, title, link, ticket_text) = if remote {
    let n = @core.triage_number(ticket, "`--ticket`")
    let read = if tracker == "github" {
      let args = ["issue", "view", n, "--json", "title,url"]
      triage_json(
        triage_tool(dir, "gh", args, "it reads the ticket's title"),
        "gh issue view",
      )
    } else {
      let args = ["issue", "view", n, "-F", "json"]
      triage_json(
        triage_tool(dir, "glab", args, "it reads the ticket's title"),
        "glab issue view",
      )
    }
    let url = @core.triage_text_at(
      read,
      if tracker == "github" {
        "url"
      } else {
        "web_url"
      },
    )
    (n, @core.triage_text_at(read, "title"), url, "")
  } else {
    let (path, text) = triage_local_file(dir, ticket)
    (path, @core.h1(text), triage_relative(path, map_path), text)
  }
  let title = match op.value("title") {
    "" => title
    t => t
  }
  let link = match op.value("link") {
    "" => link
    l => l
  }
  let gist = op.value("gist")
  let answer = triage_input(op, "answer")
  let after = if section == "decisions" {
    @core.map_decide(map_text, link, @core.map_line(title, link, gist))
  } else {
    let why = op.need("why", "why it is out of scope")
    @core.map_rule_out(
      map_text,
      link,
      @core.map_line(title, link, gist) +
      ". Out of scope: " +
      why.trim(chars=" .").to_owned(),
    )
  }
  if remote {
    let tool = if tracker == "github" { "gh" } else { "glab" }
    let commands = []
    if section == "decisions" && answer != "" {
      commands.push(
        if tracker == "github" {
          triage_line_of([
            "gh", "issue", "comment", ticket_ref, "--body", answer,
          ])
        } else {
          triage_line_of([
            "glab", "issue", "note", ticket_ref, "--message", answer,
          ])
        },
      )
    }
    commands.push(triage_line_of([tool, "issue", "close", ticket_ref]))
    return triage_map_answer(
      tracker,
      map_path,
      map_text,
      after,
      commands,
      [],
      write,
    )
  }
  let ticket_after = @core.map_resolve_ticket(
    ticket_text,
    if section == "decisions" {
      answer
    } else {
      ""
    },
  )
  let more = match
    @core.change_to(ticket_ref, Some(ticket_text), ticket_after) {
    Some(c) => [c]
    None => []
  }
  triage_map_answer(tracker, map_path, map_text, after, [], more, write)
}

///|
/// What `map record` answers: on a remote tracker, `commands` that end
/// with the map's body edit; locally, the map file's change and `more`.
async fn triage_map_answer(
  tracker : String,
  map : String,
  before : String,
  after : String,
  commands : Array[String],
  more : Array[@core.FileChange],
  write : Bool,
) -> Json {
  if tracker == "local" {
    let changes = more.copy()
    match @core.change_to(map, Some(before), after) {
      Some(c) => changes.push(c)
      None => ()
    }
    return wrote(changes, write, extra={
      "tracker": Json::string(tracker),
      "map": Json::string(map),
    })
  }
  let all = commands.copy()
  if after != before {
    all.push(
      if tracker == "github" {
        triage_line_of(["gh", "issue", "edit", map, "--body", after])
      } else {
        triage_line_of(["glab", "issue", "update", map, "--description", after])
      },
    )
  }
  {
    "tracker": Json::string(tracker),
    "map": Json::string(map),
    "body": Json::string(after),
    "commands": @core.json_texts(all),
    "next": Json::string(
      "Run `commands` yourself, in order: this tool never writes to a remote tracker. Other sessions may edit the map: run this again just before, so the body is current.",
    ),
  }
}
