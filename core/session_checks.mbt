///|
/// One check command a repository declares: its name, its kind (`lint`,
/// `check`, `typecheck`, `test`, `ci` or `validate`), the program and
/// arguments that run it, and the file declaring it.
#derive(Eq, Debug)
pub(all) struct Check {
  name : String
  kind : String
  program : String
  args : Array[String]
  source : String
}

///|
/// The check kinds retro's Automated checks reads.
pub let checks_kinds : FixedArray[String] = [
  "lint", "check", "typecheck", "test", "ci", "validate",
]

///|
/// The command line of `check`.
pub fn Check::command(self : Check) -> String {
  ([self.program] + self.args).map(shell_word).join(" ")
}

///|
pub impl ToJson for Check with fn to_json(self) {
  {
    "name": Json::string(self.name),
    "kind": Json::string(self.kind),
    "command": Json::string(self.command()),
    "source": Json::string(self.source),
  }
}

///|
/// The kind of a script named `name`: its part before the first `:`, when
/// that is a check kind.
pub fn checks_kind(name : String) -> String? {
  let head = match name.find(":") {
    Some(i) => name[:i].to_owned()
    None => name
  }
  if checks_kinds.contains(head) {
    Some(head)
  } else {
    None
  }
}

///|
/// The package manager a JavaScript repository's files name: by its lock
/// file, `npm` without one.
pub fn checks_manager(files : Array[String]) -> String {
  if files.contains("pnpm-lock.yaml") {
    "pnpm"
  } else if files.contains("yarn.lock") {
    "yarn"
  } else if files.contains("bun.lockb") || files.contains("bun.lock") {
    "bun"
  } else {
    "npm"
  }
}

///|
/// The check scripts of a `package.json`, run with `manager`; refused
/// `bad_input` when it is no JSON object.
pub fn checks_package(
  text : String,
  manager : String,
) -> Array[Check] raise Refuse {
  let parsed : Json = @json.parse(text) catch {
    e =>
      refuse(
        BadInput,
        "`package.json` is not JSON: \{e}",
        "fix `package.json`, then run the command again",
      )
  }
  guard parsed is Object(o) else {
    refuse(
      BadInput,
      "`package.json` is not a JSON object",
      "fix `package.json`, then run the command again",
    )
  }
  guard o.get("scripts") is Some(Object(scripts)) else { return [] }
  let out = []
  for name, _ in scripts {
    if checks_kind(name) is Some(kind) {
      out.push({
        name,
        kind,
        program: manager,
        args: ["run", name],
        source: "package.json",
      })
    }
  }
  out.sort_by((a, b) => a.name.compare(b.name))
  out
}

///|
/// The check targets of a `Makefile`: each rule whose target is a check
/// kind.
pub fn checks_make(text : String) -> Array[Check] {
  let out : Array[Check] = []
  for line in text_lines(text) {
    match line.find(":") {
      Some(i) if !line.has_prefix("\t") && !line.has_prefix(" ") => {
        let target = line[:i].trim(chars=" ").to_owned()
        if checks_kinds.contains(target) &&
          !out.iter().any(c => c.name == target) {
          out.push({
            name: target,
            kind: target,
            program: "make",
            args: [target],
            source: "Makefile",
          })
        }
      }
      _ => ()
    }
  }
  out
}

///|
/// The checks a build tool's manifest implies: `Cargo.toml`, `go.mod`,
/// `moon.mod.json`.
pub fn checks_tool(manifest : String) -> Array[Check] {
  let c = fn(
    name : String,
    kind : String,
    program : String,
    args : Array[String],
  ) -> Check {
    { name, kind, program, args, source: manifest, }
  }
  match manifest {
    "Cargo.toml" =>
      [
        c("cargo check", "typecheck", "cargo", ["check"]),
        c("cargo clippy", "lint", "cargo", ["clippy"]),
        c("cargo test", "test", "cargo", ["test"]),
      ]
    "go.mod" =>
      [
        c("go vet", "lint", "go", ["vet", "./..."]),
        c("go test", "test", "go", ["test", "./..."]),
      ]
    "moon.mod.json" | "moon.mod" =>
      [
        c("moon check", "typecheck", "moon", ["check"]),
        c("moon test", "test", "moon", ["test"]),
      ]
    _ => []
  }
}

///|
/// Whether `text` holds `phrase` followed by the end, a space, a quote or a
/// shell separator: `pnpm test` in `pnpm test && x`, not in `pnpm test:e2e`.
fn checks_says(text : String, phrase : String) -> Bool {
  let mut from = 0
  while from < text.length() {
    match text[from:].find(phrase) {
      None => return false
      Some(i) => {
        let end = from + i + phrase.length()
        let before_ok = from + i == 0 ||
          " \t\n\"'`(;&|".contains_char(
            text[from + i - 1:from + i].to_owned().get_char(0).unwrap_or(' '),
          )
        let after_ok = end >= text.length() ||
          " \t\n\"'`);&|".contains_char(
            text[end:end + 1].to_owned().get_char(0).unwrap_or(' '),
          )
        if before_ok && after_ok {
          return true
        }
        from = from + i + 1
      }
    }
  }
  false
}

///|
/// The programs that run a lint, a type check or tests when a hook or CI job
/// calls them directly, with the kind each runs.
let checks_direct : FixedArray[(String, String)] = [
  ("eslint", "lint"),
  ("biome", "lint"),
  ("ruff", "lint"),
  ("golangci-lint", "lint"),
  ("cargo clippy", "lint"),
  ("tsc", "typecheck"),
  ("vue-tsc", "typecheck"),
  ("mypy", "typecheck"),
  ("cargo check", "typecheck"),
  ("moon check", "typecheck"),
  ("vitest", "test"),
  ("jest", "test"),
  ("pytest", "test"),
  ("cargo test", "test"),
  ("go test", "test"),
  ("moon test", "test"),
]

///|
/// The kinds of check the hook or workflow `text` runs: each declared
/// check it invokes (a script by `<manager> run <name>` or `<manager>
/// <name>`), and each lint, type check or test program it calls directly.
pub fn checks_runs(text : String, checks : Array[Check]) -> Array[String] {
  let kinds = []
  let add = fn(k : String) { if !kinds.contains(k) { kinds.push(k) } }
  for check in checks {
    let phrases = if check.source == "package.json" {
      let ps = ["run " + check.name]
      for m in ["npm", "pnpm", "yarn", "bun"] {
        ps.push(m + " " + check.name)
      }
      if check.name == "test" {
        ps.push("npm t")
      }
      ps
    } else {
      [check.command()]
    }
    if phrases.iter().any(p => checks_says(text, p)) {
      add(check.kind)
    }
  }
  for pair in checks_direct {
    if checks_says(text, pair.0) {
      add(pair.1)
    }
  }
  kinds
}

///|
/// The program and arguments that run `check` on the one test file `file`;
/// refused `invalid` for a check that takes no file.
pub fn checks_with_file(
  check : Check,
  file : String,
) -> Array[String] raise Refuse {
  if check.source == "package.json" {
    if check.program == "npm" {
      check.args + ["--", file]
    } else {
      check.args + [file]
    }
  } else if check.program == "cargo" && check.kind == "test" {
    let base = match file.rev_find("/") {
      Some(i) => file[i + 1:].to_owned()
      None => file
    }
    let stem = if base.has_suffix(".rs") {
      base[:base.length() - 3].to_owned()
    } else {
      base
    }
    ["test", "--test", stem]
  } else if check.program == "go" && check.kind == "test" {
    let dir = match file.rev_find("/") {
      Some(i) => "./" + file[:i].to_owned()
      None => "."
    }
    ["test", dir]
  } else {
    refuse(
      Invalid,
      "`\{check.command()}` takes no single file",
      "run it without `--file`, or name a test script with `--name`",
    )
  }
}

///|
/// The marker line the wizard template's stages start at: the library is
/// all above it.
let wizard_marker : String = "# STAGES:"

///|
/// The text of `script` above its STAGES marker, the whole of the line
/// before it included; `None` without the marker.
pub fn wizard_library(script : String) -> String? {
  match script.find("\n" + wizard_marker) {
    Some(i) => Some(script[:i + 1].to_owned())
    None => None
  }
}

///|
/// The `TOTAL_STAGES` a script's stages section sets (its last
/// assignment; `None` when it sets none) and its number of `stage` calls.
pub fn wizard_stages(script : String) -> (Int32?, Int32) {
  let start = match script.find("\n" + wizard_marker) {
    Some(i) => i + 1
    None => 0
  }
  let mut total : Int32? = None
  let mut calls = 0
  for line in text_lines(script[start:].to_owned()) {
    let t = line.trim(chars=" \t").to_owned()
    if t.has_prefix("#") {
      continue
    }
    if t.has_prefix("TOTAL_STAGES=") {
      total = Some(@string.parse_int(t[13:].trim(chars=" ").to_owned())) catch {
        _ => None
      }
    } else if t.has_prefix("stage ") || t == "stage" {
      calls = calls + 1
    }
  }
  (total, calls)
}

///|
/// A new wizard from the pinned template: its banner titled `title`, its
/// example stage replaced by one empty stage to author. Nothing in it reads
/// or writes `.env` or sets a secret.
pub fn wizard_scaffold(title : String) -> String {
  let template = pinned("engineering/wizard/template.sh")
  let lines = text_lines(template)
  let out = []
  let mut skipping = false
  for line in lines {
    if skipping {
      if line.has_prefix("# ──") && !line.contains("Example stage") {
        skipping = false
        out.push(
          "# ── Stage 1: replace with your first real step ────────────────────────",
        )
        out.push("stage \"\{wizard_quote(title)}: first step\"")
        out.push("say \"Say what this stage is for.\"")
        out.push(
          "step \"Say exactly what the human does: the URL, what to click, what to copy.\"",
        )
        out.push("pause")
        out.push(line)
      }
      continue
    }
    if line.has_prefix("# ── Example stage") {
      skipping = true
      continue
    }
    if line.has_prefix("banner \"") {
      out.push("banner \"\{wizard_quote(title)}\"")
      continue
    }
    out.push(line)
  }
  out.join("\n") + "\n"
}

///|
/// `text` safe inside a double-quoted bash string.
fn wizard_quote(text : String) -> String {
  let out = StringBuilder()
  for c in text {
    if "\"\\$`".contains_char(c) {
      out.write_char('\\')
    }
    out.write_char(c)
  }
  out.to_string()
}

///|
/// The library faults of a wizard `script` held to the template: the
/// library above the marker byte-identical, and `TOTAL_STAGES` the number of
/// `stage` calls.
pub fn wizard_faults(script : String) -> Array[Fault] {
  let faults = []
  let template = pinned("engineering/wizard/template.sh")
  match wizard_library(script) {
    None =>
      faults.push({
        code: Invalid,
        message: "the script has no `\{wizard_marker}` marker",
        fix: "start it from the template: `\{binary} wizard scaffold --to <path>`",
      })
    Some(lib) =>
      if Some(lib) != wizard_library(template) {
        faults.push({
          code: Invalid,
          message: "the library above the STAGES marker differs from the template",
          fix: "never hand-edit the library: copy it back from `\{binary} help wizard/template.sh`",
        })
      }
  }
  let (total, calls) = wizard_stages(script)
  match total {
    Some(n) if n == calls => ()
    Some(n) =>
      faults.push({
        code: Invalid,
        message: "`TOTAL_STAGES=\{n}`, but the stages call `stage` \{calls} times",
        fix: "set `TOTAL_STAGES=\{calls}`",
      })
    None =>
      faults.push({
        code: Invalid,
        message: "the stages set no `TOTAL_STAGES`",
        fix: "set `TOTAL_STAGES=\{calls}` at the top of `run_wizard`",
      })
  }
  faults
}

///|
/// `path` with `.` and `..` segments folded, relative; `None` when it
/// climbs above its root.
fn wiki_fold(path : String) -> String? {
  let parts : Array[String] = []
  for part in path.split("/") {
    match part.to_owned() {
      "" | "." => ()
      ".." => if parts.pop() is None { return None }
      p => parts.push(p)
    }
  }
  Some(parts.join("/"))
}

///|
/// The directory of a wiki page's path, empty at the root.
fn wiki_dir(path : String) -> String {
  match path.rev_find("/") {
    Some(i) => path[:i + 1].to_owned()
    None => ""
  }
}

///|
/// The local link targets of `text`, as written: each markdown link's
/// target with its anchor cut off, and each `[[wikilink]]`, written with a
/// leading `[[`. Web, mail and in-page links are left out; fenced code is
/// skipped.
pub fn wiki_links(text : String) -> Array[String] {
  let out = []
  let mut fenced = false
  for line in text_lines(text) {
    if line.trim(chars=" ").has_prefix("```") {
      fenced = !fenced
      continue
    }
    if fenced {
      continue
    }
    let mut rest = line
    while rest.find("](") is Some(i) {
      let after = rest[i + 2:].to_owned()
      match after.find(")") {
        None => break
        Some(j) => {
          let target = after[:j].trim(chars=" <>").to_owned()
          let target = match target.find(" ") {
            Some(k) => target[:k].to_owned()
            None => target
          }
          let target = match target.find("#") {
            Some(k) => target[:k].to_owned()
            None => target
          }
          if target != "" &&
            !target.contains("://") &&
            !target.has_prefix("mailto:") {
            out.push(target)
          }
          rest = after[j + 1:].to_owned()
        }
      }
    }
    let mut rest = line
    while rest.find("[[") is Some(i) {
      let after = rest[i + 2:].to_owned()
      match after.find("]]") {
        None => break
        Some(j) => {
          let name = after[:j].to_owned()
          let name = match name.find("|") {
            Some(k) => name[:k].to_owned()
            None => name
          }
          let name = match name.find("#") {
            Some(k) => name[:k].to_owned()
            None => name
          }
          if name.trim(chars=" ") != "" {
            out.push("[[" + name.trim(chars=" ").to_owned())
          }
          rest = after[j + 2:].to_owned()
        }
      }
    }
  }
  out
}

///|
/// The file a link from `page` to `target` (as `wiki_links` gives it)
/// names among `files`: a path relative to the page's directory, or a
/// `[[wikilink]]` by its name anywhere; `None` when it names none.
pub fn wiki_resolve(
  page : String,
  target : String,
  files : Array[String],
) -> String? {
  if target.has_prefix("[[") {
    let name = target[2:].to_owned()
    let want = if name.contains(".") { name } else { name + ".md" }
    for f in files {
      if f == want || f.has_suffix("/" + want) {
        return Some(f)
      }
    }
    return None
  }
  let target = target.replace_all(old="%20", new=" ")
  let joined = if target.has_prefix("/") {
    target
  } else {
    wiki_dir(page) + target
  }
  match wiki_fold(joined) {
    Some(p) if files.contains(p) => Some(p)
    Some(p) if files.contains(p + ".md") => Some(p + ".md")
    _ => None
  }
}

///|
/// Whether `text` holds a date written `YYYY-MM-DD`.
fn wiki_dated(text : String) -> Bool {
  let chars = text.to_array()
  let digit = fn(c : Char) { c >= '0' && c <= '9' }
  if chars.length() < 10 {
    return false
  }
  for i in 0..<(chars.length() - 9) {
    let mut ok = true
    for k in 0..<10 {
      let c = chars[i + k]
      let want = if k == 4 || k == 7 { c == '-' } else { digit(c) }
      if !want {
        ok = false
        break
      }
    }
    if ok {
      return true
    }
  }
  false
}

///|
/// Whether `text` cites a commit as `repo@sha`: an `@` after a name,
/// followed by seven or more hex digits.
fn wiki_cited(text : String) -> Bool {
  let chars = text.to_array()
  for i, c in chars {
    if c == '@' && i > 0 && chars[i - 1] != ' ' {
      let mut n = 0
      while i + 1 + n < chars.length() &&
            (
              (chars[i + 1 + n] >= '0' && chars[i + 1 + n] <= '9') ||
              (chars[i + 1 + n] >= 'a' && chars[i + 1 + n] <= 'f')
            ) {
        n = n + 1
      }
      if n >= 7 {
        return true
      }
    }
  }
  false
}

///|
/// The present-tense verbs that, beside inline code, make a sentence a bare
/// claim about how code is.
let wiki_present : FixedArray[String] = [
  "is", "are", "has", "have", "does", "uses", "returns", "runs", "calls", "loads",
]

///|
/// The sentences of `text` that claim the present without a date or a
/// `repo@sha` in the same sentence: those saying "currently" or "now", and
/// those about code (holding inline code) in a bare present tense. Each is
/// `(line, sentence)`, the line where it starts. Headings and fenced code
/// are skipped.
pub fn wiki_undated(text : String) -> Array[(Int32, String)] {
  let blocks : Array[(Int32, String)] = []
  let mut current = ""
  let mut start = 0
  let mut fenced = false
  for i, line in text_lines(text) {
    let t = line.trim(chars=" ").to_owned()
    if t.has_prefix("```") {
      fenced = !fenced
      if current != "" {
        blocks.push((start, current))
        current = ""
      }
      continue
    }
    if fenced {
      continue
    }
    let opens = t == "" ||
      t.has_prefix("#") ||
      t.has_prefix("- ") ||
      t.has_prefix("* ") ||
      t.has_prefix(">")
    if opens && current != "" {
      blocks.push((start, current))
      current = ""
    }
    if t == "" || t.has_prefix("#") {
      continue
    }
    if current == "" {
      start = i + 1
      current = t
    } else {
      current = current + " " + t
    }
  }
  if current != "" {
    blocks.push((start, current))
  }
  let out = []
  for block in blocks {
    for sentence in wiki_sentences(block.1) {
      if wiki_dated(sentence) || wiki_cited(sentence) {
        continue
      }
      let timely = !find_word(sentence, "currently").is_empty() ||
        !find_word(sentence, "now").is_empty()
      let coded = sentence.contains("`") &&
        wiki_present
        .iter()
        .any(w => !find_word(wiki_uncoded(sentence), w).is_empty())
      if timely || coded {
        out.push((block.0, sentence))
      }
    }
  }
  out
}

///|
/// `sentence` with its inline code spans taken out.
fn wiki_uncoded(sentence : String) -> String {
  let out = StringBuilder()
  let mut code = false
  for c in sentence {
    if c == '`' {
      code = !code
      out.write_char(' ')
    } else if !code {
      out.write_char(c)
    }
  }
  out.to_string()
}

///|
/// The sentences of `text`: split after `.`, `!` or `?` followed by a space.
fn wiki_sentences(text : String) -> Array[String] {
  let out = []
  let chars = text.to_array()
  let mut from = 0
  for i, c in chars {
    if (c == '.' || c == '!' || c == '?') &&
      i + 1 < chars.length() &&
      chars[i + 1] == ' ' {
      out.push(String::from_array(chars[from:i + 1]).trim(chars=" ").to_owned())
      from = i + 1
    }
  }
  let last = String::from_array(chars[from:]).trim(chars=" ").to_owned()
  if last != "" {
    out.push(last)
  }
  out
}

///|
/// The lint of a wiki: `pages` its markdown pages (path relative to its
/// root, text), `files` every file under it. Answers the pages `index.md`
/// does not link, the orphans (linked from no page but the index), the
/// links that resolve to no file and the undated claims, with a `found`
/// fault for each kind found.
pub fn wiki_lint(
  pages : Array[(String, String)],
  files : Array[String],
) -> (Json, Array[Fault]) {
  let index = pages.iter().find_first(p => p.0 == "index.md")
  let indexed : Array[String] = []
  let inbound : Array[String] = []
  let broken = []
  let undated = []
  for page in pages {
    for target in wiki_links(page.1) {
      match wiki_resolve(page.0, target, files) {
        Some(f) =>
          if page.0 == "index.md" {
            if !indexed.contains(f) {
              indexed.push(f)
            }
          } else if f != page.0 && !inbound.contains(f) {
            inbound.push(f)
          }
        None =>
          if !target.has_prefix("..") || target.has_prefix("[[") {
            broken.push(
              Json::object({
                "page": Json::string(page.0),
                "link": Json::string(
                  if target.has_prefix("[[") {
                    target + "]]"
                  } else {
                    target
                  },
                ),
              }),
            )
          }
      }
    }
    for claim in wiki_undated(page.1) {
      undated.push(
        Json::object({
          "page": Json::string(page.0),
          "line": Json::number(claim.0.to_double()),
          "sentence": Json::string(claim.1),
        }),
      )
    }
  }
  let others = pages.filter(p => p.0 != "index.md").map(p => p.0)
  let missing = others.filter(p => !indexed.contains(p))
  let orphans = others.filter(p => !inbound.contains(p))
  let faults : Array[Fault] = []
  if index is None {
    faults.push({
      code: Found,
      message: "the wiki has no `index.md`",
      fix: "write `index.md` listing every page with a link and a one-line summary, grouped by category",
    })
  } else if !missing.is_empty() {
    faults.push({
      code: Found,
      message: "`index.md` does not link \{missing.length()} page(s): \{missing.join(", ")}",
      fix: "add each to `index.md` with a link and a one-line summary",
    })
  }
  if !orphans.is_empty() {
    faults.push({
      code: Found,
      message: "\{orphans.length()} orphan page(s), linked from no page but the index: \{orphans.join(", ")}",
      fix: "link each from the pages it relates to",
    })
  }
  if !broken.is_empty() {
    faults.push({
      code: Found,
      message: "\{broken.length()} link(s) resolve to no file",
      fix: "fix or remove each link in `broken`",
    })
  }
  if !undated.is_empty() {
    faults.push({
      code: Found,
      message: "\{undated.length()} claim(s) about the present carry no date and no repo@sha",
      fix: "write history, not the present: date each claim (`On YYYY-MM-DD, …`) or cite `repo@sha`",
    })
  }
  (
    {
      "pages": Json::number(pages.length().to_double()),
      "index": Json::boolean(index is Some(_)),
      "missing_from_index": json_texts(missing),
      "orphans": json_texts(orphans),
      "broken": Json::array(broken),
      "undated": Json::array(undated),
    },
    faults,
  )
}
