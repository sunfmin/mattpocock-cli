///|
/// The skill software-factory's SKILL.md, under `skills/`.
let factory_skill : String = "in-progress/software-factory/SKILL.md"

///|
/// The slots of a factory: the services of the skill's "Fill every slot"
/// table, in its order.
pub fn factory_slots() -> Array[String] {
  let out = []
  for line in text_lines(pinned(factory_skill)) {
    guard line.has_prefix("| ") else { continue }
    let cell = line[2:]
      .to_owned()
      .split("|")
      .next()
      .map(s => s.trim(chars=" ").to_owned())
      .unwrap_or("")
    if cell != "" && cell != "Service" && !cell.has_prefix("-") {
      out.push(cell)
    }
  }
  out
}

///|
/// The five questions every task answers, and the one every ticket source
/// answers, as "Question every task" writes them.
pub fn factory_questions() -> (Array[String], String) {
  let tasks = []
  let mut source = ""
  let mut inside = false
  for line in text_lines(pinned(factory_skill)) {
    if line == "For each task, answer:" {
      inside = true
      continue
    }
    if line.has_prefix("For each ticket source, answer: ") {
      source = line[32:].to_owned()
      inside = false
      continue
    }
    let cs = line.to_array()
    if inside && cs.length() > 3 && cs[0] >= '1' && cs[0] <= '9' && cs[1] == '.' {
      tasks.push(line[3:].to_owned())
    }
  }
  (tasks, source)
}

///|
fn factory_texts(json : Json?) -> Array[String] {
  match json {
    Some(String(s)) =>
      s
      .split(",")
      .map(p => p.trim(chars=" ").to_owned())
      .filter(p => p != "")
      .collect()
    Some(Array(items)) =>
      items.filter_map(i => {
        match i {
          String(s) if s.trim(chars=" ") != "" =>
            Some(s.trim(chars=" ").to_owned())
          _ => None
        }
      })
    _ => []
  }
}

///|
/// The gaps of a factory design: each slot that names no product (`none`
/// allowed for the observability platform alone), each name that is no
/// slot, each task without an answer to each of the five questions, and
/// each ticket source without an answer to the duplicate question.
pub fn factory_gaps(design : Json) -> Array[String] raise Refuse {
  guard design is Object(root) else {
    refuse(
      BadInput,
      "the design is not a JSON object",
      "write it as `--help` shows: `{\"slots\", \"tasks\", \"sources\"}`",
    )
  }
  let slots = factory_slots()
  let (questions, duplicate) = factory_questions()
  let gaps = []
  let given = match root.get("slots") {
    Some(Object(m)) => m
    _ => Map([])
  }
  let key = fn(name : String) { name.to_lower() }
  for name, _ in given {
    if !slots.iter().any(s => key(s) == key(name)) {
      gaps.push(
        "`\{name}` is no slot: the slots are \{slots.map(s => "`" + s + "`").join(", ")}",
      )
    }
  }
  let mut sources = []
  for slot in slots {
    let value = given
      .iter()
      .find_first(p => key(p.0) == key(slot))
      .map(p => p.1)
    let products = factory_texts(value)
    let optional = key(slot) == "observability platform"
    if products.is_empty() {
      gaps.push(
        if optional {
          "slot `\{slot}` names no product: name one, or a deliberate `none`"
        } else {
          "slot `\{slot}` names no product"
        },
      )
    } else if !optional &&
      products
      .iter()
      .any(p => {
        key(p) == "none" ||
        key(p).has_prefix("none:") ||
        key(p).has_prefix("none ")
      }) {
      gaps.push(
        "slot `\{slot}` is `none`: only the observability platform may be none",
      )
    }
    if key(slot) == "ticket source" {
      sources = products
    }
  }
  match root.get("tasks") {
    Some(Array(tasks)) if !tasks.is_empty() =>
      for i, task in tasks {
        let (name, answers) = match task {
          Object(t) =>
            (
              match t.get("name") {
                Some(String(n)) if n != "" => n
                _ => "task \{i + 1}"
              },
              match t.get("answers") {
                Some(Array(a)) => a
                _ => []
              },
            )
          _ => ("task \{i + 1}", [])
        }
        for q, question in questions {
          let answered = q < answers.length() &&
            answers[q] is String(a) &&
            a.trim(chars=" ") != ""
          if !answered {
            gaps.push("task `\{name}` does not answer \"\{question}\"")
          }
        }
      }
    _ => gaps.push("the design names no task: what does the factory perform?")
  }
  let answers = match root.get("sources") {
    Some(Object(m)) => m
    _ => Map([])
  }
  for s in sources {
    let answered = answers
      .iter()
      .any(p => {
        key(p.0) == key(s) && p.1 is String(a) && a.trim(chars=" ") != ""
      })
    if !answered {
      gaps.push("ticket source `\{s}` does not answer \"\{duplicate}\"")
    }
  }
  gaps
}

///|
/// A skill's frontmatter, as the checks read it: its name, whether it
/// sets `disable-model-invocation: true`, its description, the source
/// lines that description spans, and each line YAML does not parse, as
/// `frontmatter line <n> …` (rolesmith refuses such a skill).
#derive(Eq, Debug)
pub(all) struct SkillFront {
  name : String
  user_only : Bool
  description : String
  lines : Int32
  unparsed : Array[String]
}

///|
/// Why YAML refuses `v`, the plain (unquoted) scalar of a line, if it does:
/// a `: ` (or a closing `:`) reads as a second mapping, and `@` and `` ` ``
/// are reserved to start one.
fn plain_refusal(v : String) -> String? {
  let v = match v.find(" #") {
    Some(c) => v[:c].to_owned()
    None => v
  }
  if v.contains(": ") || v.has_suffix(":") {
    Some("a plain value holding `: `, which YAML reads as a second mapping")
  } else if v.has_prefix("@") || v.has_prefix("`") {
    Some("a plain value starting with a reserved `\{v[:1]}`")
  } else {
    None
  }
}

///|
/// The frontmatter of a SKILL.md; `None` when it opens with none.
pub fn skill_front(text : String) -> SkillFront? {
  let lines = text_lines(text)
  guard lines is [first, ..] && first.trim_end(chars=" \r") == "---" else {
    return None
  }
  guard lines[1:].to_owned().search_by(l => l.trim_end(chars=" \r") == "---")
    is Some(end) else {
    return None
  }
  let body = lines[1:end + 1].to_owned()
  let values : Map[String, (String, Int32)] = Map([])
  let unparsed = []
  let refuse = fn(i : Int32, why : String) {
    // Line 1 of the file is the opening `---`.
    unparsed.push("frontmatter line \{i + 2}: \{why}")
  }
  let mut plain = false
  let mut i = 0
  while i < body.length() {
    let line = body[i]
    i = i + 1
    let bare = line.trim(chars=" \r")
    if bare == "" || bare.has_prefix("#") {
      continue
    }
    if line.has_prefix(" ") {
      // A plain value's continuation line is part of that value.
      if plain && plain_refusal(bare.to_owned()) is Some(why) {
        refuse(i - 1, why)
      }
      continue
    }
    guard line.find(":") is Some(c) else {
      refuse(i - 1, "`\{bare}` is no `key: value`")
      plain = false
      continue
    }
    let k = line[:c].trim(chars=" ").to_owned()
    let v = line[c + 1:].trim(chars=" \r").to_owned()
    if v == ">" || v == "|" || v == ">-" || v == "|-" || v == ">+" || v == "|+" {
      plain = false
      let parts = []
      while i < body.length() &&
            (body[i].has_prefix(" ") || body[i].trim(chars=" ") == "") {
        parts.push(body[i].trim(chars=" \r").to_owned())
        i = i + 1
      }
      let parts = parts.filter(p => p != "")
      values[k] = (
        parts.join(if v.has_prefix(">") { " " } else { "\n" }),
        parts.length(),
      )
    } else {
      let unquoted = if v.length() >= 2 &&
        (
          (v.has_prefix("\"") && v.has_suffix("\"")) ||
          (v.has_prefix("'") && v.has_suffix("'"))
        ) {
        v[1:v.length() - 1].to_owned()
      } else {
        v
      }
      plain = unquoted == v && v != ""
      if plain && plain_refusal(v) is Some(why) {
        refuse(i - 1, why)
      }
      values[k] = (unquoted, if unquoted == "" { 0 } else { 1 })
    }
  }
  let get = fn(k : String) { values.get(k).unwrap_or(("", 0)) }
  Some({
    name: get("name").0,
    user_only: get("disable-model-invocation").0 == "true",
    description: get("description").0,
    lines: get("description").1,
    unparsed,
  })
}

///|
/// How a skill's frontmatter breaks the invocation it declares, `user` or
/// `model`, as SKILL-MECHANICS.md "Invocation" sets it.
pub fn skill_faults(front : SkillFront, invocation : String) -> Array[Fault] {
  let faults : Array[Fault] = []
  let found = fn(message : String, fix : String) {
    faults.push({ code: Found, message, fix, })
  }
  for line in front.unparsed {
    found(
      "\{line}: the frontmatter is no YAML, so no installer takes the skill",
      "quote the value (\"…\"), or write it as a folded `>` block",
    )
  }
  if invocation == "user" {
    if !front.user_only {
      found(
        "a user-invoked skill lacks `disable-model-invocation: true`", "set `disable-model-invocation: true` in its frontmatter",
      )
    }
    if front.lines != 1 {
      found(
        "a user-invoked skill's description is \{front.lines} lines, not one",
        "write a one-line, human-facing summary, its trigger lists stripped",
      )
    }
  } else {
    if front.user_only {
      found(
        "a model-invoked skill sets `disable-model-invocation: true`: the agent cannot reach it",
        "remove `disable-model-invocation`, or declare it user-invoked",
      )
    }
    if front.description.trim(chars=" ") == "" {
      found(
        "a model-invoked skill has no description: nothing lets the agent fire it",
        "write a model-facing description carrying its trigger branches",
      )
    }
  }
  faults
}
