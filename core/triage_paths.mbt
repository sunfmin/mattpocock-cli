///|
/// One reference `paths check` flags: the line it is on, its kind
/// (`path`, `path_line`, `line_number` or `code_block`) and its text.
#derive(Eq, Debug)
pub(all) struct PathsHit {
  line : Int32
  kind : String
  text : String
}

///|
pub impl ToJson for PathsHit with fn to_json(self) {
  {
    "line": Json::number(self.line.to_double()),
    "kind": Json::string(self.kind),
    "text": Json::string(self.text),
  }
}

///|
/// `word` without the quotes, brackets, backticks and trailing punctuation
/// prose wraps a reference in.
fn paths_bare(word : String) -> String {
  word.trim(chars="`'\"()[]{}<>*_,;").trim_end(chars=".:!?").to_owned()
}

///|
/// Whether `name` ends in a file extension: a `.` then one to six letters
/// or digits, after something.
fn paths_has_extension(name : String) -> Bool {
  match name.rev_find(".") {
    Some(i) if i > 0 => {
      let ext = name[i + 1:].to_owned()
      ext.length() >= 1 &&
      ext.length() <= 6 &&
      ext
      .iter()
      .all(c => {
        (c >= 'a' && c <= 'z') ||
        (c >= 'A' && c <= 'Z') ||
        (c >= '0' && c <= '9')
      })
    }
    _ => false
  }
}

///|
/// Whether `word` reads as a file path: no URL, a `/` with something on
/// each side or a leading `./` or `../`, and a file extension or a
/// trailing `/`; a lone slash command such as `/triage` is no path.
fn paths_is_path(word : String) -> Bool {
  if word.contains("://") || !word.contains("/") {
    return false
  }
  let parts = word.split("/").map(p => p.to_owned()).collect()
  let named = parts.filter(p => p != "" && p != "." && p != "..")
  if named.length() < 1 {
    return false
  }
  if word.has_prefix("/") && named.length() == 1 && !word.has_suffix("/") {
    return false
  }
  if word.has_prefix("./") || word.has_prefix("../") {
    return true
  }
  if word.has_suffix("/") {
    return true
  }
  named.length() >= 2 && paths_has_extension(parts[parts.length() - 1])
}

///|
/// Whether `word` is `<file>:<line>`: a file with an extension, then `:`
/// and digits.
fn paths_is_path_line(word : String) -> Bool {
  match word.rev_find(":") {
    Some(i) if i > 0 && i + 1 < word.length() => {
      let digits = word[i + 1:].to_owned()
      digits.iter().all(c => c >= '0' && c <= '9') &&
      paths_has_extension(word[:i].to_owned())
    }
    _ => false
  }
}

///|
/// Whether `word` starts with a digit.
fn paths_numeric(word : String) -> Bool {
  match word.get_char(0) {
    Some(c) => c >= '0' && c <= '9'
    None => false
  }
}

///|
/// The file paths, `path:line` references, "line N" mentions and fenced
/// code of `text`, as to-spec, to-tickets and AGENT-BRIEF.md forbid them.
/// A fenced block whose info string says `prototype`, or whose line before
/// it says it came from a prototype, is the exception they allow.
pub fn paths_hits(text : String) -> Array[PathsHit] {
  let hits = []
  let lines = text_lines(text)
  let mut fence : (Int32, Bool)? = None
  let mut prev = ""
  for i, line in lines {
    let n = i + 1
    let trimmed = line.trim(chars=" ").to_owned()
    if trimmed.has_prefix("```") || trimmed.has_prefix("~~~") {
      match fence {
        Some((start, prototype)) => {
          if !prototype {
            hits.push({
              line: start,
              kind: "code_block",
              text: "lines \{start}-\{n}",
            })
          }
          fence = None
        }
        None => {
          let prototype = trimmed.to_lower().contains("prototype") ||
            prev.to_lower().contains("prototype")
          fence = Some((n, prototype))
        }
      }
      prev = trimmed
      continue
    }
    if fence is Some(_) {
      continue
    }
    if trimmed != "" {
      prev = trimmed
    }
    let words = line
      .split(" ")
      .map(w => w.to_owned())
      .filter(w => w != "")
      .collect()
    for k, raw in words {
      let word = paths_bare(raw)
      if word == "" {
        continue
      }
      if paths_is_path_line(word) {
        hits.push({ line: n, kind: "path_line", text: word, })
      } else if paths_is_path(word) {
        hits.push({ line: n, kind: "path", text: word, })
      }
      let lower = word.to_lower()
      if (lower == "line" || lower == "lines") &&
        k + 1 < words.length() &&
        paths_numeric(paths_bare(words[k + 1])) {
        hits.push({
          line: n,
          kind: "line_number",
          text: word + " " + paths_bare(words[k + 1]),
        })
      }
    }
  }
  match fence {
    Some((start, false)) =>
      hits.push({
        line: start,
        kind: "code_block",
        text: "lines \{start}-end (unclosed)",
      })
    _ => ()
  }
  hits
}

///|
/// The answer of `paths check` and the part of `brief check` it is: the
/// hits, and a `found` fault when there are any.
pub fn paths_findings(text : String) -> (Array[PathsHit], Array[Fault]) {
  let hits = paths_hits(text)
  let faults = if hits.is_empty() {
    []
  } else {
    [
      Fault::{
        code: Found,
        message: "\{hits.length()} file path(s), line number(s) or code block(s): they go stale",
        fix: "advisory: describe the interface, type or behaviour instead, unless the snippet came from a prototype (say so before its fence); you decide",
      },
    ]
  }
  (hits, faults)
}

///|
/// The fields AGENT-BRIEF.md's template requires, as the brief writes
/// each label.
let brief_fields : FixedArray[String] = [
  "Category", "Summary", "Current behavior", "Desired behavior", "Key interfaces",
  "Acceptance criteria", "Out of scope",
]

///|
/// The text after `**<field>:**` on a line of `lines`; `None` when no line
/// has that label.
fn brief_field(lines : Array[String], field : String) -> String? {
  let label = "**" + field + ":**"
  for line in lines {
    let t = line.trim(chars=" ")
    if t.has_prefix(label) {
      return Some(t[label.length():].trim(chars=" ").to_owned())
    }
  }
  None
}

///|
/// The faults of an agent brief against AGENT-BRIEF.md's template: its
/// heading, each field, a category of `bug` or `enhancement`, at least one
/// `- [ ]` criterion under **Acceptance criteria**. File paths are
/// `paths_findings`'.
pub fn brief_faults(text : String) -> Array[String] {
  let lines = text_lines(text)
  let faults = []
  if !lines.iter().any(l => l.trim(chars=" ") == "## Agent Brief") {
    faults.push("no `## Agent Brief` heading")
  }
  for field in brief_fields {
    if brief_field(lines, field) is None {
      faults.push("no **\{field}:** field")
    }
  }
  match brief_field(lines, "Category") {
    Some(c) if c != "bug" && c != "enhancement" =>
      faults.push("**Category:** is `\{c}`, not `bug` or `enhancement`")
    _ => ()
  }
  match
    lines.search_by(l => {
      l.trim(chars=" ").has_prefix("**Acceptance criteria:**")
    }) {
    Some(start) => {
      let mut boxes = 0
      for line in lines[start + 1:] {
        let t = line.trim(chars=" ")
        if t.has_prefix("**") || t.has_prefix("#") {
          break
        }
        if t.has_prefix("- [ ]") {
          boxes = boxes + 1
        }
      }
      if boxes == 0 {
        faults.push("**Acceptance criteria:** has no `- [ ]` criterion")
      }
    }
    None => ()
  }
  faults
}
