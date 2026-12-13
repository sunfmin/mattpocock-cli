///|
/// The text of `text` after the first `open` and before the next `close`;
/// empty when either is missing.
pub fn author_between(text : String, open : String, close : String) -> String {
  guard text.find(open) is Some(i) else { return "" }
  let rest = text[i + open.length():].to_owned()
  match rest.find(close) {
    Some(j) => rest[:j].to_owned()
    None => ""
  }
}

///|
/// The JSON object `text` holds, refused `bad_input` when it is no JSON
/// object; `what` names the input in the message.
pub fn author_object(
  text : String,
  what : String,
) -> Map[String, Json] raise Refuse {
  let json = @json.parse(text) catch {
    e =>
      refuse(
        BadInput,
        "\{what} is not JSON: \{e}",
        "give a JSON object, as `--help` shows",
      )
  }
  guard json is Object(object) else {
    refuse(
      BadInput,
      "\{what} is not a JSON object",
      "give a JSON object, as `--help` shows",
    )
  }
  object
}

///|
/// The string `key` holds in `object`, trimmed; empty when it holds none.
pub fn author_text(object : Map[String, Json], key : String) -> String {
  match object.get(key) {
    Some(String(s)) => s.trim(chars=" \n\t").to_owned()
    _ => ""
  }
}

///|
/// The strings the list `key` holds in `object`; `None` when it is no list
/// of strings.
pub fn author_texts(object : Map[String, Json], key : String) -> Array[String]? {
  guard object.get(key) is Some(Array(items)) else { return None }
  let out = []
  for item in items {
    guard item is String(s) else { return None }
    out.push(s.trim(chars=" \n\t").to_owned())
  }
  Some(out)
}

///|
/// `text` safe inside HTML text and attribute values.
pub fn author_html(text : String) -> String {
  text
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
  .replace_all(old="\"", new="&quot;")
}

///|
/// The heading code-review presents the Standards report under.
pub let review_standards_heading : String = "## Standards"

///|
/// The heading code-review presents the Spec report under.
pub let review_spec_heading : String = "## Spec"

///|
/// What the Spec axis reports when the change has no spec (code-review
/// step 4).
pub let review_no_spec : String = "no spec available"

///|
/// code-review step 5: the two reports, each verbatim under its heading,
/// neither merged nor reranked; `no spec available` under `## Spec` when
/// there is no spec. Refused `invalid` for an empty report.
pub fn review_aggregate(
  standards : String,
  spec : String?,
) -> String raise Refuse {
  let standards = standards.trim(chars=" \n\t").to_owned()
  let faults = []
  if standards == "" {
    faults.push(Fault::{
      code: Invalid,
      message: "the Standards report is empty",
      fix: "give the Standards sub-agent's report as it returned it",
    })
  }
  let spec_text = match spec {
    Some(text) => {
      let text = text.trim(chars=" \n\t").to_owned()
      if text == "" {
        faults.push({
          code: Invalid,
          message: "the Spec report is empty",
          fix: "give the Spec sub-agent's report, or leave `--spec` out when there is no spec",
        })
      }
      text
    }
    None => review_no_spec
  }
  if !faults.is_empty() {
    raise Refuse(FixedArray::from_array(faults))
  }
  "\{review_standards_heading}\n\n\{standards}\n\n\{review_spec_heading}\n\n\{spec_text}\n"
}

///|
/// The sections of to-spec's `<spec-template>`, in its order.
pub fn spec_sections() -> Array[String] {
  let template = author_between(
    pinned("engineering/to-spec/SKILL.md"),
    "<spec-template>",
    "</spec-template>",
  )
  text_lines(template)
  .filter(line => line.has_prefix("## "))
  .map(line => line[3:].trim(chars=" ").to_owned())
}

///|
/// The section of the spec that is a numbered list of user stories.
pub let spec_stories_section : String = "User Stories"

///|
/// Whether `story` is a user story as to-spec writes one: `As a(n) <actor>,
/// I want <feature>, so that <benefit>`.
pub fn spec_story_ok(story : String) -> Bool {
  let s = story.trim(chars=" ").to_owned()
  let rest = if s.has_prefix("As an ") {
    s[6:].to_owned()
  } else if s.has_prefix("As a ") {
    s[5:].to_owned()
  } else {
    return false
  }
  match rest.find(", I want ") {
    Some(i) if i > 0 => {
      let after = rest[i + 9:].to_owned()
      match after.find("so that ") {
        Some(j) => j > 0 && after[j + 8:].trim(chars=" ") != ""
        None => false
      }
    }
    _ => false
  }
}

///|
/// `story` without a leading `N. ` a list would give it.
fn spec_unnumbered(story : String) -> String {
  match story.find(". ") {
    Some(i) if i > 0 && story[:i].iter().all(c => c >= '0' && c <= '9') =>
      story[i + 2:].to_owned()
    _ => story
  }
}

///|
/// to-spec's template rendered from `input`, a JSON object holding each
/// section by its heading: a string each, a list of strings for `User
/// Stories`. Refused `invalid` for a missing or unknown section and a
/// story not in the `As a…, I want…, so that…` shape, every fault at once.
pub fn spec_assemble(input : String) -> String raise Refuse {
  let object = author_object(input, "the spec's sections")
  let sections = spec_sections()
  let faults = []
  for key, _ in object {
    if !sections.contains(key) {
      faults.push(Fault::{
        code: Invalid,
        message: "`\{key}` is no section of to-spec's template",
        fix: "give only the sections: \{sections.join(", ")}",
      })
    }
  }
  let out = StringBuilder()
  for section in sections {
    let body = if section == spec_stories_section {
      match author_texts(object, section) {
        Some(stories) if !stories.is_empty() => {
          let lines = []
          for i, story in stories {
            let story = spec_unnumbered(story)
            if !spec_story_ok(story) {
              faults.push({
                code: Invalid,
                message: "user story \{i + 1} is not `As a(n) <actor>, I want <feature>, so that <benefit>`: \{story}",
                fix: "write it in that shape",
              })
            }
            lines.push("\{i + 1}. \{story}")
          }
          lines.join("\n")
        }
        _ => {
          faults.push({
            code: Invalid,
            message: "the section `\{section}` is missing: it takes a list of user stories",
            fix: "give `\"\{section}\": [\"As a …, I want …, so that …\"]`",
          })
          ""
        }
      }
    } else {
      let text = author_text(object, section)
      if text == "" {
        faults.push({
          code: Invalid,
          message: "the section `\{section}` is missing",
          fix: "give `\"\{section}\"`: its text",
        })
      }
      text
    }
    if section != sections[0] {
      out.write_string("\n")
    }
    out.write_string("## \{section}\n\n\{body}\n")
  }
  if !faults.is_empty() {
    raise Refuse(FixedArray::from_array(faults))
  }
  out.to_string()
}

///|
/// The PR body template of the skill `pr`, as pinned.
pub fn pr_template() -> String {
  author_between(pinned("engineering/pr/SKILL.md"), "```markdown\n", "\n```")
}

///|
/// The values `**Door:**` takes, as pr's template names them.
pub fn pr_doors() -> Array[String] {
  let placeholder = author_between(pr_template(), "**Door:** <", ">")
  placeholder.split(" or ").map(s => s.trim(chars=" ").to_owned()).collect()
}

///|
/// `text` with each line after its first indented two spaces: kept inside a
/// list item.
fn pr_indented(text : String) -> String {
  text_lines(text).join("\n  ")
}

///|
/// pr's body template rendered from `input`: `summary`, `before`, `after`,
/// `door`, `blast_radius`, and the optional `door_note` and
/// `ramifications`. Refused `invalid` for a missing field, a door other
/// than one-way or two-way, and a blast radius of more than one word.
pub fn pr_assemble(input : String) -> String raise Refuse {
  let object = author_object(input, "the PR's fields")
  let faults = []
  let need = fn(key : String) {
    let text = author_text(object, key)
    if text == "" {
      faults.push(Fault::{
        code: Invalid,
        message: "`\{key}` is missing",
        fix: "give `\"\{key}\"`, as `pr assemble --help` shows",
      })
    }
    text
  }
  let summary = need("summary")
  let before = need("before")
  let after = need("after")
  let door = need("door")
  let blast = need("blast_radius")
  let doors = pr_doors()
  if door != "" && !doors.contains(door) {
    faults.push({
      code: Invalid,
      message: "`door` is `\{door}`, not one of \{doors.join(", ")}",
      fix: "call it a one-way or a two-way door",
    })
  }
  if blast != "" && blast.iter().any(c => c == ' ' || c == '\n' || c == '\t') {
    faults.push({
      code: Invalid,
      message: "`blast_radius` is `\{blast}`, not one word",
      fix: "name the blast radius in one word; say more in `ramifications`",
    })
  }
  if !faults.is_empty() {
    raise Refuse(FixedArray::from_array(faults))
  }
  let optional = fn(
    text : String,
    placeholder : String,
    value : String,
  ) -> String {
    if value == "" {
      text.replace(old="\n\n" + placeholder, new="")
    } else {
      text.replace(old=placeholder, new=value)
    }
  }
  let body = pr_template()
    .replace(old="<diagram, diff-sketch, or tree>", new=summary)
    .replace(
      old="<screenshot/output/failing test run>",
      new=pr_indented(before),
    )
    .replace(old="<screenshot/output/passing test run>", new=pr_indented(after))
    .replace(old="<one-way or two-way>", new=door)
    .replace(old="<one-word description>", new=blast)
  let body = optional(
    body,
    "<optional: description>",
    author_text(object, "door_note"),
  )
  optional(
    body,
    "<optional: potential ramifications of merge>",
    author_text(object, "ramifications"),
  ) +
  "\n"
}

///|
/// DESIGN-IT-TWICE.md, as pinned.
fn design_twice() -> String {
  pinned("engineering/codebase-design/DESIGN-IT-TWICE.md")
}

///|
/// The design constraint of each sub-agent, Agent 1 to Agent 4, quoted
/// verbatim from DESIGN-IT-TWICE.md.
pub fn design_constraints() -> Array[String] {
  let out = []
  for line in text_lines(design_twice()) {
    if line.has_prefix("- Agent ") {
      match (line.find("\""), line.rev_find("\"")) {
        (Some(i), Some(j)) if j > i => out.push(line[i + 1:j].to_owned())
        _ => ()
      }
    }
  }
  out
}

///|
/// The outputs each sub-agent owes, as DESIGN-IT-TWICE.md numbers them.
pub fn design_outputs() -> Array[String] {
  let block = author_between(
    design_twice(),
    "Each sub-agent outputs:\n\n",
    "\n\n",
  )
  text_lines(block)
}

///|
/// The glossary of codebase-design, as pinned: its `## Glossary` section.
pub fn design_glossary() -> String {
  let text = pinned("engineering/codebase-design/SKILL.md")
  "## Glossary" +
  author_between(text, "## Glossary", "\n## ").trim_end(chars="\n").to_owned()
}

///|
/// The prompt of each of `agents` sub-agents (3 or 4): the technical
/// `brief`, its one design constraint, codebase-design's glossary, the
/// repository's glossary `terms`, and the five outputs. Refused `invalid`
/// for an empty brief.
pub fn design_prompts(
  brief : String,
  agents : Int32,
  terms : Array[Term],
) -> Array[(String, String)] raise Refuse {
  let brief = brief.trim(chars=" \n\t").to_owned()
  if brief == "" {
    refuse(
      Invalid,
      "the technical brief is empty",
      "write the brief: file paths, coupling, dependency category, what sits behind the seam",
    )
  }
  let domain = if terms.is_empty() {
    "The repository has no GLOSSARY.md: name domain concepts as the code and the brief do."
  } else {
    terms
    .map(t => {
      let avoid = if t.avoid.is_empty() {
        ""
      } else {
        " _Avoid_: " + t.avoid.join(", ")
      }
      "- **\{t.term}**: \{t.definition}\{avoid}"
    })
    .join("\n")
  }
  let constraints = design_constraints()
  let outputs = design_outputs().join("\n")
  let out = []
  for i in 0..<agents {
    if i >= constraints.length() {
      break
    }
    let constraint = constraints[i]
    let prompt =
      $|You are Agent \{i + 1} of \{agents}, each designing a radically different interface for the same deepened module ("Design It Twice"). Work in a fresh context; the others will not see your design.
      $|
      $|## Technical brief
      $|
      $|\{brief}
      $|
      $|## Your design constraint
      $|
      $|"\{constraint}"
      $|
      $|\{design_glossary()}
      $|
      $|## The project's domain language (GLOSSARY.md)
      $|
      $|\{domain}
      $|
      $|## Output
      $|
      $|\{outputs}
      $|
    out.push((constraint, prompt))
  }
  out
}
