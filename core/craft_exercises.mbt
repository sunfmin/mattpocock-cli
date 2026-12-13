///|
/// The skill scaffold-exercises' SKILL.md, under `skills/`.
let exercises_skill : String = "misc/scaffold-exercises/SKILL.md"

///|
/// `n` as two digits.
fn exercises_pad(n : Int32) -> String {
  if n < 10 {
    "0\{n}"
  } else {
    n.to_string()
  }
}

///|
/// The number a `XX-` section or `XX.YY-` exercise directory starts with:
/// `(XX, YY)`, `YY` 0 for a section; `None` when it does not.
pub fn exercises_number(name : String) -> (Int32, Int32)? {
  let cs = name.to_array()
  let digit = fn(i : Int32) { i < cs.length() && cs[i] >= '0' && cs[i] <= '9' }
  let value = fn(i : Int32) {
    (cs[i].to_int() - '0'.to_int()) * 10 + (cs[i + 1].to_int() - '0'.to_int())
  }
  guard digit(0) && digit(1) else { return None }
  if cs.length() > 2 && cs[2] == '-' {
    return Some((value(0), 0))
  }
  if cs.length() > 5 && cs[2] == '.' && digit(3) && digit(4) && cs[5] == '-' {
    return Some((value(0), value(3)))
  }
  None
}

///|
/// Whether `name` is a variant folder the lint accepts: `problem`,
/// `solution`, `explainer` or `explainer.N`.
fn exercises_variant(name : String) -> Bool {
  if name == "problem" || name == "solution" || name == "explainer" {
    return true
  }
  guard name.strip_prefix("explainer.") is Some(n) && n.length() > 0 else {
    return false
  }
  n.iter().all(c => c >= '0' && c <= '9')
}

///|
/// `name` in dash-case read as a title: its words, the first capitalised.
fn exercises_title(name : String) -> String {
  let words = name.split("-").map(w => w.to_owned()).collect()
  match words {
    [first, ..] if first.length() > 0 => {
      words[0] = first[:1].to_owned().to_upper() + first[1:].to_owned()
      words.join(" ")
    }
    _ => name
  }
}

///|
fn exercises_fault(code : Refusal, message : String, fix : String) -> Fault {
  { code, message, fix, }
}

///|
/// The stub readmes a plan asks for, each path under the project and its
/// text, checked against `existing`: each section directory on disk and
/// its exercise directories. Refused, with every fault: a name not in
/// dash-case, a number out of sequence, a variant the lint refuses
/// (`.gitkeep` and `speaker-notes.md` among them), a number on disk under
/// another name.
pub fn exercises_scaffold(
  plan : Json,
  existing : Array[(String, Array[String])],
) -> Array[(String, String)] raise Refuse {
  let faults = []
  let out = []
  let bad = fn(message : String) {
    faults.push(
      exercises_fault(
        BadInput,
        message,
        "write the plan as `--help` shows: `{\"sections\": [{\"number\", \"name\", \"exercises\": [{\"number\", \"name\", \"variants\"}]}]}`",
      ),
    )
  }
  guard plan is Object(root) && root.get("sections") is Some(Array(sections)) else {
    bad("the plan has no `sections` list")
    raise Refuse(FixedArray::from_array(faults))
  }
  let mut last_section = 0
  for section in sections {
    guard section is Object(s) &&
      s.get("number") is Some(Number(sn, ..)) &&
      s.get("name") is Some(String(sname)) &&
      s.get("exercises") is Some(Array(exercises)) else {
      bad("a section lacks its `number`, `name` or `exercises`")
      continue
    }
    let sn = sn.to_int()
    if !is_kebab(sname) {
      faults.push(
        exercises_fault(
          Invalid,
          "section `\{sname}` is not dash-case",
          "name it in lowercase words joined by hyphens, such as `memory-skill-building`",
        ),
      )
    }
    if sn < 1 || sn > 99 || (last_section != 0 && sn != last_section + 1) {
      faults.push(
        exercises_fault(
          Invalid,
          "section \{sn} is out of sequence\{if last_section == 0 { "" } else { " after \{last_section}" }}",
          "number sections 1 to 99, each one more than the last",
        ),
      )
    }
    last_section = sn
    let section_dir = "\{exercises_pad(sn)}-\{sname}"
    let on_disk = existing.filter(e => exercises_number(e.0) == Some((sn, 0)))
    for e in on_disk {
      if e.0 != section_dir {
        faults.push(
          exercises_fault(
            Conflict,
            "section \{exercises_pad(sn)} is `\{e.0}` already, not `\{section_dir}`",
            "give the section its name on disk, or another number",
          ),
        )
      }
    }
    let disk_exercises = match on_disk {
      [e, ..] => e.1
      _ => []
    }
    let mut last = 0
    for i, exercise in exercises {
      guard exercise is Object(x) &&
        x.get("number") is Some(Number(xn, ..)) &&
        x.get("name") is Some(String(xname)) else {
        bad("an exercise of section \{sn} lacks its `number` or `name`")
        continue
      }
      let xn = xn.to_int()
      if !is_kebab(xname) {
        faults.push(
          exercises_fault(
            Invalid,
            "exercise `\{xname}` is not dash-case",
            "name it in lowercase words joined by hyphens, such as `short-term-memory`",
          ),
        )
      }
      let first_free = disk_exercises.fold(init=1, (m, d) => {
        match exercises_number(d) {
          Some((_, n)) if n >= m => n + 1
          _ => m
        }
      })
      let in_order = if i == 0 {
        xn >= 1 && xn <= first_free
      } else {
        xn == last + 1
      }
      if !in_order || xn > 99 {
        faults.push(
          exercises_fault(
            Invalid,
            "exercise \{exercises_pad(sn)}.\{exercises_pad(xn)} is out of sequence",
            "number a section's exercises one more than the last, from 1 or after those on disk (next free: \{first_free})",
          ),
        )
      }
      last = xn
      let dir_name = "\{exercises_pad(sn)}.\{exercises_pad(xn)}-\{xname}"
      for d in disk_exercises {
        if exercises_number(d) == Some((sn, xn)) && d != dir_name {
          faults.push(
            exercises_fault(
              Conflict,
              "exercise \{exercises_pad(sn)}.\{exercises_pad(xn)} is `\{d}` already",
              "renumber with `exercises renumber`, or give the plan another number",
            ),
          )
        }
      }
      let variants = match x.get("variants") {
        None => ["explainer"]
        Some(Array(vs)) =>
          vs.map(v => {
            match v {
              String(v) => v
              _ => ""
            }
          })
        Some(_) => {
          bad("the `variants` of `\{xname}` is not a list")
          []
        }
      }
      if variants.is_empty() {
        faults.push(
          exercises_fault(
            Invalid,
            "exercise `\{xname}` has no variant",
            "give at least one of `problem`, `solution`, `explainer`, or leave `variants` out for `explainer`",
          ),
        )
      }
      let title = match x.get("title") {
        Some(String(t)) if t != "" => t
        _ => exercises_title(xname)
      }
      let description = match x.get("description") {
        Some(String(d)) if d != "" => d
        _ => "Description here"
      }
      for v in variants {
        if v == ".gitkeep" || v == "speaker-notes.md" {
          faults.push(
            exercises_fault(
              Invalid,
              "`\{v}` in `\{xname}`: the lint refuses `.gitkeep` and `speaker-notes.md` files",
              "leave it out: a stub readme keeps a folder",
            ),
          )
        } else if !exercises_variant(v) {
          faults.push(
            exercises_fault(
              Invalid,
              "`\{v}` in `\{xname}` is no variant",
              "give `problem`, `solution`, `explainer` or `explainer.N`",
            ),
          )
        } else {
          out.push(
            (
              "exercises/\{section_dir}/\{dir_name}/\{v}/readme.md",
              "# \{title}\n\n\{description}\n",
            ),
          )
        }
      }
    }
  }
  if !faults.is_empty() {
    raise Refuse(FixedArray::from_array(faults))
  }
  out
}

///|
/// What the lint output says, by rule: each rule of the skill's "Lint
/// rules summary" whose words a line names, its text and the lines; lines
/// that name none under `other`.
pub fn exercises_lint_summary(
  output : String,
) -> Array[(String, Array[String])] {
  // A word a lint line names, and a word of the rule's own bullet.
  let keys = [
    ("pnpm run exercise", "pnpm run exercise"),
    (".gitkeep", ".gitkeep"),
    ("speaker-notes", "speaker-notes.md"),
    ("link", "broken links"),
    ("main.ts", "main.ts"),
    ("readme", "non-empty"),
    ("at least one", "At least one"),
    ("explainer.1", "At least one"),
    ("subfolder", "Each exercise has subfolders"),
  ]
  let bullets = []
  let mut inside = false
  for line in text_lines(pinned(exercises_skill)) {
    if line.has_prefix("## ") {
      inside = line == "## Lint rules summary"
    } else if inside && line.has_prefix("- ") {
      bullets.push(line[2:].to_owned())
    }
  }
  let out : Array[(String, Array[String])] = []
  let add = fn(rule : String, line : String) {
    match out.search_by(r => r.0 == rule) {
      Some(i) => out[i].1.push(line)
      None => out.push((rule, [line]))
    }
  }
  for line in text_lines(output) {
    let t = line.trim(chars=" \t").to_owned()
    if t == "" {
      continue
    }
    let lower = t.to_lower()
    let rule = match keys.search_by(k => lower.contains(k.0.to_lower())) {
      Some(i) =>
        match bullets.search_by(b => b.contains(keys[i].1)) {
          Some(j) => bullets[j]
          None => "other"
        }
      None => "other"
    }
    add(rule, t)
  }
  out
}

///|
/// The `git mv`s, in order, that move exercise `from` (`XX.YY`, or its
/// directory) to the number `to` (`XX.YY`) under `exercises/`, given each
/// section directory and its exercises; with `shift`, the siblings at and
/// after `to` move up one first. Paths are under the project.
pub fn exercises_renumber(
  sections : Array[(String, Array[String])],
  from : String,
  to : String,
  shift : Bool,
) -> Array[(String, String)] raise Refuse {
  let number = fn(text : String) -> (Int32, Int32) raise Refuse {
    let base = match text.trim_end(chars="/").rev_find("/") {
      Some(i) => text.trim_end(chars="/")[i + 1:].to_owned()
      None => text.trim_end(chars="/").to_owned()
    }
    match exercises_number(base + "-") {
      Some((a, b)) if b > 0 => (a, b)
      _ =>
        match exercises_number(base) {
          Some((a, b)) if b > 0 => (a, b)
          _ =>
            refuse(
              Usage,
              "`\{text}` is no exercise number `XX.YY`",
              "give `--from` and `--to` as `XX.YY`, such as `01.04`",
            )
        }
    }
  }
  let (fs, fx) = number(from)
  let (ts, tx) = number(to)
  let section = fn(n : Int32) -> (String, Array[String]) raise Refuse {
    match sections.search_by(s => exercises_number(s.0) == Some((n, 0))) {
      Some(i) => sections[i]
      None =>
        refuse(
          NoSuchId,
          "no section \{exercises_pad(n)} under `exercises/`",
          "give a section that exists; `exercises scaffold` makes one",
        )
    }
  }
  let (sdir, sxs) = section(fs)
  let source = match sxs.search_by(x => exercises_number(x) == Some((fs, fx))) {
    Some(i) => sxs[i]
    None =>
      refuse(
        NoSuchId,
        "no exercise \{exercises_pad(fs)}.\{exercises_pad(fx)} in `\{sdir}`",
        "give one of \{sxs.map(x => "`" + x + "`").join(", ")}",
      )
  }
  if (fs, fx) == (ts, tx) {
    refuse(
      Invalid,
      "`\{source}` is numbered \{to} already",
      "give `--to` another number",
    )
  }
  let (tdir, txs) = section(ts)
  let rest = source[6:].to_owned()
  let path = fn(dir : String, name : String) { "exercises/\{dir}/\{name}" }
  let target = "\{exercises_pad(ts)}.\{exercises_pad(tx)}-\{rest}"
  let held = fn(n : Int32) {
    txs.filter(x => x != source && exercises_number(x) == Some((ts, n)))
  }
  if held(tx).is_empty() {
    return [(path(sdir, source), path(tdir, target))]
  }
  if !shift {
    refuse(
      Conflict,
      "\{to} is `\{held(tx)[0]}` already",
      "give `--shift` to move it and the siblings after it up one, or another `--to`",
    )
  }
  let earlier = fs == ts && fx > tx
  let shifted = txs.filter(x => {
    x != source &&
    exercises_number(x) is Some((_, n)) &&
    n >= tx &&
    (!earlier || n < fx)
  })
  // Highest first, by number: a string compares its length first.
  shifted.sort_by_key(x => -exercises_number(x).map(p => p.1).unwrap_or(0))
  let moves = []
  let temp = ".renumber-\{rest}"
  if earlier {
    moves.push((path(sdir, source), path(sdir, temp)))
  }
  for x in shifted {
    guard exercises_number(x) is Some((_, n)) else { continue }
    if n + 1 > 99 {
      refuse(
        Invalid,
        "shifting `\{x}` would take it past 99",
        "renumber the section by hand",
      )
    }
    let name = "\{exercises_pad(ts)}.\{exercises_pad(n + 1)}-\{x[6:]}"
    moves.push((path(tdir, x), path(tdir, name)))
  }
  if earlier {
    moves.push((path(sdir, temp), path(tdir, target)))
  } else {
    moves.push((path(sdir, source), path(tdir, target)))
  }
  moves
}
