///|
/// The skill git-guardrails-claude-code, under `skills/`.
let guardrails_skill : String = "misc/git-guardrails-claude-code"

///|
/// The pinned hook script git-guardrails copies.
pub fn guardrails_script() -> String {
  pinned(guardrails_skill + "/scripts/block-dangerous-git.sh")
}

///|
/// The hook command the skill's settings snippet registers for `scope`,
/// `project` or `global`, read from its pinned SKILL.md: the project's
/// first, the global's second.
pub fn guardrails_command(scope : String) -> String {
  let found = []
  for line in text_lines(pinned(guardrails_skill + "/SKILL.md")) {
    let t = line.trim(chars=" ").to_owned()
    guard t.has_prefix("\"command\":") else { continue }
    let parsed : Json = @json.parse("{" + t + "}") catch { _ => continue }
    if parsed is Object(o) && o.get("command") is Some(String(c)) {
      found.push(c)
    }
  }
  match (scope, found) {
    ("project", [p, ..]) => p
    ("global", [_, g, ..]) => g
    _ => ""
  }
}

///|
/// The patterns of a hook script's `DANGEROUS_PATTERNS` array, as written
/// between their quotes; `None` when it has no such array.
pub fn guardrails_patterns(script : String) -> Array[String]? {
  let lines = text_lines(script)
  guard lines.search_by(l => l.trim(chars=" \t") == "DANGEROUS_PATTERNS=(")
    is Some(start) else {
    return None
  }
  let out = []
  for line in lines[start + 1:] {
    let t = line.trim(chars=" \t").to_owned()
    if t == ")" {
      return Some(out)
    }
    if t.length() >= 2 && t.has_prefix("\"") && t.has_suffix("\"") {
      out.push(t[1:t.length() - 1].to_owned())
    }
  }
  None
}

///|
/// `script` with each of `block` added to its `DANGEROUS_PATTERNS` (when
/// not there) and each of `unblock` removed, every other line as it was;
/// and the patterns to unblock it did not hold.
pub fn guardrails_edit(
  script : String,
  block : Array[String],
  unblock : Array[String],
) -> (String, Array[String]) raise Refuse {
  if block.is_empty() && unblock.is_empty() {
    return (script, [])
  }
  for p in block {
    if p == "" ||
      p.contains("\"") ||
      p.contains("$") ||
      p.contains("`") ||
      p.contains("\n") {
      refuse(
        Invalid,
        "`\{p}` cannot be a pattern of the script: it is empty, or holds a quote, `$`, a backtick or a line end",
        "give an extended regular expression without those, as the script's own patterns are",
      )
    }
  }
  guard guardrails_patterns(script) is Some(present) else {
    refuse(
      Invalid,
      "the hook script has no `DANGEROUS_PATTERNS=(` … `)` array to edit",
      "install the pinned script again (`guardrails install`), then edit it",
    )
  }
  let absent = unblock.filter(p => !present.contains(p))
  let lines = text_lines(script)
  let out = []
  let mut inside = false
  for line in lines {
    let t = line.trim(chars=" \t").to_owned()
    if t == "DANGEROUS_PATTERNS=(" {
      inside = true
      out.push(line)
      continue
    }
    if inside && t == ")" {
      inside = false
      let added = []
      for p in block {
        if !present.contains(p) && !added.contains(p) {
          out.push("  \"\{p}\"")
          added.push(p)
        }
      }
      out.push(line)
      continue
    }
    if inside &&
      t.length() >= 2 &&
      unblock.contains(t[1:t.length() - 1].to_owned()) {
      continue
    }
    out.push(line)
  }
  let end = if script.has_suffix("\n") { "\n" } else { "" }
  (out.join("\n") + end, absent)
}

///|
/// Whether the settings `json` registers `command` under a `PreToolUse`
/// entry matching `Bash`.
fn guardrails_registered(json : Json, command : String) -> Bool {
  guard json is Object(root) &&
    root.get("hooks") is Some(Object(hooks)) &&
    hooks.get("PreToolUse") is Some(Array(entries)) else {
    return false
  }
  entries
  .iter()
  .any(e => {
    guard e is Object(entry) &&
      entry.get("matcher") is Some(String("Bash")) &&
      entry.get("hooks") is Some(Array(list)) else {
      return false
    }
    list
    .iter()
    .any(h => {
      h is Object(o) && o.get("command") is Some(String(c)) && c == command
    })
  })
}

///|
/// The settings text `before` (`None`: no file) with the hook `command`
/// merged into `hooks.PreToolUse` under the `Bash` matcher, every other key
/// kept; `None` when it is registered already. Refused `bad_input` for a
/// file that is not a JSON object of that shape.
pub fn guardrails_settings(
  before : String?,
  command : String,
) -> String? raise Refuse {
  let bad = fn(why : String) -> Refuse {
    Refuse([
      {
        code: BadInput,
        message: "the settings file \{why}",
        fix: "fix the file by hand (it is the person's), then run the command again; nothing was written",
      },
    ])
  }
  let json : Json = match before {
    None => Json::object(Map([]))
    Some(text) =>
      @json.parse(text) catch {
        e => raise bad("is not JSON: \{e}")
      }
  }
  if guardrails_registered(json, command) {
    return None
  }
  guard json is Object(root) else { raise bad("is not a JSON object") }
  let hooks = match root.get("hooks") {
    None => {
      let m : Map[String, Json] = Map([])
      root["hooks"] = Json::object(m)
      m
    }
    Some(Object(m)) => m
    Some(_) => raise bad("has a `hooks` that is not an object")
  }
  let entries = match hooks.get("PreToolUse") {
    None => {
      let a : Array[Json] = []
      hooks["PreToolUse"] = Json::array(a)
      a
    }
    Some(Array(a)) => a
    Some(_) => raise bad("has a `hooks.PreToolUse` that is not a list")
  }
  let hook : Json = { "type": "command", "command": Json::string(command) }
  for e in entries {
    if e is Object(entry) &&
      entry.get("matcher") is Some(String("Bash")) &&
      entry.get("hooks") is Some(Array(list)) {
      list.push(hook)
      return Some(json.stringify(indent=2) + "\n")
    }
  }
  entries.push({ "matcher": "Bash", "hooks": [hook] })
  Some(json.stringify(indent=2) + "\n")
}

///|
/// Whether the settings text registers `command`; false when it is no JSON.
pub fn guardrails_has_hook(text : String, command : String) -> Bool {
  let json : Json = @json.parse(text) catch { _ => return false }
  guardrails_registered(json, command)
}
