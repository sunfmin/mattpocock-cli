///|
/// The pinned text of an upstream file under `skills/`, such as
/// `engineering/wizard/template.sh`; empty when the pin has none.
pub fn pinned(path : String) -> String {
  match @upstream.find("skills/" + path) {
    Some(file) => file.text
    None => ""
  }
}

///|
/// The five canonical triage roles, in the order the seed table lists them.
pub let triage_roles : FixedArray[String] = [
  "needs-triage", "needs-info", "ready-for-agent", "ready-for-human", "wontfix",
]

///|
/// The configuration files `setup` reads, each `None` when absent.
#derive(Eq, Debug)
pub(all) struct SetupDocs {
  tracker : String?
  labels : String?
  domain : String?
  claude : String?
  agents : String?
  glossary_map : Bool
}

///|
/// The tracker a `docs/agents/issue-tracker.md` describes: `github`,
/// `gitlab`, `local` or `other`, read from its first heading.
pub fn tracker_kind(doc : String) -> String {
  for line in text_lines(doc) {
    if line.has_prefix("# ") || line.has_prefix("## ") {
      let lower = line.to_lower()
      return if lower.contains("github") {
        "github"
      } else if lower.contains("gitlab") {
        "gitlab"
      } else if lower.contains("local") {
        "local"
      } else {
        "other"
      }
    }
  }
  "other"
}

///|
/// Whether the tracker doc's "request surface" flag is `yes`.
pub fn pr_surface(doc : String) -> Bool {
  for line in text_lines(doc) {
    if line.contains("as a request surface:") {
      return line.to_lower().contains("surface: yes")
    }
  }
  false
}

///|
/// The role-to-label map a `triage-labels.md` table holds, each role's own
/// name when the table has no row of it.
pub fn label_map(doc : String) -> Array[(String, String)] {
  let found : Map[String, String] = Map([])
  for line in text_lines(doc) {
    let cells = line
      .split("|")
      .map(c => c.trim(chars=" `").to_owned())
      .collect()
    if cells.length() >= 4 && triage_roles.contains(cells[1]) && cells[2] != "" {
      found[cells[1]] = cells[2]
    }
  }
  triage_roles.iter().map(r => (r, found.get(r).unwrap_or(r))).collect()
}

///|
/// The `## Agent skills` block of `text`: from its heading to the next
/// `## ` heading; `None` when there is none.
pub fn agent_skills_block(text : String) -> String? {
  let lines = text_lines(text)
  agent_skills_bounds(lines).map(b => {
    lines[b.0:b.1].iter().join("\n").trim_end(chars="\n").to_owned()
  })
}

///|
/// Where the `## Agent skills` block of `lines` starts, and the line after
/// its end: the next `## ` heading, or the end.
fn agent_skills_bounds(lines : Array[String]) -> (Int32, Int32)? {
  guard lines.search_by(l => l.trim_end(chars=" ") == "## Agent skills")
    is Some(start) else {
    return None
  }
  let mut end = lines.length()
  for i in (start + 1)..<lines.length() {
    if lines[i].has_prefix("## ") {
      end = i
      break
    }
  }
  Some((start, end))
}

///|
/// `setup check`: what the repository configured, refused
/// `not_configured` when what `need` names is missing; `default_local`
/// reads a missing tracker as local markdown, as wayfinder does.
pub fn setup_check(
  docs : SetupDocs,
  need : Array[String],
  default_local : Bool,
) -> Json raise Refuse {
  let faults = []
  let tracker = match docs.tracker {
    Some(doc) => Some(tracker_kind(doc))
    None if default_local => Some("local")
    None => None
  }
  if tracker is None {
    faults.push(Fault::{
      code: NotConfigured,
      message: "no `docs/agents/issue-tracker.md`: the issue tracker is not configured",
      fix: "run /setup-matt-pocock-skills (`\{binary} setup explore`, then `\{binary} setup write`)",
    })
  }
  if need.contains("labels") && docs.labels is None {
    faults.push({
      code: NotConfigured,
      message: "no `docs/agents/triage-labels.md`: the triage labels are not configured",
      fix: "run /setup-matt-pocock-skills with the triage skill installed (`\{binary} setup write --labels default`)",
    })
  }
  if !faults.is_empty() {
    raise Refuse(FixedArray::from_array(faults))
  }
  let block = match docs.claude.bind(agent_skills_block) {
    Some(b) => Some(("CLAUDE.md", b))
    None => docs.agents.bind(agent_skills_block).map(b => ("AGENTS.md", b))
  }
  let layout = if docs.glossary_map ||
    (block is Some((_, b)) && b.contains("ulti-context")) {
    "multi"
  } else {
    "single"
  }
  let labels : Map[String, Json] = Map([])
  if docs.labels is Some(doc) {
    for pair in label_map(doc) {
      labels[pair.0] = Json::string(pair.1)
    }
  }
  {
    "tracker": Json::string(tracker.unwrap_or("local")),
    "tracker_doc": Json::boolean(docs.tracker is Some(_)),
    "pr_surface": Json::boolean(docs.tracker.map(pr_surface).unwrap_or(false)),
    "labels": if docs.labels is Some(_) {
      Json::object(labels)
    } else {
      Json::null()
    },
    "layout": Json::string(layout),
    "domain_doc": Json::boolean(docs.domain is Some(_)),
    "agent_skills": match block {
      Some((file, _)) => Json::string(file)
      None => Json::null()
    },
  }
}

///|
/// The overrides of `--labels`: `default`, or `role=label,role=label`.
pub fn label_overrides(spec : String) -> Array[(String, String)] raise Refuse {
  let map : Map[String, String] = Map([])
  if spec != "default" {
    for part in spec.split(",") {
      let part = part.trim(chars=" ").to_owned()
      guard part.split("=").collect() is [role, label] &&
        triage_roles.contains(role.to_owned()) &&
        label.trim(chars=" ") != "" else {
        refuse(
          Usage,
          "`--labels` part `\{part}` is not `<role>=<label>` with a role of \{triage_roles.iter().join(", ")}",
          "give `--labels default`, or `role=label` pairs separated by commas",
        )
      }
      map[role.to_owned()] = label.trim(chars=" ").to_owned()
    }
  }
  triage_roles.iter().map(r => (r, map.get(r).unwrap_or(r))).collect()
}

///|
/// `triage-labels.md` from the seed with each role's label set.
pub fn render_labels(labels : Array[(String, String)]) -> String {
  let out = []
  for
    line in text_lines(
      pinned("engineering/setup-matt-pocock-skills/triage-labels.md"),
    ) {
    let cells = line.split("|").map(c => c.to_owned()).collect()
    let role = if cells.length() >= 4 {
      cells[1].trim(chars=" `").to_owned()
    } else {
      ""
    }
    match labels.search_by(p => p.0 == role) {
      Some(i) => {
        let width = cells[2].length()
        cells[2] = (" `" + labels[i].1 + "`").pad_end(width, ' ')
        if !cells[2].has_suffix(" ") {
          cells[2] = cells[2] + " "
        }
        out.push(cells.join("|"))
      }
      None => out.push(line)
    }
  }
  out.join("\n") + "\n"
}

///|
/// The `## Agent skills` block `setup write` puts in CLAUDE.md or
/// AGENTS.md.
pub fn agent_skills(
  tracker : String,
  labels : Array[(String, String)]?,
  layout : String,
) -> String {
  let where_ = match tracker {
    "github" => "Issues live in this repo's GitHub Issues, through the `gh` CLI"
    "gitlab" =>
      "Issues live in this repo's GitLab Issues, through the `glab` CLI. Write merge request (MR) descriptions with the `pr` skill"
    "local" => "Issues live as markdown files under `.scratch/<feature>/`"
    _ => "Issues live in the tracker the doc describes"
  }
  let text = StringBuilder()
  text.write_string(
    "## Agent skills\n\n### Issue tracker\n\n\{where_}. See `docs/agents/issue-tracker.md`.\n",
  )
  if labels is Some(labels) {
    let summary = if labels.iter().all(p => p.0 == p.1) {
      "The five canonical triage roles, each label named as its role"
    } else {
      "The five triage roles, mapped to this tracker's own labels"
    }
    text.write_string(
      "\n### Triage labels\n\n\{summary}. See `docs/agents/triage-labels.md`.\n",
    )
  }
  let layout_line = if layout == "multi" {
    "Multi-context: `GLOSSARY-MAP.md` at the root points to one `GLOSSARY.md` per context"
  } else {
    "Single-context: one `GLOSSARY.md` and `docs/adr/` at the repo root"
  }
  text.write_string(
    "\n### Domain docs\n\n\{layout_line}. See `docs/agents/domain.md`.\n",
  )
  text.to_string()
}

///|
/// `text` with its `## Agent skills` block replaced by `block`, in place, or
/// `block` appended when it has none.
pub fn upsert_block(text : String, block : String) -> String {
  let lines = text_lines(text)
  match agent_skills_bounds(lines) {
    None => {
      let head = text.trim_end(chars="\n")
      if head == "" {
        block
      } else {
        head.to_owned() + "\n\n" + block
      }
    }
    Some((start, end)) => {
      let before = lines[:start].iter().join("\n")
      let after = lines[end:].iter().join("\n")
      let mid = if after == "" { block } else { block + "\n" + after + "\n" }
      if before == "" {
        mid
      } else {
        before + "\n" + mid
      }
    }
  }
}

///|
/// What `setup write` writes: the steering file picked as step 4 says, its
/// block upserted, and the three docs. `claude` and `agents` are the two
/// steering files' texts, `None` when absent; `file` the one to create when
/// neither exists; `docs` the texts the three docs hold now.
pub fn setup_files(
  tracker : String,
  labels : Array[(String, String)]?,
  layout : String,
  file : String,
  claude : String?,
  agents : String?,
  docs : SetupDocs,
) -> Array[FileChange] raise Refuse {
  let (name, before) = match (claude, agents) {
    (Some(text), _) => ("CLAUDE.md", Some(text))
    (None, Some(text)) => ("AGENTS.md", Some(text))
    (None, None) => {
      if file != "CLAUDE.md" && file != "AGENTS.md" {
        refuse(
          Usage,
          "neither `CLAUDE.md` nor `AGENTS.md` exists, and `--file` does not say which to create",
          "ask the person which to create, then give `--file CLAUDE.md` or `--file AGENTS.md`",
        )
      }
      (file, None)
    }
  }
  if tracker == "other" {
    refuse(
      Invalid,
      "an `other` tracker's `docs/agents/issue-tracker.md` is prose the agent writes from the person's description",
      "write `docs/agents/issue-tracker.md` from what the person said, then run `setup write` with the tracker it describes, or skip it",
    )
  }
  let block = agent_skills(tracker, labels, layout)
  let changes = []
  let steering = upsert_block(
      before.unwrap_or(""),
      block.trim_end(chars="\n").to_owned(),
    )
    .trim_end(chars="\n")
    .to_owned() +
    "\n"
  if change_to(name, before, steering) is Some(c) {
    changes.push(c)
  }
  let tracker_doc = pinned(
    "engineering/setup-matt-pocock-skills/issue-tracker-\{tracker}.md",
  )
  if change_to("docs/agents/issue-tracker.md", docs.tracker, tracker_doc)
    is Some(c) {
    changes.push(c)
  }
  if labels is Some(labels) &&
    change_to(
      "docs/agents/triage-labels.md",
      docs.labels,
      render_labels(labels),
    )
    is Some(c) {
    changes.push(c)
  }
  if change_to(
      "docs/agents/domain.md",
      docs.domain,
      pinned("engineering/setup-matt-pocock-skills/domain.md"),
    )
    is Some(c) {
    changes.push(c)
  }
  changes
}

///|
/// The host kind of a remote URL: `github`, `gitlab` or `other`.
pub fn host_kind(url : String) -> String {
  let lower = url.to_lower()
  if lower.contains("github.com") {
    "github"
  } else if lower.contains("gitlab") {
    "gitlab"
  } else {
    "other"
  }
}

///|
/// `text` with each legacy name, `CONTEXT.md` and `CONTEXT-MAP.md`, written
/// as its `GLOSSARY` name.
pub fn rename_context(text : String) -> String {
  text
  .replace_all(old="CONTEXT-MAP.md", new="GLOSSARY-MAP.md")
  .replace_all(old="CONTEXT.md", new="GLOSSARY.md")
}
