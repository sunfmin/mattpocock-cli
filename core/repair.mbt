///|
/// The pinned human-in-the-loop template `diagnose loop` fills.
pub let diagnose_loop_template : String = "engineering/diagnosing-bugs/scripts/hitl-loop.template.sh"

///|
/// One line of a human-in-the-loop script: a step the person does, or a
/// question whose answer is captured into a shell variable.
#derive(Eq, Debug)
pub(all) enum DiagnoseLoopLine {
  /// `step "<instruction>"`.
  Step(String)
  /// `capture VAR "<question>"`: the variable's name and the question.
  Capture(String, String)
}

///|
/// The names the template's `capture` helper keeps for itself: a capture
/// into one of them sets the helper's own local, and is lost.
let diagnose_loop_reserved : Array[String] = ["var", "question", "answer", "_"]

///|
/// Whether `name` is a shell identifier: a letter or `_`, then letters,
/// digits and `_`.
pub fn diagnose_is_name(name : String) -> Bool {
  if name == "" {
    return false
  }
  for i, c in name {
    let letter = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
    if !(letter || (i > 0 && c >= '0' && c <= '9')) {
      return false
    }
  }
  true
}

///|
/// The text inside a `"…"` word, its `\"` and `\\` unescaped; `None` when
/// `word` is not one double-quoted word.
fn diagnose_unquote(word : String) -> String? {
  guard word.length() >= 2 && word.has_prefix("\"") && word.has_suffix("\"") else {
    return None
  }
  let inner = word[1:word.length() - 1].to_owned()
  let out = StringBuilder()
  let mut escaped = false
  for c in inner {
    if escaped {
      out.write_char(c)
      escaped = false
    } else if c == '\\' {
      escaped = true
    } else if c == '"' {
      return None
    } else {
      out.write_char(c)
    }
  }
  if escaped {
    None
  } else {
    Some(out.to_string())
  }
}

///|
/// `text` as one double-quoted shell word: `\`, `"`, `$` and a backquote
/// escaped, so bash prints it as written.
fn diagnose_quote(text : String) -> String {
  let out = StringBuilder()
  out.write_char('"')
  for c in text {
    if c == '\\' || c == '"' || c == '$' || c == '`' {
      out.write_char('\\')
    }
    out.write_char(c)
  }
  out.write_char('"')
  out.to_string()
}

///|
/// The lines of a loop's input, in order: `step "…"` and `capture VAR "…"`;
/// blank lines and `#` comments skipped. Refused with every fault at once:
/// `bad_input` for a line of neither shape, `invalid` for a capture name
/// that is no shell identifier, is the helper's own, or is captured twice.
pub fn diagnose_loop_lines(
  text : String,
) -> Array[DiagnoseLoopLine] raise Refuse {
  let out = []
  let faults : Array[Fault] = []
  let names : Array[String] = []
  for i, raw in text_lines(text) {
    let line = raw.trim(chars=" \t\r").to_owned()
    let at = "line \{i + 1}"
    if line == "" || line.has_prefix("#") {
      continue
    }
    if line.has_prefix("step ") {
      match diagnose_unquote(line[5:].trim(chars=" ").to_owned()) {
        Some(instruction) => out.push(Step(instruction))
        None =>
          faults.push({
            code: BadInput,
            message: "\{at}: `\{line}` is not `step \"<instruction>\"`",
            fix: "write the instruction in double quotes, escaping `\"` as `\\\"`",
          })
      }
    } else if line.has_prefix("capture ") {
      let rest = line[8:].trim(chars=" ").to_owned()
      let (name, question) = match rest.find(" ") {
        Some(j) =>
          (
            rest[:j].to_owned(),
            diagnose_unquote(rest[j:].trim(chars=" ").to_owned()),
          )
        None => (rest, None)
      }
      if !diagnose_is_name(name) {
        faults.push({
          code: Invalid,
          message: "\{at}: `\{name}` is not a shell identifier",
          fix: "name the capture with letters, digits and `_`, not starting with a digit: `ERROR_MSG`",
        })
      } else if diagnose_loop_reserved.contains(name) {
        faults.push({
          code: Invalid,
          message: "\{at}: `\{name}` is a local of the template's `capture` helper: the answer would be lost",
          fix: "name the capture otherwise, such as `\{name.to_upper()}_SEEN`",
        })
      } else if names.contains(name) {
        faults.push({
          code: Invalid,
          message: "\{at}: `\{name}` is captured twice: the first answer would be lost",
          fix: "give each capture its own name",
        })
      } else {
        names.push(name)
      }
      match question {
        Some(q) => out.push(Capture(name, q))
        None =>
          faults.push({
            code: BadInput,
            message: "\{at}: `\{line}` is not `capture VAR \"<question>\"`",
            fix: "write the question in double quotes after the variable's name",
          })
      }
    } else {
      faults.push({
        code: BadInput,
        message: "\{at}: `\{line}` is neither `step \"…\"` nor `capture VAR \"…\"`",
        fix: "write one `step` or `capture` per line, in the order the person does them",
      })
    }
  }
  if faults.is_empty() && out.is_empty() {
    faults.push({
      code: BadInput,
      message: "the input holds no `step` and no `capture`",
      fix: "write the steps the person does, one per line: `step \"Open the app\"`",
    })
  }
  if !faults.is_empty() {
    raise Refuse(FixedArray::from_array(faults))
  }
  out
}

///|
/// The template with its region between `# --- edit below` and `# --- edit
/// above` replaced by `lines`, and its `--- Captured ---` printf lines
/// generated from the captures; every other line kept byte for byte.
pub fn diagnose_loop_script(
  template : String,
  lines : Array[DiagnoseLoopLine],
) -> String {
  let out = []
  let mut skipping = false
  let mut captured = false
  for line in text_lines(template) {
    if captured {
      // The template's own printf lines: replaced below.
      continue
    }
    if skipping {
      if line.has_prefix("# --- edit above") {
        skipping = false
        out.push("")
        for l in lines {
          out.push(
            match l {
              Step(s) => "step \{diagnose_quote(s)}"
              Capture(name, q) => "capture \{name} \{diagnose_quote(q)}"
            },
          )
          out.push("")
        }
        out.push(line)
      }
      continue
    }
    out.push(line)
    if line.has_prefix("# --- edit below") {
      skipping = true
    } else if line.contains("--- Captured ---") {
      captured = true
      for l in lines {
        if l is Capture(name, _) {
          out.push("printf '\{name}=%s\\n' \"$\{name}\"")
        }
      }
    }
  }
  out.join("\n") + "\n"
}

///|
/// The trailing `KEY=VALUE` lines of a loop's output, in order: what the
/// script printed under `--- Captured ---`.
pub fn diagnose_captured(output : String) -> Array[(String, String)] {
  let lines = text_lines(output)
  let out = []
  let mut i = lines.length() - 1
  while i >= 0 && lines[i].trim(chars=" \r") == "" {
    i = i - 1
  }
  while i >= 0 {
    let line = lines[i].trim_end(chars="\r").to_owned()
    match line.find("=") {
      Some(j) if diagnose_is_name(line[:j].to_owned()) =>
        out.push((line[:j].to_owned(), line[j + 1:].to_owned()))
      _ => break
    }
    i = i - 1
  }
  out.rev()
}

///|
/// The 4-hex tag of `[DEBUG-xxxx]` in `text` at `at`, lowercased; `None`
/// when the four characters there are not hex.
fn diagnose_hex_at(text : String, at : Int32) -> String? {
  guard at + 4 <= text.length() else { return None }
  let tag = text[at:at + 4].to_owned().to_lower()
  if tag.iter().all(c => (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')) {
    Some(tag)
  } else {
    None
  }
}

///|
/// The tags of every `DEBUG-xxxx` in `text`, lowercased, each once.
pub fn diagnose_tags_in(text : String) -> Array[String] {
  let out = []
  let mut rest = text
  while rest.find("DEBUG-") is Some(i) {
    if diagnose_hex_at(rest, i + 6) is Some(tag) && !out.contains(tag) {
      out.push(tag)
    }
    rest = rest[i + 6:].to_owned()
  }
  out
}

///|
/// The tags recorded in `.git/diagnose-tags`: one per line.
pub fn diagnose_recorded(text : String) -> Array[String] {
  text_lines(text).map(l => l.trim(chars=" \r").to_owned()).filter(l => l != "")
}

///|
/// A fresh 4-hex tag, none of `taken`: the first of a sequence `seed`
/// starts, so the same seed and taken tags give the same tag (a preview
/// shows the tag its `--write` records). `None` when all 65536 are taken.
pub fn diagnose_tag_pick(seed : String, taken : Array[String]) -> String? {
  let mut h : UInt32 = 2166136261
  for c in seed {
    h = (h ^ c.to_int().reinterpret_as_uint()) * 16777619
  }
  for _ in 0..<65536 {
    let n = (h ^ (h >> 16)) & 0xffff
    let hex = "0123456789abcdef"
    let tag = StringBuilder()
    for shift in [12, 8, 4, 0] {
      tag.write_char(
        hex.get_char(((n >> shift) & 0xf).reinterpret_as_int()).unwrap(),
      )
    }
    let tag = tag.to_string()
    if !taken.contains(tag) {
      return Some(tag)
    }
    h = h * 16777619 + 1
  }
  None
}

///|
/// One leftover debug line `diagnose cleanup` finds.
#derive(Eq, Debug, ToJson)
pub(all) struct DiagnoseLeftover {
  path : String
  line : Int32
  text : String
  /// Its `DEBUG-xxxx` tag, empty when it has none.
  tag : String
  /// Whether `diagnose tag` issued it.
  recorded : Bool
}

///|
/// The leftovers of `git grep --null -n`'s output: `path\0line\0text`.
pub fn diagnose_leftovers(
  grep : String,
  recorded : Array[String],
) -> Array[DiagnoseLeftover] {
  let out = []
  for row in text_lines(grep) {
    let parts = row.split("\u{0}").map(p => p.to_owned()).collect()
    guard parts.length() >= 3 else { continue }
    let text = parts[2:].join("\u{0}")
    let tag = match diagnose_tags_in(text) {
      [t, ..] => t
      [] => ""
    }
    out.push({
      path: parts[0],
      line: @string.parse_int(parts[1]) catch {
        _ => 0
      },
      text: text.trim(chars=" \t").to_owned(),
      tag,
      recorded: tag != "" && recorded.contains(tag),
    })
  }
  out
}

///|
/// One run of `diagnose repeat`: its exit code, how long it took and the
/// last lines it printed.
#derive(Eq, Debug)
pub(all) struct DiagnoseRun {
  code : Int32
  ms : Int64
  tail : Array[String]
  /// Whether its output holds the captured symptom; `None` with none.
  symptom : Bool?
}

///|
/// The slowest run of a fast loop: "seconds, not minutes".
pub let diagnose_fast_ms : Int64 = 10000

///|
/// A run's verdict: `green` when it exited 0, else `red`.
pub fn DiagnoseRun::verdict(self : DiagnoseRun) -> String {
  if self.code == 0 {
    "green"
  } else {
    "red"
  }
}

///|
/// What `diagnose repeat` answers of `runs`, and a `found` fault for each
/// run whose verdict is not `expect` (when given).
pub fn diagnose_repeat_report(
  command : String,
  runs : Array[DiagnoseRun],
  expect : String,
) -> (Map[String, Json], Array[Fault]) {
  let mut red = 0
  let mut slowest : Int64 = 0
  let mut matched = 0
  for r in runs {
    if r.code != 0 {
      red = red + 1
    }
    if r.ms > slowest {
      slowest = r.ms
    }
    if r.symptom == Some(true) {
      matched = matched + 1
    }
  }
  let n = runs.length()
  let green = n - red
  let object : Map[String, Json] = {
    "command": Json::string(command),
    "runs": Json::array(
      runs.map(r => {
        let o : Map[String, Json] = {
          "verdict": Json::string(r.verdict()),
          "code": Json::number(r.code.to_double()),
          "ms": Json::number(r.ms.to_double()),
          "tail": json_texts(r.tail),
        }
        if r.symptom is Some(s) {
          o["symptom"] = Json::boolean(s)
        }
        Json::object(o)
      }),
    ),
    "verdicts": {
      "red": Json::number(red.to_double()),
      "green": Json::number(green.to_double()),
    },
    "reproduction_rate": Json::number(
      if n == 0 {
        0.0
      } else {
        red.to_double() / n.to_double()
      },
    ),
    "deterministic": Json::boolean(red == 0 || green == 0),
    "slowest_ms": Json::number(slowest.to_double()),
    "fast": Json::boolean(slowest < diagnose_fast_ms),
  }
  if runs.iter().any(r => r.symptom is Some(_)) {
    object["symptom_runs"] = Json::number(matched.to_double())
  }
  let faults = []
  if expect != "" {
    let off = runs.iter().filter(r => r.verdict() != expect).count()
    if off > 0 {
      faults.push({
        code: Found,
        message: "\{off} of \{n} runs went \{if expect == "red" { "green" } else { "red" }}, not \{expect}",
        fix: if expect == "green" {
          "the bug still reproduces: keep diagnosing; the runs' `tail` show how"
        } else {
          "the loop does not go red every run: raise the reproduction rate, or pin what varies"
        },
      })
    }
  }
  (object, faults)
}

///|
/// The ticket list `json` with ticket `id`'s status set to `status`, and the
/// status it had. Refused with the list's faults, `no_such_id` for an id it
/// lacks.
pub fn tickets_mark(
  json : Json,
  id : String,
  status : String,
) -> (Json, String) raise Refuse {
  let list = match Tickets::read(json) {
    Ok(list) => list
    Err(faults) => raise Refuse(faults)
  }
  guard list.tickets.iter().find_first(t => t.id == id) is Some(ticket) else {
    refuse(
      NoSuchId,
      "no ticket `\{id}`",
      "give an id the list holds: \{list.tickets.iter().map(t => "`" + t.id + "`").collect().join(", ")}",
    )
  }
  let before = ticket.status.name()
  guard json is Object(top) && top.get("tickets") is Some(Array(items)) else {
    // `Tickets::read` read it, so it is this shape.
    return (json, before)
  }
  let after_items = items.map(item => {
    match item {
      Object(o) if o.get("id") == Some(Json::string(id)) => {
        let copy : Map[String, Json] = Map([])
        for k, v in o {
          copy[k] = v
        }
        copy["status"] = Json::string(status)
        Json::object(copy)
      }
      other => other
    }
  })
  let copy : Map[String, Json] = Map([])
  for k, v in top {
    copy[k] = v
  }
  copy["tickets"] = Json::array(after_items)
  (Json::object(copy), before)
}

///|
/// The kind of the manifest of the worktrees `integration worktree` made.
pub let integration_manifest_kind : String = "mattpocock-cli.worktrees"

///|
/// One worktree `integration worktree create` made.
#derive(Eq, Debug, ToJson)
pub(all) struct IntegrationWorktree {
  ticket : String
  branch : String
  path : String
  /// The integration branch it was based on.
  base : String
}

///|
/// The worktrees a manifest's text records; none when there is none.
/// Refused `bad_input` when it is not one this tool wrote.
pub fn integration_manifest(
  text : String?,
) -> Array[IntegrationWorktree] raise Refuse {
  guard text is Some(text) else { return [] }
  let bad = fn(why : String) -> Array[IntegrationWorktree] raise Refuse {
    refuse(
      BadInput,
      "the worktree manifest is not this tool's: \{why}",
      "move it aside; `git worktree list` shows the worktrees there are",
    )
  }
  let json = @json.parse(text) catch { e => return bad(e.to_string()) }
  guard json is Object(top) &&
    top.get("kind") == Some(Json::string(integration_manifest_kind)) &&
    top.get("worktrees") is Some(Array(items)) else {
    return bad("no `kind` `\{integration_manifest_kind}` with `worktrees`")
  }
  let out = []
  for item in items {
    guard item is Object(o) &&
      o.get("ticket") is Some(String(ticket)) &&
      o.get("branch") is Some(String(branch)) &&
      o.get("path") is Some(String(path)) &&
      o.get("base") is Some(String(base)) else {
      return bad("a worktree lacks `ticket`, `branch`, `path` or `base`")
    }
    out.push({ ticket, branch, path, base, })
  }
  out
}

///|
/// The manifest's text for `worktrees`.
pub fn integration_manifest_text(
  worktrees : Array[IntegrationWorktree],
) -> String {
  let json : Json = {
    "kind": Json::string(integration_manifest_kind),
    "version": Json::number(1.0),
    "worktrees": Json::array(worktrees.map(w => ToJson::to_json(w))),
  }
  json.stringify(indent=2) + "\n"
}

///|
/// An issue reference as a closing line writes it, `#12`; `None` when `ref`
/// is not a number.
pub fn integration_issue_ref(given : String) -> String? {
  let n = if given.has_prefix("#") { given[1:].to_owned() } else { given }
  if n != "" && n.iter().all(c => c >= '0' && c <= '9') {
    Some("#" + n)
  } else {
    None
  }
}

///|
/// The lines that push the integration branch and open its draft PR (or
/// MR) closing `closes`, for the person's own workflow to run.
pub fn integration_pr_open(
  host : String,
  branch : String,
  base : String,
  title : String,
  closes : Array[String],
) -> Array[String] {
  let body = closes.map(r => "Closes \{r}").join("\n") + "\n"
  let push = ["git", "push", "-u", "origin", branch]
  let create = if host == "gitlab" {
    [
      "glab", "mr", "create", "--draft", "--source-branch", branch, "--target-branch",
      base, "--title", title, "--description", body, "--yes",
    ]
  } else {
    [
      "gh", "pr", "create", "--draft", "--base", base, "--head", branch, "--title",
      title, "--body", body,
    ]
  }
  [push, create].map(words => words.map(shell_word).join(" "))
}

///|
/// The lines that comment each review report (its path and text) on PR or
/// MR `pr` and mark it ready for review.
pub fn integration_pr_ready(
  host : String,
  pr : String,
  reports : Array[(String, String)],
) -> Array[String] {
  let out = []
  for r in reports {
    out.push(
      if host == "gitlab" {
        ["glab", "mr", "note", pr, "--message", r.1]
      } else {
        ["gh", "pr", "comment", pr, "--body-file", r.0]
      },
    )
  }
  out.push(
    if host == "gitlab" {
      ["glab", "mr", "update", pr, "--ready"]
    } else {
      ["gh", "pr", "ready", pr]
    },
  )
  out.map(words => words.map(shell_word).join(" "))
}
