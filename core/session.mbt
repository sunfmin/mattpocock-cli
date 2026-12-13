///|
/// The directory name Claude Code keeps a working directory's session logs
/// under, in `~/.claude/projects/`: the path with every character but an
/// ASCII letter or digit written `-`.
pub fn session_slug(cwd : String) -> String {
  let out = StringBuilder()
  for c in cwd {
    if (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') {
      out.write_char(c)
    } else {
      out.write_char('-')
    }
  }
  out.to_string()
}

///|
/// One session log: its id (the file's name without `.jsonl`), its path, the
/// first and last `timestamp` its entries carry, and how many entries.
#derive(Eq, Debug)
pub(all) struct SessionSpan {
  id : String
  path : String
  start : String
  end : String
  entries : Int32
}

///|
/// The JSON objects of a JSON-lines log; a line that is no JSON object is
/// skipped.
pub fn session_entries(text : String) -> Array[Map[String, Json]] {
  let out = []
  for line in text_lines(text) {
    if line.trim() == "" {
      continue
    }
    let parsed : Json = @json.parse(line) catch { _ => continue }
    if parsed is Object(object) {
      out.push(object)
    }
  }
  out
}

///|
/// The span of the session log `path` holding `text`.
pub fn session_span(id : String, path : String, text : String) -> SessionSpan {
  let mut start = ""
  let mut end = ""
  let entries = session_entries(text)
  for entry in entries {
    if entry.get("timestamp") is Some(String(t)) {
      if start == "" || t < start {
        start = t
      }
      if t > end {
        end = t
      }
    }
  }
  { id, path, start, end, entries: entries.length(), }
}

///|
/// Whether `text` is a date written `YYYY-MM-DD`.
pub fn session_is_date(text : String) -> Bool {
  let chars = text.to_array()
  if chars.length() != 10 {
    return false
  }
  for i, c in chars {
    let ok = if i == 4 || i == 7 { c == '-' } else { c >= '0' && c <= '9' }
    if !ok {
      return false
    }
  }
  true
}

///|
/// The first ten characters of a timestamp: its date.
fn session_day(t : String) -> String {
  if t.length() >= 10 {
    t[:10].to_owned()
  } else {
    t
  }
}

///|
/// The sessions `id` or `date` picks from `spans`: those whose id starts
/// with `id`; else those whose span covers `date`; else the one that ended
/// last, the current one.
pub fn session_pick(
  spans : Array[SessionSpan],
  id : String,
  date : String,
) -> Array[SessionSpan] {
  if id != "" {
    return spans.filter(s => s.id.has_prefix(id))
  }
  if date != "" {
    return spans.filter(s => {
      s.start != "" &&
      session_day(s.start) <= date &&
      date <= session_day(s.end)
    })
  }
  let mut last : SessionSpan? = None
  for s in spans {
    match last {
      None => last = Some(s)
      Some(l) => if s.end > l.end { last = Some(s) }
    }
  }
  match last {
    Some(s) => [s]
    None => []
  }
}

///|
pub impl ToJson for SessionSpan with fn to_json(self) {
  {
    "id": Json::string(self.id),
    "path": Json::string(self.path),
    "start": Json::string(self.start),
    "end": Json::string(self.end),
    "entries": Json::number(self.entries.to_double()),
  }
}

///|
/// One tool call of a session: the tool, the call's id, what it was given
/// (cut to 120 characters) and the characters of its result.
#derive(Eq, Debug)
pub(all) struct SessionCall {
  tool : String
  id : String
  input : String
  chars : Int32
}

///|
/// The estimated tokens of `chars` characters: one per four, rounded up.
pub fn session_tokens(chars : Int32) -> Int32 {
  (chars + 3) / 4
}

///|
/// The text a tool result carries: a string, or the `text` of each part.
fn session_result_text(content : Json) -> String {
  match content {
    String(s) => s
    Array(parts) => {
      let out = StringBuilder()
      for part in parts {
        match part {
          Object(p) =>
            match p.get("text") {
              Some(String(t)) => out.write_string(t)
              _ =>
                match p.get("source") {
                  Some(Object(src)) =>
                    match src.get("data") {
                      Some(String(d)) => out.write_string(d)
                      _ => ()
                    }
                  _ => ()
                }
            }
          String(s) => out.write_string(s)
          _ => ()
        }
      }
      out.to_string()
    }
    Null => ""
    other => other.stringify()
  }
}

///|
/// The content parts of an entry's `message`.
fn session_parts(entry : Map[String, Json]) -> Array[Map[String, Json]] {
  guard entry.get("message") is Some(Object(message)) &&
    message.get("content") is Some(Array(parts)) else {
    return []
  }
  parts.filter_map(p => if p is Object(o) { Some(o) } else { None })
}

///|
/// Each tool call of a Claude Code session log with the size of its result,
/// in the order the results came; a result the log repeats counts once.
pub fn session_calls(text : String) -> Array[SessionCall] {
  let entries = session_entries(text)
  let uses : Map[String, (String, String)] = Map([])
  for entry in entries {
    for part in session_parts(entry) {
      if part.get("type") is Some(String("tool_use")) &&
        part.get("id") is Some(String(id)) {
        let name = match part.get("name") {
          Some(String(n)) => n
          _ => "?"
        }
        let input = match part.get("input") {
          Some(json) => json.stringify()
          None => ""
        }
        let input = if input.length() > 120 {
          input[:120].to_owned() + "…"
        } else {
          input
        }
        uses[id] = (name, input)
      }
    }
  }
  let calls = []
  let seen : Map[String, Bool] = Map([])
  for entry in entries {
    for part in session_parts(entry) {
      if part.get("type") is Some(String("tool_result")) &&
        part.get("tool_use_id") is Some(String(id)) &&
        !seen.contains(id) {
        seen[id] = true
        let (tool, input) = uses.get(id).unwrap_or(("?", ""))
        let chars = session_result_text(
          part.get("content").unwrap_or(Json::null()),
        ).length()
        calls.push({ tool, id, input, chars, })
      }
    }
  }
  calls
}

///|
/// The costs of `calls`: their totals, the tools ranked by the characters
/// their results returned, and the `top` largest calls.
pub fn session_costs(calls : Array[SessionCall], top : Int32) -> Json {
  let order : Array[String] = []
  let sums : Map[String, (Int32, Int32)] = Map([])
  let mut total = 0
  for call in calls {
    total = total + call.chars
    match sums.get(call.tool) {
      Some((n, c)) => sums[call.tool] = (n + 1, c + call.chars)
      None => {
        order.push(call.tool)
        sums[call.tool] = (1, call.chars)
      }
    }
  }
  let tools = order.map(t => (t, sums.get(t).unwrap_or((0, 0))))
  tools.sort_by((a, b) => {
    let by = b.1.1.compare(a.1.1)
    if by != 0 {
      by
    } else {
      a.0.compare(b.0)
    }
  })
  let ranked = calls.copy()
  ranked.sort_by((a, b) => b.chars.compare(a.chars))
  let top_calls = if ranked.length() > top {
    ranked[:top].to_owned()
  } else {
    ranked
  }
  {
    "calls": Json::number(calls.length().to_double()),
    "chars": Json::number(total.to_double()),
    "tokens": Json::number(session_tokens(total).to_double()),
    "by_tool": Json::array(
      tools.map(t => {
        "tool": Json::string(t.0),
        "calls": Json::number(t.1.0.to_double()),
        "chars": Json::number(t.1.1.to_double()),
        "tokens": Json::number(session_tokens(t.1.1).to_double()),
      }),
    ),
    "top": Json::array(
      top_calls.map(c => {
        "tool": Json::string(c.tool),
        "id": Json::string(c.id),
        "input": Json::string(c.input),
        "chars": Json::number(c.chars.to_double()),
        "tokens": Json::number(session_tokens(c.chars).to_double()),
      }),
    ),
  }
}

///|
/// One steering file's size: where it is, whether it is there, its lines,
/// characters and estimated tokens.
pub fn steering_size(path : String, scope : String, text : String?) -> Json {
  match text {
    None =>
      {
        "path": Json::string(path),
        "scope": Json::string(scope),
        "exists": false,
      }
    Some(t) =>
      {
        "path": Json::string(path),
        "scope": Json::string(scope),
        "exists": true,
        "lines": Json::number(text_lines(t).length().to_double()),
        "chars": Json::number(t.length().to_double()),
        "tokens": Json::number(session_tokens(t.length()).to_double()),
      }
  }
}

///|
/// The line past which retro's Files reference says `CODING_STANDARDS.md`
/// wants navigation pointers to docs.
pub let steering_standards_limit : Int32 = 1000

///|
/// The change that appends `line` to `CLAUDE.md` when it is there (`claude`
/// its text), else to `AGENTS.md`, made when neither is: refused `conflict`
/// when the file already holds the line, `invalid` for a line that is empty
/// or holds a line break.
pub fn steering_pointer(
  claude : String?,
  agents : String?,
  line : String,
) -> FileChange raise Refuse {
  let line = line.trim(chars=" ").to_owned()
  if line == "" || line.contains("\n") {
    refuse(
      Invalid,
      "a pointer is one line, not empty",
      "give `--line` one line naming the file to read and when",
    )
  }
  let (path, before) = match (claude, agents) {
    (Some(t), _) => ("CLAUDE.md", Some(t))
    (None, Some(t)) => ("AGENTS.md", Some(t))
    (None, None) => ("AGENTS.md", None)
  }
  match before {
    None => Create(path~, text=line + "\n")
    Some(text) => {
      if text_lines(text).iter().any(l => l.trim(chars=" ") == line) {
        refuse(
          Conflict,
          "`\{path}` already holds the line `\{line}`",
          "nothing to add: the pointer is there",
        )
      }
      let sep = if text == "" || text.has_suffix("\n") { "" } else { "\n" }
      Edit(path~, before=text, after=text + sep + line + "\n")
    }
  }
}

///|
/// The date and time `ms` milliseconds after the epoch, in UTC: written
/// `2026-12-13 07:05 UTC`, and compact for a file name, `20261213-070500`.
pub fn handoff_stamp(ms : UInt64) -> (String, String) {
  let secs = (ms / 1000UL).reinterpret_as_int64()
  let days = secs / 86400L
  let rest = secs % 86400L
  let z = days + 719468L
  let era = z / 146097L
  let doe = z - era * 146097L
  let yoe = (doe - doe / 1460L + doe / 36524L - doe / 146096L) / 365L
  let doy = doe - (365L * yoe + yoe / 4L - yoe / 100L)
  let mp = (5L * doy + 2L) / 153L
  let d = doy - (153L * mp + 2L) / 5L + 1L
  let m = if mp < 10L { mp + 3L } else { mp - 9L }
  let y = yoe + era * 400L + (if m <= 2L { 1L } else { 0L })
  let two = fn(n : Int64) {
    if n < 10L {
      "0" + n.to_string()
    } else {
      n.to_string()
    }
  }
  let hh = two(rest / 3600L)
  let mm = two(rest % 3600L / 60L)
  let ss = two(rest % 60L)
  (
    "\{y}-\{two(m)}-\{two(d)} \{hh}:\{mm} UTC",
    "\{y}\{two(m)}\{two(d)}-\{hh}\{mm}\{ss}",
  )
}

///|
/// The heading that opens a handoff's suggested skills, as the skill names
/// it.
let handoff_skills_heading : String = "## Suggested skills"

///|
/// The handoff document: the time it was written and the staleness warning,
/// then `summary`, then its `## Suggested skills` section, appended from
/// `skills` when the summary has none. Refused `invalid` when the section is
/// empty, or missing with no `skills` given.
pub fn handoff_document(
  summary : String,
  skills : Array[String],
  written : String,
) -> String raise Refuse {
  let lines = text_lines(summary)
  let mut at : Int32? = None
  for i, l in lines {
    if l.trim(chars=" ").to_lower() == handoff_skills_heading.to_lower() {
      at = Some(i)
    }
  }
  let body = match at {
    Some(i) => {
      let mut filled = false
      for l in lines[i + 1:] {
        if l.has_prefix("#") {
          break
        }
        if l.trim(chars=" ") != "" {
          filled = true
        }
      }
      if !filled && skills.is_empty() {
        refuse(
          Invalid,
          "the summary's `\{handoff_skills_heading}` section is empty",
          "name the skills the next agent should call under it, or give `--skill <name>` for each",
        )
      }
      if !filled {
        let out = lines[:i + 1].to_owned()
        out.push("")
        for s in skills {
          out.push("- " + s)
        }
        out.push("")
        out.append(lines[i + 1:].to_owned())
        out.join("\n").trim_end(chars="\n").to_owned() + "\n"
      } else {
        summary.trim_end(chars="\n").to_owned() + "\n"
      }
    }
    None => {
      if skills.is_empty() {
        refuse(
          Invalid,
          "the summary has no `\{handoff_skills_heading}` section",
          "add one naming the skills the next agent should call, or give `--skill <name>` for each",
        )
      }
      summary.trim_end(chars="\n").to_owned() +
      "\n\n" +
      handoff_skills_heading +
      "\n\n" +
      skills.map(s => "- " + s).join("\n") +
      "\n"
    }
  }
  "Written \{written}. Every claim below was true then but may have moved on: check any state (branches, PRs, issues) before acting on it.\n\n" +
  body
}

///|
/// A questionnaire's text and its file name, `to-questionnaire-<slug>.md`,
/// rendered from `spec` in the skill's template. Refused `bad_input` for a
/// spec missing a field, `invalid` for a compound question.
pub fn questionnaire_render(
  spec : Json,
  slug_given : String,
) -> (String, String) raise Refuse {
  let faults : Array[Fault] = []
  guard spec is Object(o) else {
    refuse(
      BadInput,
      "the questionnaire is not a JSON object",
      "give `{\"title\", \"purpose\", \"from\", \"to\", \"use\", \"context\", \"how_to_answer\", \"themes\": [{\"heading\", \"questions\": [{\"question\", \"why\"}]}]}`",
    )
  }
  let text = fn(key : String) -> String {
    match o.get(key) {
      Some(String(s)) if s.trim(chars=" \n") != "" =>
        s.trim(chars=" \n").to_owned()
      _ => {
        faults.push({
          code: BadInput,
          message: "the questionnaire has no `\{key}`",
          fix: "give `\{key}` as a non-empty string",
        })
        ""
      }
    }
  }
  let title = text("title")
  let purpose = text("purpose")
  let from = text("from")
  let to = text("to")
  let use_ = text("use")
  let context = text("context")
  let how = text("how_to_answer")
  let themes = match o.get("themes") {
    Some(Array(ts)) if !ts.is_empty() => ts
    _ => {
      faults.push({
        code: BadInput,
        message: "the questionnaire has no `themes`",
        fix: "give `themes` as a list of `{\"heading\", \"questions\"}`",
      })
      []
    }
  }
  let out = StringBuilder()
  out.write_string(
    "## \{title}\n\n**Purpose:** \{purpose}\n\n**From:** \{from}, **To:** \{to}, **How your answers will be used:** \{use_}\n\n## Context\n\n\{context}\n\n## How to answer\n\n\{how}\n",
  )
  for ti, theme in themes {
    guard theme is Object(t) &&
      t.get("heading") is Some(String(heading)) &&
      heading.trim(chars=" ") != "" &&
      t.get("questions") is Some(Array(questions)) &&
      !questions.is_empty() else {
      faults.push({
        code: BadInput,
        message: "theme \{ti + 1} is not `{\"heading\", \"questions\": [...]}` with a heading and a question",
        fix: "give each theme a heading and at least one question",
      })
      continue
    }
    out.write_string("\n## \{heading}\n")
    for qi, q in questions {
      let (question, why) = match q {
        String(s) => (s, "")
        Object(qo) =>
          (
            match qo.get("question") {
              Some(String(s)) => s
              _ => ""
            },
            match qo.get("why") {
              Some(String(s)) => s
              _ => ""
            },
          )
        _ => ("", "")
      }
      let question = question.trim(chars=" \n").to_owned()
      if question == "" {
        faults.push({
          code: BadInput,
          message: "question \{qi + 1} of `\{heading}` is empty",
          fix: "give it as a string, or `{\"question\", \"why\"}`",
        })
        continue
      }
      if questionnaire_compound(question) {
        faults.push({
          code: Invalid,
          message: "`\{question}` is compound: two questions joined by \" and \"",
          fix: "split it into two questions, one idea each",
        })
      }
      out.write_string("\n### \{question}\n\n")
      let why = why.trim(chars=" \n").to_owned()
      if why != "" {
        let why = if why.to_lower().has_prefix("why this matters:") {
          why[17:].trim(chars=" ").to_owned()
        } else {
          why
        }
        out.write_string("_Why this matters: \{why}_\n\n")
      }
      out.write_string(">\n")
    }
  }
  out.write_string(
    "\n## Anything else?\n\nAnything we didn't ask that we should know?\n\n>\n",
  )
  if !faults.is_empty() {
    raise Refuse(FixedArray::from_array(faults))
  }
  let s = if slug_given != "" { slug_given } else { slug(title) }
  if !is_slug(s) {
    refuse(
      Invalid,
      "`\{s}` is not a slug",
      "give `--slug` in lowercase letters and digits, joined by single `-`",
    )
  }
  ("to-questionnaire-\{s}.md", out.to_string())
}

///|
/// Whether `question` is compound: clauses joined by " and ", with two
/// question marks.
pub fn questionnaire_compound(question : String) -> Bool {
  let marks = question.iter().filter(c => c == '?').count()
  question.contains(" and ") && marks >= 2
}
