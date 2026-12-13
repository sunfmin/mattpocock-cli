///|
fn texts(items : FixedArray[String]) -> Json {
  Json::array(items.iter().map(Json::string).collect())
}

///|
fn int(n : Int32) -> Json {
  Json::number(n.to_double())
}

///|
fn waiting_json(waiting : FixedArray[Waiting]) -> Json {
  Json::array(
    waiting
    .iter()
    .map(w => {
      Json::object({
        "id": Json::string(w.id),
        "title": Json::string(w.title),
        "waits_on": texts(w.waits_on),
      })
    })
    .collect(),
  )
}

///|
fn named_json(items : FixedArray[Named]) -> Json {
  Json::array(
    items
    .iter()
    .map(n => {
      Json::object({ "id": Json::string(n.id), "title": Json::string(n.title) })
    })
    .collect(),
  )
}

///|
fn undo_json(object : Map[String, Json], undo : FixedArray[String]?) -> Unit {
  match undo {
    Some(lines) => object["undo"] = texts(lines)
    None => ()
  }
}

///|
pub impl ToJson for Frontier with fn to_json(self) {
  {
    "done": Json::boolean(self.done),
    "frontier": Json::array(
      self.frontier
      .iter()
      .map(a => {
        Json::object({
          "q": Json::string("Q\{a.number}"),
          "id": Json::string(a.id),
          "title": Json::string(a.title),
        })
      })
      .collect(),
    ),
    "unworded": texts(self.unworded),
    "waiting": waiting_json(self.waiting),
    "settled": int(self.settled),
    "open": int(self.open),
    "round": optional_json(self.round),
    "next": Json::string(self.next),
  }
}

///|
pub impl ToJson for Settled with fn to_json(self) {
  let object : Map[String, Json] = {
    "file": Json::string(self.file),
    "id": Json::string(self.id),
    "answer": optional_json(self.answer),
    "changed": Json::boolean(self.changed),
    "dry_run": Json::boolean(self.dry_run),
    "frontier": texts(self.frontier),
  }
  undo_json(object, self.undo)
  Json::object(object)
}

///|
pub impl ToJson for Board with fn to_json(self) {
  {
    "ready": named_json(self.ready),
    "claimed": named_json(self.claimed),
    "waiting": waiting_json(self.waiting),
    "done": int(self.done),
    "open": int(self.open),
    "all_done": Json::boolean(self.all_done),
  }
}

///|
pub impl ToJson for PlanAnswer with fn to_json(self) {
  {
    "feature": Json::string(self.feature),
    "dir": Json::string(self.dir),
    "files": Json::array(
      self.files
      .iter()
      .map(f => {
        Json::object({
          "path": Json::string(f.file.path),
          "number": Json::string(f.file.number),
          "id": Json::string(f.file.id),
          "title": Json::string(f.file.title),
          "state": Json::string(f.state),
          "text": Json::string(f.file.text),
        })
      })
      .collect(),
    ),
    "next": Json::string(self.next),
  }
}

///|
pub impl ToJson for Wrote with fn to_json(self) {
  let object : Map[String, Json] = {
    "dry_run": Json::boolean(self.dry_run),
    "changed": Json::boolean(self.changed),
    "paths": texts(self.paths),
  }
  undo_json(object, self.undo)
  Json::object(object)
}

///|
pub impl ToJson for Review with fn to_json(self) {
  {
    "base": Json::string(self.base),
    "commit": Json::string(self.commit),
    "merge_base": Json::string(self.merge_base),
    "head": Json::string(self.head),
    "branch": Json::string(self.branch),
    "commands": texts(self.commands),
    "changed": Json::array(
      self.changed
      .iter()
      .map(c => {
        Json::object({
          "path": Json::string(c.path),
          "status": Json::string(c.status),
          "added": optional_json(c.added),
          "deleted": optional_json(c.deleted),
        })
      })
      .collect(),
    ),
    "untracked": texts(self.untracked),
    "commits": Json::array(
      self.commits
      .iter()
      .map(c => {
        Json::object({
          "sha": Json::string(c.sha),
          "subject": Json::string(c.subject),
        })
      })
      .collect(),
    ),
    "issue_refs": texts(self.issue_refs),
    "spec_candidates": texts(self.spec_candidates),
    "standards": texts(self.standards),
    "smells": Json::array(
      self.smells
      .iter()
      .map(s => {
        Json::object({
          "name": Json::string(s.name),
          "what": Json::string(s.what),
          "fix": Json::string(s.fix),
        })
      })
      .collect(),
    ),
    "standards_prompt": Json::string(self.standards_prompt),
    "spec_prompt": Json::string(self.spec_prompt),
    "next": texts(self.next),
  }
}

///|
pub impl ToJson for Diff with fn to_json(self) {
  {
    "pinned": Json::string(self.pinned),
    "revision": Json::string(self.revision),
    "added": texts(self.added),
    "edited": texts(self.edited),
    "removed": texts(self.removed),
    "skills": texts(self.skills),
    "same": Json::boolean(self.same),
    "next": Json::string(self.next),
  }
}

///|
fn step_json(covered : @inventory.Covered) -> Json {
  match covered.step {
    Run(title, command) =>
      {
        "title": Json::string(title),
        "kind": "run",
        "command": Json::string("\{binary} \{command}"),
        "tests": texts(covered.tests),
      }
    Plan(title, command) =>
      {
        "title": Json::string(title),
        "kind": "planned",
        "command": Json::string("\{binary} \{command}"),
      }
    Judge(title, why) =>
      {
        "title": Json::string(title),
        "kind": "judgement",
        "why": Json::string(why),
      }
  }
}

///|
/// The faults a coverage with gaps refuses with.
pub fn coverage_faults(coverage : @inventory.Coverage) -> FixedArray[Fault] {
  FixedArray::from_array(
    coverage.gaps
    .iter()
    .map(g => Fault::{
      code: CoverageGap,
      message: "\{g.kind}: \{g.message}",
      fix: g.fix,
    })
    .collect(),
  )
}

///|
fn coverage_json(coverage : @inventory.Coverage) -> Json {
  let object : Map[String, Json] = {
    "revision": Json::string(coverage.revision),
    "counts": {
      "skills": int(coverage.skills.length()),
      "run": int(coverage.run),
      "planned": int(coverage.plan),
      "judgement": int(coverage.judge),
    },
    "planned": Json::array(
      coverage.planned
      .iter()
      .map(p => {
        Json::object({
          "command": Json::string("\{binary} \{p.0}"),
          "steps": int(p.1),
        })
      })
      .collect(),
    ),
    "skills": Json::array(
      coverage.skills
      .iter()
      .map(s => {
        Json::object({
          "name": Json::string(s.skill.name),
          "path": Json::string(s.skill.path),
          "revision": Json::string(coverage.revision),
          "group": Json::string(s.skill.group.name()),
          "maturity": Json::string(@inventory.maturity(s.skill)),
          "digest": Json::string(s.skill.digest),
          "steps": Json::array(s.steps.iter().map(step_json).collect()),
        })
      })
      .collect(),
    ),
  }
  if coverage.gaps.length() > 0 {
    let faults = coverage_faults(coverage)
    object["error"] = Json::string(Answer::faults(faults).error())
    object["faults"] = ToJson::to_json(faults)
  }
  Json::object(object)
}

///|
/// A refusal's summary; empty for an answer.
pub fn Answer::error(self : Answer) -> String {
  match self {
    Refused(error~, ..) => error
    _ => ""
  }
}

///|
/// An answer prints its fields alone, with no tag naming it.
pub impl ToJson for Answer with fn to_json(self) {
  match self {
    Doctor(findings~) => { "findings": ToJson::to_json(findings) }
    Refused(error~, faults~) =>
      { "error": ToJson::to_json(error), "faults": ToJson::to_json(faults) }
    Frontier(f) => ToJson::to_json(f)
    Settled(s) => ToJson::to_json(s)
    Board(b) => ToJson::to_json(b)
    Plan(p) => ToJson::to_json(p)
    Wrote(w) => ToJson::to_json(w)
    Review(r) => ToJson::to_json(r)
    Coverage(c) => coverage_json(c)
    Diff(d) => ToJson::to_json(d)
  }
}

///|
/// Reads back the two answers other commands compose with: `doctor`'s and a
/// refusal.
pub impl @json.FromJson for Answer with fn from_json(json, path) {
  guard json is Object(object) else {
    raise path.error("an answer is an object")
  }
  if object.get("findings") is Some(findings) {
    Doctor(findings=@json.from_json(findings, path~))
  } else if object.get("error") is Some(String(error)) &&
    object.get("faults") is Some(faults) {
    Refused(error~, faults=@json.from_json(faults, path~))
  } else {
    raise path.error("no answer has these fields")
  }
}
