///|
/// One term of a glossary: its name, what to say in place of each word it
/// avoids, its definition and the line it starts on (from 1).
#derive(Eq, Debug)
pub(all) struct Term {
  term : String
  definition : String
  avoid : Array[String]
  line : Int32
}

///|
/// The words an `_Avoid_:` list names: each item, its parenthesis and any
/// trailing sentence dropped, kept when it is at most three words.
pub fn avoid_words(list : String) -> Array[String] {
  let head = match list.find(". ") {
    Some(i) => list[:i].to_owned()
    None => list
  }
  let out = []
  for item in head.split(",") {
    let item = item.to_owned()
    let item = match item.find("(") {
      Some(i) => item[:i].to_owned()
      None => item
    }
    let word = item.trim(chars=" .*_").to_owned()
    if word != "" && word.split(" ").count() <= 3 && !out.contains(word) {
      out.push(word)
    }
  }
  out
}

///|
/// The term a glossary line opens, `**Term**:` or `**Term** _(…)_:`, and
/// the rest of the line after its colon.
fn term_head(line : String) -> (String, String)? {
  guard line.has_prefix("**") else { return None }
  let rest = line[2:].to_owned()
  guard rest.find("**") is Some(end) && end > 0 else { return None }
  let term = rest[:end].to_owned()
  let after = rest[end + 2:].to_owned()
  guard after.find(":") is Some(colon) else { return None }
  let between = after[:colon].trim(chars=" ").to_owned()
  if between != "" && !(between.has_prefix("_(") || between.has_prefix("(")) {
    return None
  }
  Some((term, after[colon + 1:].trim(chars=" ").to_owned()))
}

///|
/// The terms of a glossary's text: each `**Term**:` line, the definition on
/// it or below it, and the `_Avoid_:` words that follow before the next
/// term or heading.
pub fn glossary_terms(text : String) -> Array[Term] {
  let terms : Array[Term] = []
  let mut fenced = false
  for i, line in text_lines(text) {
    if line.has_prefix("```") {
      fenced = !fenced
      continue
    }
    if fenced {
      continue
    }
    if line.has_prefix("#") {
      continue
    }
    match term_head(line) {
      Some((term, rest)) => {
        let (definition, avoid) = match rest.find("_Avoid_:") {
          Some(j) =>
            (
              rest[:j].trim(chars=" ").to_owned(),
              avoid_words(rest[j + 8:].to_owned()),
            )
          None => (rest, [])
        }
        terms.push({ term, definition, avoid, line: i + 1, })
      }
      None =>
        if terms.last() is Some(last) {
          match line.find("_Avoid_:") {
            Some(j) =>
              for w in avoid_words(line[j + 8:].to_owned()) {
                if !last.avoid.contains(w) {
                  last.avoid.push(w)
                }
              }
            None =>
              if last.definition == "" && line.trim(chars=" ") != "" {
                terms[terms.length() - 1] = {
                  ..last,
                  definition: line.trim(chars=" ").to_owned(),
                }
              }
          }
        }
    }
  }
  terms
}

///|
/// One banned synonym: the word, the term to say instead, and where the
/// rule comes from.
#derive(Eq, Debug)
pub(all) struct Banned {
  word : String
  canonical : String
  source : String
}

///|
/// The codebase-design vocabulary's banned synonyms: its glossary's
/// `_Avoid_` words, its rejected framings, and the report's "Never
/// substitute" line.
pub fn design_banned() -> Array[Banned] {
  let out = []
  let skill = "engineering/codebase-design/SKILL.md"
  for t in glossary_terms(pinned(skill)) {
    for w in t.avoid {
      out.push({ word: w, canonical: t.term, source: skill, })
    }
  }
  let report = "engineering/improve-codebase-architecture/HTML-REPORT.md"
  for line in text_lines(pinned(report)) {
    guard line.has_prefix("**Never substitute:**") else { continue }
    for part in line[21:].to_owned().split("·") {
      let part = part.to_owned()
      guard part.find("(for ") is Some(i) else { continue }
      let canonical = part[i + 5:].to_owned()
      let canonical = canonical
        .split(",")
        .next()
        .unwrap_or("")
        .trim(chars=" )")
        .to_owned()
      for w in avoid_words(part[:i].to_owned()) {
        if !out.iter().any(b => b.word == w) {
          out.push({ word: w, canonical, source: report, })
        }
      }
    }
  }
  out
}

///|
/// The banned synonyms of a skill's own vocabulary that `--terms` names:
/// `software-factory`.
pub fn skill_banned(name : String) -> Array[Banned]? {
  let path = match name {
    "software-factory" => "in-progress/software-factory/SKILL.md"
    "codebase-design" => "engineering/codebase-design/SKILL.md"
    _ => return None
  }
  Some(
    glossary_terms(pinned(path))
    .iter()
    .flat_map(t => {
      t.avoid
      .iter()
      .map(w => Banned::{ word: w, canonical: t.term, source: path, })
    })
    .collect(),
  )
}

///|
/// Whether `c` can be part of a word.
fn word_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '-'
}

///|
/// Each start of `word` in `line` as a whole word, bounded by characters
/// `inside` does not take, case ignored when `fold`, with the text found
/// there.
pub fn find_word(
  line : String,
  word : String,
  inside~ : (Char) -> Bool = word_char,
  fold~ : Bool = true,
) -> Array[(Int32, String)] {
  let lower = if fold { line.to_lower() } else { line }
  let w = if fold { word.to_lower() } else { word }
  let out = []
  if w == "" {
    return out
  }
  let chars = line.to_array()
  let wl = w.to_array().length()
  let lc = lower.to_array()
  let mut i = 0
  while i + wl <= lc.length() {
    let mut same = true
    for k in 0..<wl {
      if lc[i + k] != w.to_array()[k] {
        same = false
        break
      }
    }
    if same &&
      (i == 0 || !inside(lc[i - 1])) &&
      (i + wl == lc.length() || !inside(lc[i + wl])) {
      out.push((i, String::from_array(chars[i:i + wl])))
      i = i + wl
    } else {
      i = i + 1
    }
  }
  out
}

///|
/// The hits of `text` against `banned` and the casing of `terms`: each
/// `{line, word, canonical, source, kind}`, `kind` `synonym` or `casing`.
pub fn vocab_hits(
  text : String,
  banned : Array[Banned],
  terms : Array[String],
) -> Array[Json] {
  let hits = []
  let mut fenced = false
  for i, line in text_lines(text) {
    if line.has_prefix("```") {
      fenced = !fenced
      continue
    }
    if fenced {
      continue
    }
    for b in banned {
      for found in find_word(line, b.word) {
        hits.push(
          Json::object({
            "line": Json::number((i + 1).to_double()),
            "word": Json::string(found.1),
            "canonical": Json::string(b.canonical),
            "source": Json::string(b.source),
            "kind": "synonym",
          }),
        )
      }
    }
    for term in terms {
      for found in find_word(line, term) {
        let got = found.1
        if got != term && got.length() > 1 && got[1:] != term[1:] {
          hits.push(
            Json::object({
              "line": Json::number((i + 1).to_double()),
              "word": Json::string(got),
              "canonical": Json::string(term),
              "source": "GLOSSARY.md",
              "kind": "casing",
            }),
          )
        }
      }
    }
  }
  hits
}

///|
/// The number of sentences in `text`: each `.`, `!` or `?` ending it or
/// followed by a space.
pub fn sentence_count(text : String) -> Int32 {
  let chars = text.trim(chars=" \n").to_array()
  let mut n = 0
  for i, c in chars {
    if (c == '.' || c == '!' || c == '?') &&
      (i + 1 == chars.length() || chars[i + 1] == ' ') {
      n = n + 1
    }
  }
  if n == 0 && chars.length() > 0 {
    1
  } else {
    n
  }
}

///|
/// `definition` with each of `terms` that occurs in it as a whole word, not
/// yet bold, written bold.
pub fn bold_terms(definition : String, terms : Array[String]) -> String {
  let mut out = definition
  for term in terms {
    let found = find_word(out, term)
    for hit in found.rev() {
      let (at, word) = hit
      let chars = out.to_array()
      let before = String::from_array(chars[:at])
      let after = String::from_array(chars[at + word.length():])
      if !before.has_suffix("**") {
        out = before + "**" + word + "**" + after
      }
    }
  }
  out
}

///|
/// One glossary entry, as GLOSSARY-FORMAT.md writes it.
pub fn glossary_entry(
  term : String,
  definition : String,
  avoid : Array[String],
) -> String {
  let text = "**\{term}**:\n\{definition}\n"
  if avoid.is_empty() {
    text
  } else {
    text + "_Avoid_: \{avoid.join(", ")}\n"
  }
}

///|
/// `text`, a glossary, with `term` upserted under `## Language`: its entry
/// replaced in place, or added at the section's end. Refused `invalid` for
/// a definition past two sentences, `conflict` for a term already there
/// under another spelling.
pub fn glossary_upsert(
  text : String,
  term : String,
  definition : String,
  avoid : Array[String],
) -> String raise Refuse {
  if term.trim(chars=" ") == "" || term.contains("*") {
    refuse(
      Usage,
      "`--term` is empty or holds `*`",
      "give the term as it should be written",
    )
  }
  let sentences = sentence_count(definition)
  if sentences > 2 {
    refuse(
      Invalid,
      "the definition is \{sentences} sentences; GLOSSARY-FORMAT.md keeps definitions to one or two",
      "say what the term IS in one or two sentences",
    )
  }
  let terms = glossary_terms(text)
  for t in terms {
    if t.term != term && t.term.to_lower() == term.to_lower() {
      refuse(
        Conflict,
        "the glossary already defines `\{t.term}` (line \{t.line}), another spelling of `\{term}`",
        "use `--term \{t.term}`, or rename that entry first",
      )
    }
    if t.avoid.iter().any(a => a.to_lower() == term.to_lower()) {
      refuse(
        Conflict,
        "`\{term}` is an _Avoid_ word of `\{t.term}` (line \{t.line})",
        "use `\{t.term}`, or take `\{term}` out of its _Avoid_ line first",
      )
    }
  }
  let others = terms.filter(t => t.term != term).map(t => t.term)
  let entry = glossary_entry(term, bold_terms(definition, others), avoid)
  let lines = text_lines(text)
  match terms.search_by(t => t.term == term) {
    Some(i) => {
      let start = terms[i].line - 1
      let mut end = start + 1
      while end < lines.length() &&
            lines[end].trim(chars=" ") != "" &&
            !lines[end].has_prefix("#") &&
            term_head(lines[end]) is None {
        end = end + 1
      }
      let out = lines[:start].to_owned() +
        text_lines(entry) +
        lines[end:].to_owned()
      out.join("\n") + "\n"
    }
    None => {
      guard lines.search_by(l => l.trim_end(chars=" ") == "## Language")
        is Some(lang) else {
        return text.trim_end(chars="\n").to_owned() +
          "\n\n## Language\n\n" +
          entry
      }
      let mut end = lines.length()
      for j in (lang + 1)..<lines.length() {
        if lines[j].has_prefix("## ") {
          end = j
          break
        }
      }
      let mut last = end
      while last > lang + 1 && lines[last - 1].trim(chars=" ") == "" {
        last = last - 1
      }
      let head = lines[:last].to_owned()
      let tail = lines[end:].to_owned()
      let out = head + [""] + text_lines(entry)
      let out = if tail.is_empty() { out } else { out + [""] + tail }
      out.join("\n") + "\n"
    }
  }
}

///|
/// A new glossary for `context`: its H1, its description and an empty
/// `## Language`.
pub fn glossary_new(context : String, description : String) -> String {
  "# \{context}\n\n\{description}\n\n## Language\n"
}

///|
/// What is wrong with a glossary's text, as GLOSSARY-FORMAT.md sets it: each
/// a message naming its line.
pub fn glossary_faults(text : String) -> Array[String] {
  let faults = []
  let lines = text_lines(text)
  let mut fenced = false
  let h1 = []
  for i, line in lines {
    if line.has_prefix("```") {
      fenced = !fenced
    }
    if !fenced && line.has_prefix("# ") {
      h1.push(i)
    }
  }
  if h1.length() != 1 {
    faults.push(
      "it has \{h1.length()} H1 headings; a glossary has one, its context's name",
    )
  } else {
    let mut described = false
    for j in (h1[0] + 1)..<lines.length() {
      let l = lines[j].trim(chars=" ")
      if l.has_prefix("#") {
        break
      }
      if l != "" {
        described = true
        break
      }
    }
    if !described {
      faults.push(
        "no description under the H1: one or two sentences of what the context is",
      )
    }
  }
  if !lines.iter().any(l => l.trim_end(chars=" ") == "## Language") {
    faults.push("no `## Language` section")
  }
  let terms = glossary_terms(text)
  let names = terms.map(t => t.term.to_lower())
  for i, t in terms {
    if t.definition == "" || t.definition.has_prefix("_Avoid_") {
      faults.push("line \{t.line}: `\{t.term}` has no definition")
    } else if sentence_count(t.definition) > 2 {
      faults.push(
        "line \{t.line}: `\{t.term}`'s definition is \{sentence_count(t.definition)} sentences, past two",
      )
    }
    if names[:i].contains(t.term.to_lower()) {
      faults.push("line \{t.line}: `\{t.term}` is defined twice")
    }
    let mut rest = t.definition
    while rest.find("**") is Some(a) {
      let after = rest[a + 2:].to_owned()
      guard after.find("**") is Some(b) else { break }
      let ref_ = after[:b].to_owned()
      let lower = ref_.to_lower()
      if !names.contains(lower) &&
        !(lower.has_suffix("s") &&
        names.contains(lower[:lower.length() - 1].to_owned())) {
        faults.push(
          "line \{t.line}: `\{t.term}` bolds `\{ref_}`, which the glossary does not define",
        )
      }
      rest = after[b + 2:].to_owned()
    }
  }
  for i, line in lines {
    if line.contains("_Avoid_") {
      match line.find("_Avoid_") {
        Some(j) => {
          let rest = line[j + 7:].to_owned()
          if !rest.has_prefix(": ") ||
            avoid_words(rest[2:].to_owned()).is_empty() {
            faults.push(
              "line \{i + 1}: an `_Avoid_` line is `_Avoid_: word, word`",
            )
          }
        }
        None => ()
      }
    }
  }
  faults
}

///|
/// The contexts a `GLOSSARY-MAP.md` lists: each `- [Name](path): what`.
pub fn map_contexts(text : String) -> Array[(String, String, String)] {
  let out = []
  for line in text_lines(text) {
    let l = line.trim(chars=" ")
    guard l.has_prefix("- [") else { continue }
    guard l.find("](") is Some(close) else { continue }
    let name = l[3:close].to_owned()
    let rest = l[close + 2:].to_owned()
    guard rest.find(")") is Some(end) else { continue }
    let path = rest[:end].to_owned()
    let what = rest[end + 1:].trim(chars=" :").to_owned()
    out.push((name, path.trim_start(chars="./").to_owned(), what))
  }
  out
}

///|
/// The H1 of a Markdown text; empty when it has none.
pub fn h1(text : String) -> String {
  for line in text_lines(text) {
    if line.has_prefix("# ") {
      return line[2:].trim(chars=" ").to_owned()
    }
  }
  ""
}

///|
/// The number a record's file name starts with, `NNNN-`; `None` when it
/// does not.
pub fn record_number(name : String) -> Int32? {
  let chars = name.to_array()
  if chars.length() < 5 || chars[4] != '-' {
    return None
  }
  let mut n = 0
  for c in chars[:4] {
    if c < '0' || c > '9' {
      return None
    }
    n = n * 10 + (c.to_int() - '0'.to_int())
  }
  Some(n)
}

///|
/// The file a numbered record of `kind` gets in a directory holding
/// `names`: the next number, zero-padded to four digits, and its text.
pub fn record_file(
  kind : String,
  names : Array[String],
  slug : String,
  title : String,
  body : String,
) -> (String, String) raise Refuse {
  if !is_kebab(slug) {
    refuse(
      Invalid,
      "`\{slug}` is not dash-case",
      "give `--slug` in lowercase letters, digits and single `-`",
    )
  }
  let mut top = 0
  for name in names {
    if record_number(name) is Some(n) {
      if n > top {
        top = n
      }
      let stem = name[5:].to_owned()
      let stem = match stem.rev_find(".") {
        Some(i) => stem[:i].to_owned()
        None => stem
      }
      if stem == slug {
        refuse(
          Conflict,
          "`\{name}` already has the slug `\{slug}`",
          "choose another slug, or edit that record",
        )
      }
    }
  }
  let number = (top + 1).to_string().pad_start(4, '0')
  let body = body.trim_end(chars="\n").to_owned()
  match kind {
    "lesson" => ("\{number}-\{slug}.html", body + "\n")
    _ => {
      if title.trim(chars=" ") == "" {
        refuse(
          Usage,
          "a record of kind `\{kind}` takes `--title`",
          "give `--title`, the decision or what was learned",
        )
      }
      let text = if body == "" {
        "# \{title}\n"
      } else {
        "# \{title}\n\n\{body}\n"
      }
      ("\{number}-\{slug}.md", text)
    }
  }
}

///|
/// A learning record's text marked `Status: superseded by LR-<by>` in its
/// frontmatter, added when it has none.
pub fn supersede(text : String, by : String) -> String {
  let status = "Status: superseded by LR-\{by}"
  let lines = text_lines(text)
  if lines.length() > 0 && lines[0] == "---" {
    match lines[1:].to_owned().search_by(l => l == "---") {
      Some(end) => {
        let end = end + 1
        let front = lines[1:end]
          .to_owned()
          .filter(l => !l.has_prefix("Status:"))
        let out = ["---"] + front + [status] + lines[end:].to_owned()
        return out.join("\n") + "\n"
      }
      None => ()
    }
  }
  "---\n\{status}\n---\n\n" + text
}

///|
/// Whether `c` can be part of a JavaScript name.
pub fn js_name_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '$'
}
