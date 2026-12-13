///|
/// The lines of the `## <heading>` section of `lines`: from the line after
/// its heading to the next `## ` heading; `None` when it has none.
fn triage_section(lines : Array[String], heading : String) -> (Int32, Int32)? {
  guard lines.search_by(l => l.trim_end(chars=" ") == "## " + heading)
    is Some(start) else {
    return None
  }
  let mut end = lines.length()
  for i in (start + 1)..<lines.length() {
    if lines[i].has_prefix("## ") || lines[i].has_prefix("# ") {
      end = i
      break
    }
  }
  Some((start + 1, end))
}

///|
/// `lines` with `line` appended as the last item of the `## <heading>`
/// section, after its last non-blank line; the section added at the end
/// when there is none.
fn triage_append(
  lines : Array[String],
  heading : String,
  line : String,
) -> String {
  let out = lines.copy()
  match triage_section(out, heading) {
    Some((start, end)) => {
      let mut last = start - 1
      let mut items = false
      for i in start..<end {
        let t = out[i].trim(chars=" ")
        if t != "" {
          last = i
          if !t.has_prefix("<!--") {
            items = true
          }
        }
      }
      let at = if items {
        out.insert(last + 1, line)
        last + 1
      } else {
        out.insert(last + 1, "")
        out.insert(last + 2, line)
        last + 2
      }
      if at + 1 < out.length() && out[at + 1].trim(chars=" ") != "" {
        out.insert(at + 1, "")
      }
    }
    None => {
      while out.last() == Some("") {
        out.pop() |> ignore
      }
      out.append(["", "## " + heading, "", line])
    }
  }
  out.join("\n").trim_end(chars="\n").to_owned() + "\n"
}

///|
/// What one `.out-of-scope/<concept>.md` says: its H1, its decision line
/// and the issue numbers of its prior requests.
pub fn outofscope_entry(concept : String, text : String) -> Json {
  let lines = text_lines(text)
  let mut decision = ""
  for line in lines {
    let t = line.trim(chars=" ")
    if t.has_prefix("**Decision:**") {
      decision = t["**Decision:**".length():].trim(chars=" ").to_owned()
      break
    }
  }
  if decision == "" {
    let mut past_h1 = false
    for line in lines {
      let t = line.trim(chars=" ")
      if t.has_prefix("# ") {
        past_h1 = true
        continue
      }
      if t.has_prefix("#") {
        break
      }
      if past_h1 && t != "" {
        decision = t.to_owned()
        break
      }
    }
  }
  let requests = []
  match triage_section(lines, "Prior requests") {
    Some((start, end)) =>
      for line in lines[start:end] {
        match outofscope_request_number(line) {
          Some(n) => requests.push(n)
          None => ()
        }
      }
    None => ()
  }
  {
    "path": Json::string(".out-of-scope/\{concept}.md"),
    "concept": Json::string(concept),
    "title": Json::string(h1(text)),
    "decision": Json::string(decision),
    "prior_requests": json_texts(requests),
  }
}

///|
/// The issue number of a `- #n: "title"` line: `#n`; `None` for another
/// line.
fn outofscope_request_number(line : String) -> String? {
  let t = line.trim(chars=" ")
  guard t.has_prefix("- #") else { return None }
  let digits = StringBuilder()
  for c in t[3:] {
    if c >= '0' && c <= '9' {
      digits.write_char(c)
    } else {
      break
    }
  }
  let d = digits.to_string()
  if d == "" {
    None
  } else {
    Some("#" + d)
  }
}

///|
/// An issue number as given, `42` or `#42`, without its `#`; refused
/// `invalid` when it is not one.
pub fn triage_number(given : String, what : String) -> String raise Refuse {
  let n = given.trim_start(chars="#").to_owned()
  if n == "" || !n.iter().all(c => c >= '0' && c <= '9') {
    refuse(
      Invalid,
      "\{what} is `\{given}`, not an issue number",
      "give the issue's number, such as `42` or `#42`",
    )
  }
  n
}

///|
/// The `.out-of-scope/<concept>.md` that records issue `number`, titled
/// `title`, as rejected: its prior requests appended to when `before` holds
/// it (unchanged when it lists the issue already), else created from
/// `heading`, `decision` and `reason`. Refused `invalid` for a concept not
/// in kebab-case, `usage` when creating it lacks a part.
pub fn outofscope_record(
  concept : String,
  number : String,
  title : String,
  before : String?,
  heading : String,
  decision : String,
  reason : String,
) -> FileChange? raise Refuse {
  if !is_kebab(concept) {
    refuse(
      Invalid,
      "the concept `\{concept}` is not kebab-case",
      "name it short and recognisable in kebab-case, as OUT-OF-SCOPE.md says: `dark-mode`, `plugin-system`",
    )
  }
  let path = ".out-of-scope/\{concept}.md"
  let n = triage_number(number, "`--issue`")
  if title.trim(chars=" ") == "" {
    refuse(
      Usage,
      "`outofscope record` takes `--title <issue title>`",
      "give the rejected issue's title",
    )
  }
  let item = "- #\{n}: \"\{title.trim(chars=" ")}\""
  match before {
    Some(text) => {
      let lines = text_lines(text)
      if lines.iter().any(l => outofscope_request_number(l) == Some("#" + n)) {
        return None
      }
      change_to(path, before, triage_append(lines, "Prior requests", item))
    }
    None => {
      let missing = []
      if heading.trim(chars=" ") == "" {
        missing.push("`--heading <concept name>`")
      }
      if decision.trim(chars=" ") == "" {
        missing.push("`--decision <one line>`")
      }
      if reason.trim(chars=" \n") == "" {
        missing.push("`--reason <file|->`")
      }
      if !missing.is_empty() {
        refuse(
          Usage,
          "`\{path}` is not there yet: creating it takes \{missing.join(", ")}",
          "give them: the heading names the concept, the decision is one line, the reason is substantive and durable prose (OUT-OF-SCOPE.md \"Writing the reason\")",
        )
      }
      let text = "# \{heading.trim(chars=" ")}\n\n\{decision.trim(chars=" ")}\n\n## Why this is out of scope\n\n\{reason.trim(chars="\n ")}\n\n## Prior requests\n\n\{item}\n"
      Some(Create(path~, text~))
    }
  }
}
