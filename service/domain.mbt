///|
/// One context of a repository: its name, its glossary's path and whether
/// that file is there.
priv struct Context {
  name : String
  glossary : String
  what : String
  exists : Bool
}

///|
/// The repository's contexts, as domain.md reads them: those
/// `GLOSSARY-MAP.md` lists, else the root `GLOSSARY.md` alone, else none.
async fn contexts(dir : String) -> (String, Array[Context]) {
  match read_maybe(join(dir, "GLOSSARY-MAP.md")) {
    Some(map) => {
      let out = []
      for c in @core.map_contexts(map) {
        out.push({
          name: c.0,
          glossary: c.1,
          what: c.2,
          exists: @fs.exists(join(dir, c.1)),
        })
      }
      ("multi", out)
    }
    None =>
      match read_maybe(join(dir, "GLOSSARY.md")) {
        Some(text) =>
          (
            "single",
            [
              {
                name: @core.h1(text),
                glossary: "GLOSSARY.md",
                what: "",
                exists: true,
              },
            ],
          )
        None => ("none", [])
      }
  }
}

///|
/// The ADR directories of the repository: `docs/adr/` and each
/// `src/<context>/docs/adr/`.
async fn adr_dirs(dir : String) -> Array[String] {
  let out = []
  if is_dir(join(dir, "docs/adr")) {
    out.push("docs/adr")
  }
  for name in names(join(dir, "src")) {
    let d = "src/\{name}/docs/adr"
    if is_dir(join(dir, d)) {
      out.push(d)
    }
  }
  out
}

///|
async fn domain(op : @core.Op) -> Json {
  let dir = op.value("dir")
  match (op.command, op.verb) {
    ("context", _) => context_find(dir, op.value("area"))
    ("vocab", _) => vocab_check(op, dir)
    ("glossary", "add") => glossary_add(op, dir)
    ("glossary", _) => glossary_check(op, dir)
    ("record", "new") => record_new(op, dir)
    (_, _) => record_supersede(op, dir)
  }
}

///|
/// `context find`: the glossaries and ADRs to read before exploring.
async fn context_find(dir : String, area : String) -> Json {
  let (layout, found) = contexts(dir)
  let adrs = []
  for d in adr_dirs(dir) {
    for name in names(join(dir, d)) {
      if @core.record_number(name) is Some(_) && name.has_suffix(".md") {
        let title = match read_maybe(join(dir, d + "/" + name)) {
          Some(text) => @core.h1(text)
          None => ""
        }
        adrs.push(
          Json::object({
            "path": Json::string(d + "/" + name),
            "title": Json::string(title),
          }),
        )
      }
    }
  }
  let object : Map[String, Json] = {
    "layout": Json::string(layout),
    "contexts": Json::array(
      found.map(c => {
        "name": Json::string(c.name),
        "glossary": Json::string(c.glossary),
        "what": Json::string(c.what),
        "exists": Json::boolean(c.exists),
      }),
    ),
    "adrs": Json::array(adrs),
  }
  if layout == "none" {
    object["next"] = Json::string(
      "No glossary: proceed silently, and create one lazily when a term is resolved (`glossary add`).",
    )
  }
  if area != "" {
    let a = area.trim(chars="./").to_owned()
    let relevant = []
    for c in found {
      let parent = match c.glossary.rev_find("/") {
        Some(i) => c.glossary[:i].to_owned()
        None => ""
      }
      if parent != "" && (a.has_prefix(parent) || parent.contains(a)) {
        relevant.push(c.glossary)
      }
    }
    for d in adr_dirs(dir) {
      let owner = d
        .strip_suffix("/docs/adr")
        .map(s => s.to_owned())
        .unwrap_or("")
      if owner != "" &&
        owner != "docs/adr" &&
        (a.has_prefix(owner) || owner.contains(a)) {
        relevant.push(d)
      }
    }
    for c in found {
      if !relevant.contains(c.glossary) {
        relevant.push(c.glossary)
      }
    }
    if adr_dirs(dir).contains("docs/adr") {
      relevant.push("docs/adr")
    }
    object["area"] = Json::string(area)
    object["relevant"] = @core.json_texts(relevant)
  }
  Json::object(object)
}

///|
/// The terms of every glossary the repository has.
async fn repo_terms(dir : String) -> Array[@core.Term] {
  let out = []
  for c in contexts(dir).1 {
    match read_maybe(join(dir, c.glossary)) {
      Some(text) => out.append(@core.glossary_terms(text))
      None => ()
    }
  }
  out
}

///|
/// `vocab check`: the banned synonyms and miscased terms of a text.
async fn vocab_check(op : @core.Op, dir : String) -> Json {
  let text = match op.value("text") {
    "" => read_need(op.value("file"))
    text => text
  }
  let banned = @core.design_banned()
  for name in op.values("terms") {
    match @core.skill_banned(name) {
      Some(more) => banned.append(more)
      None =>
        @core.refuse(
          Usage,
          "no skill vocabulary `\{name}`",
          "give `--terms software-factory` or `--terms codebase-design`",
        )
    }
  }
  let terms = repo_terms(dir)
  for t in terms {
    for w in t.avoid {
      banned.push({ word: w, canonical: t.term, source: "GLOSSARY.md", })
    }
  }
  let hits = @core.vocab_hits(text, banned, terms.map(t => t.term))
  @core.report(
    {
      "hits": Json::array(hits),
      "banned": Json::number(banned.length().to_double()),
    },
    if hits.is_empty() {
      []
    } else {
      [
        {
          code: Found,
          message: "\{hits.length()} word(s) the vocabulary avoids or miscases",
          fix: "the hits are advisory: say the canonical term where the hit means it, and leave the rest",
        },
      ]
    },
  )
}

///|
/// The glossary file a term goes in: the context's under a map, else the
/// root's.
async fn glossary_path(dir : String, context : String) -> String {
  let (layout, found) = contexts(dir)
  if layout != "multi" {
    return join(dir, "GLOSSARY.md")
  }
  if context == "" {
    @core.refuse(
      Usage,
      "the repository has several contexts (`GLOSSARY-MAP.md`), and `--context` names none",
      "give `--context` one of \{found.map(c => "`" + c.name + "`").join(", ")}; ask the person when unclear",
    )
  }
  match found.search_by(c => c.name.to_lower() == context.to_lower()) {
    Some(i) => join(dir, found[i].glossary)
    None =>
      @core.refuse(
        NoSuchId,
        "`GLOSSARY-MAP.md` lists no context `\{context}`",
        "give one of \{found.map(c => "`" + c.name + "`").join(", ")}",
      )
  }
}

///|
/// `glossary add`: a term upserted into the right glossary.
async fn glossary_add(op : @core.Op, dir : String) -> Json {
  let term = op.need("term", "term")
  let definition = op.need("definition", "one or two sentences")
  let avoid = match op.value("avoid") {
    "" => []
    list => @core.avoid_words(list)
  }
  let path = glossary_path(dir, op.value("context"))
  let before = read_maybe(path)
  let base = match before {
    Some(text) => text
    None => {
      let name = match op.value("context") {
        "" => op.value("title")
        c => c
      }
      let description = op.value("description")
      if name == "" || description == "" {
        @core.refuse(
          Usage,
          "`\{path}` is not there yet: creating it takes `--title` (the context's name) and `--description` (one or two sentences of what it is)",
          "give both, and it is created with `## Language`",
        )
      }
      @core.glossary_new(name, description)
    }
  }
  let after = @core.glossary_upsert(base, term, definition, avoid)
  let changes = match @core.change_to(path, before, after) {
    Some(c) => [c]
    None => []
  }
  wrote(changes, op.flag("write"))
}

///|
/// `glossary check`: every glossary held to GLOSSARY-FORMAT.md.
async fn glossary_check(op : @core.Op, dir : String) -> Json {
  let files = match op.value("file") {
    "" => contexts(dir).1.filter(c => c.exists).map(c => join(dir, c.glossary))
    file => [file]
  }
  let faults = []
  let checked = []
  for f in files {
    for message in @core.glossary_faults(read_need(f)) {
      faults.push("\{f}: \{message}")
    }
    checked.push(f)
  }
  match read_maybe(join(dir, "GLOSSARY-MAP.md")) {
    Some(map) =>
      for c in @core.map_contexts(map) {
        if !@fs.exists(join(dir, c.1)) {
          faults.push(
            "GLOSSARY-MAP.md: the link of `\{c.0}`, `\{c.1}`, resolves to no file",
          )
        }
      }
    None => ()
  }
  @core.report(
    { "checked": @core.json_texts(checked) },
    faults.map(m => @core.Fault::{
      code: Found,
      message: m,
      fix: "write it as GLOSSARY-FORMAT.md shows (`mattpocock-cli help domain-modeling/GLOSSARY-FORMAT.md`)",
    }),
  )
}

///|
/// The directory a record of `kind` goes in by default.
fn record_dir(kind : String) -> String {
  match kind {
    "adr" => "docs/adr"
    "learning" => "learning-records"
    _ => "lessons"
  }
}

///|
/// `record new`: the next numbered ADR, learning record or lesson.
async fn record_new(op : @core.Op, dir : String) -> Json {
  let kind = op.choice("kind", ["adr", "learning", "lesson"])
  let slug = op.need("slug", "dash-case slug")
  let target = join(
    dir,
    match op.value("in") {
      "" => record_dir(kind)
      d => d
    },
  )
  let body = read_need(
    match op.value("body") {
      "" => "-"
      b => b
    },
  )
  let (name, text) = @core.record_file(
    kind,
    names(target),
    slug,
    op.value("title"),
    body,
  )
  let path = target + "/" + name
  wrote([@core.FileChange::Create(path~, text~)], op.flag("write"), extra={
    "path": Json::string(absolute_path(path)),
    "number": Json::string(name[:4].to_owned()),
  })
}

///|
/// `record supersede`: an old learning record marked superseded by a new.
async fn record_supersede(op : @core.Op, dir : String) -> Json {
  let target = join(
    dir,
    match op.value("in") {
      "" => "learning-records"
      d => d
    },
  )
  let old = op.need("old", "NNNN")
  let by = op.need("by", "NNNN")
  let all = names(target)
  let pick = fn(number : String) -> String? {
    let n = @core.record_number(number.pad_start(4, '0') + "-")
    match
      all.search_by(name => {
        n is Some(_) && @core.record_number(name) == n && name.has_suffix(".md")
      }) {
      Some(i) => Some(all[i])
      None => None
    }
  }
  guard pick(old) is Some(old_name) else {
    @core.refuse(
      NoSuchId,
      "no learning record `\{old}` in `\{target}`",
      "give `--old` the number of a record there",
    )
  }
  guard pick(by) is Some(_) else {
    @core.refuse(
      NoSuchId,
      "no learning record `\{by}` in `\{target}` to supersede it",
      "write the new record first (`record new --kind learning`), then supersede the old by its number",
    )
  }
  let path = target + "/" + old_name
  let before = read_need(path)
  let number = by.pad_start(4, '0')
  let changes = match
    @core.change_to(path, Some(before), @core.supersede(before, number)) {
    Some(c) => [c]
    None => []
  }
  wrote(changes, op.flag("write"))
}
