///|
/// The five sections of a wayfinder map body, in the order "The map body"
/// gives them.
pub let map_sections : FixedArray[String] = [
  "Destination", "Notes", "Decisions so far", "Not yet specified", "Out of scope",
]

///|
/// A wayfinder map's body: the five sections in order, Decisions so far
/// empty, each other one holding the prose given. Refused `invalid` for an
/// empty destination.
pub fn map_body(
  destination : String,
  notes : String,
  fog : String,
  out_of_scope : String,
) -> String raise Refuse {
  if destination.trim(chars=" \n") == "" {
    refuse(
      Invalid,
      "the Destination is empty: every session orients to it before choosing a ticket",
      "settle the destination with the person first (`grill next`), then give it in one or two lines as `--destination`",
    )
  }
  let parts = [destination, notes, "", fog, out_of_scope]
  let out = []
  for i, section in map_sections {
    out.push("## \{section}")
    out.push("")
    let prose = parts[i].trim(chars=" \n").to_owned()
    if prose != "" {
      out.push(prose)
      out.push("")
    }
  }
  out.join("\n").trim_end(chars="\n").to_owned() + "\n"
}

///|
/// Whether `title` is a bare id rather than a name: `#42`, `42`, `!7`.
fn map_bare_id(title : String) -> Bool {
  let t = title.trim(chars=" ").trim_start(chars="#!").to_owned()
  t == "" || t.iter().all(c => c >= '0' && c <= '9')
}

///|
/// The line a closed ticket gets in its map: its title wrapping its link,
/// then the gist. Refused `invalid` for a title that is a bare id
/// ("Refer by name") or an empty gist.
pub fn map_line(
  title : String,
  link : String,
  gist : String,
) -> String raise Refuse {
  if map_bare_id(title) {
    refuse(
      Invalid,
      "the ticket's title is `\{title}`, a bare id: the map refers to a ticket by its name",
      "give the ticket's title as `--title` (or leave it out to read it from the ticket)",
    )
  }
  if gist.trim(chars=" \n") == "" {
    refuse(
      Usage,
      "`map record` takes `--gist <one line>`",
      "give the one-line gist of the answer",
    )
  }
  "- [\{title.trim(chars=" ")}](\{link}): \{gist.trim(chars=" \n")}"
}

///|
/// Whether the `## <heading>` section of `body` holds a line linking
/// `link`.
fn map_lists(lines : Array[String], heading : String, link : String) -> Bool {
  match triage_section(lines, heading) {
    Some((start, end)) =>
      lines[start:end].iter().any(l => l.contains("](\{link})"))
    None => false
  }
}

///|
/// `body` with `line` under `## Decisions so far`. Refused `conflict` when
/// the ticket is listed under `## Out of scope`: a scope boundary is not a
/// step on the route.
pub fn map_decide(
  body : String,
  link : String,
  line : String,
) -> String raise Refuse {
  let lines = text_lines(body)
  map_has_section(lines, "Decisions so far")
  if map_lists(lines, "Out of scope", link) {
    refuse(
      Conflict,
      "the ticket `\{link}` is listed under `## Out of scope`: it stays out of Decisions so far, which records the route walked",
      "leave it out of scope, or take it off `## Out of scope` first if the destination was redrawn",
    )
  }
  if map_lists(lines, "Decisions so far", link) {
    return body
  }
  triage_append(lines, "Decisions so far", line)
}

///|
/// `body` with `line` (the gist and why) under `## Out of scope`. Refused
/// `conflict` when the ticket is already a decision.
pub fn map_rule_out(
  body : String,
  link : String,
  line : String,
) -> String raise Refuse {
  let lines = text_lines(body)
  map_has_section(lines, "Out of scope")
  if map_lists(lines, "Decisions so far", link) {
    refuse(
      Conflict,
      "the ticket `\{link}` is listed under `## Decisions so far`: it was resolved on the route",
      "rule out a ticket that sits past the destination, not one already decided",
    )
  }
  if map_lists(lines, "Out of scope", link) {
    return body
  }
  triage_append(lines, "Out of scope", line)
}

///|
/// `body` without the line of `## Not yet specified` that is `patch` (its
/// `- ` aside). Refused `no_such_id` when the section has no such line.
pub fn map_clear(body : String, patch : String) -> String raise Refuse {
  let lines = text_lines(body)
  let want = patch.trim(chars=" ").trim_start(chars="-* ").to_owned()
  guard triage_section(lines, "Not yet specified") is Some((start, end)) else {
    map_has_section(lines, "Not yet specified")
    return body
  }
  let hit = lines[start:end]
    .iter()
    .collect()
    .search_by(l => {
      want != "" && l.trim(chars=" ").trim_start(chars="-* ").to_owned() == want
    })
  guard hit is Some(i) else {
    refuse(
      NoSuchId,
      "`## Not yet specified` has no line `\{want}`",
      "give `--clear` the patch's line as the map writes it",
    )
  }
  let out = lines.copy()
  out.remove(start + i) |> ignore
  out.join("\n").trim_end(chars="\n").to_owned() + "\n"
}

///|
/// Refused `invalid` when `lines` lack the `## <heading>` section of a map
/// body.
fn map_has_section(
  lines : Array[String],
  heading : String,
) -> Unit raise Refuse {
  if triage_section(lines, heading) is None {
    refuse(
      Invalid,
      "the map has no `## \{heading}` section",
      "make the map with `map create`, which writes the five sections of \"The map body\"",
    )
  }
}

///|
/// A local ticket file resolved: its `Status:` line set to `resolved`
/// (added under its H1 when it has none) and, when `answer` is given, the
/// answer appended under `## Answer`.
pub fn map_resolve_ticket(text : String, answer : String) -> String {
  let lines = text_lines(text)
  let out = triage_set_line(lines, "Status", "resolved")
  let body = out.join("\n").trim_end(chars="\n").to_owned()
  let a = answer.trim(chars=" \n").to_owned()
  if a == "" {
    body + "\n"
  } else {
    body + "\n\n## Answer\n\n" + a + "\n"
  }
}

///|
/// `lines` with the `<key>:` line near the top set to `value`, or added
/// after the H1 (else first) when there is none.
pub fn triage_set_line(
  lines : Array[String],
  key : String,
  value : String,
) -> Array[String] {
  let out = lines.copy()
  let prefix = key + ":"
  for i, line in out {
    if line.has_prefix("## ") {
      break
    }
    if line.has_prefix(prefix) {
      out[i] = "\{prefix} \{value}"
      return out
    }
  }
  let set = "\{prefix} \{value}"
  match out.search_by(l => l.has_prefix("# ")) {
    Some(i) => {
      let mut at = i + 1
      while at < out.length() && out[at].trim(chars=" ") == "" {
        at = at + 1
      }
      if at < out.length() && triage_is_key_line(out[at]) {
        // After the other `Key:` lines.
        while at < out.length() && triage_is_key_line(out[at]) {
          at = at + 1
        }
        out.insert(at, set)
      } else {
        out.insert(i + 1, "")
        out.insert(i + 2, set)
        if i + 3 < out.length() && out[i + 3].trim(chars=" ") != "" {
          out.insert(i + 3, "")
        }
      }
    }
    None => out.insert(0, set)
  }
  out
}

///|
/// The value of the `<key>:` line near the top of `text`; empty when there
/// is none.
pub fn triage_line(text : String, key : String) -> String {
  let prefix = key + ":"
  for line in text_lines(text) {
    if line.has_prefix("## ") {
      break
    }
    if line.has_prefix(prefix) {
      return line[prefix.length():].trim(chars=" ").to_owned()
    }
  }
  ""
}

///|
/// Whether `line` is a `Key: value` line: a word of letters, `-` or
/// spaces, then `: `.
fn triage_is_key_line(line : String) -> Bool {
  match line.find(": ") {
    Some(i) if i > 0 =>
      line[:i]
      .iter()
      .all(c => {
        (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '-' || c == ' '
      })
    _ => false
  }
}
