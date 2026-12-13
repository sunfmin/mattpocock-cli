// The docs-site checks of perfect-docs, over Markdown and HTML pages read
// as text: headings and their anchors, links, code spans and fenced blocks.
// Pure: the service reads the pages and runs the project's own tools.

///|
/// One page of a docs site: its path under the docs root (`learn/a.md`; a
/// page outside the root, read only as a link's target, starts `../`) and
/// its text.
#derive(Eq, Debug)
pub(all) struct DocsPage {
  path : String
  text : String
}

///|
/// A heading of a page: its level, its text, the anchor it answers to and
/// the name it gives (its explicit `{#id}`, else its text without code
/// marks), and its line.
#derive(Eq, Debug)
pub(all) struct DocsHeading {
  level : Int32
  text : String
  anchor : String
  name : String
  line : Int32
}

///|
/// A link of a page: its line, its target as written, the page path it
/// resolves to under the docs root (the page's own when it names none), the
/// anchor it names, and whether its text is one code span (its code).
#derive(Eq, Debug)
pub(all) struct DocsLink {
  line : Int32
  target : String
  path : String
  anchor : String
  code : String
}

///|
/// A fenced code block: the line of its fence, its info string, and its
/// text.
#derive(Eq, Debug)
pub(all) struct DocsBlock {
  line : Int32
  info : String
  text : String
}

///|
/// An inline code span outside a link: its line and code.
#derive(Eq, Debug)
pub(all) struct DocsMention {
  line : Int32
  code : String
}

///|
/// What one page holds.
#derive(Eq, Debug)
pub(all) struct DocsScan {
  headings : Array[DocsHeading]
  anchors : Array[String]
  links : Array[DocsLink]
  blocks : Array[DocsBlock]
  mentions : Array[DocsMention]
}

///|
fn docs_sub(cs : Array[Char], from : Int32, to : Int32) -> String {
  if from >= to {
    ""
  } else {
    String::from_array(cs[from:to])
  }
}

///|
/// The first index at or after `from` where `pattern` starts in `cs`;
/// `-1` when it does not.
fn docs_find(cs : Array[Char], pattern : String, from : Int32) -> Int32 {
  let ps = pattern.to_array()
  let mut i = from
  while i + ps.length() <= cs.length() {
    let mut same = true
    for k in 0..<ps.length() {
      if cs[i + k] != ps[k] {
        same = false
        break
      }
    }
    if same {
      return i
    }
    i = i + 1
  }
  -1
}

///|
/// The anchor a heading's text answers to, as GitHub makes it: lowercase,
/// spaces to `-`, everything but letters, digits, `-` and `_` dropped.
pub fn docs_slug(text : String) -> String {
  let out = StringBuilder()
  for c in text.trim().to_lower() {
    if (c >= 'a' && c <= 'z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_' ||
      c.to_int() > 127 {
      out.write_char(c)
    } else if c == ' ' {
      out.write_char('-')
    }
  }
  out.to_string()
}

///|
/// `text` without its Markdown marks: code ticks, emphasis, and each link
/// written as its text.
fn docs_plain(text : String) -> String {
  let cs = text.to_array()
  let out = StringBuilder()
  let mut i = 0
  while i < cs.length() {
    let c = cs[i]
    if c == ']' && i + 1 < cs.length() && cs[i + 1] == '(' {
      let close = docs_find(cs, ")", i + 2)
      i = if close < 0 { cs.length() } else { close + 1 }
      continue
    }
    if c != '`' && c != '*' && c != '[' && c != ']' {
      out.write_char(c)
    }
    i = i + 1
  }
  out.to_string()
}

///|
/// Each value of `attr="…"` in `line`: an HTML `id`, `name` or `href`.
fn docs_attr_values(line : String, attr : String) -> Array[String] {
  let cs = line.to_array()
  let out = []
  let mut i = 0
  while true {
    let at = docs_find(cs, attr + "=", i)
    if at < 0 {
      break
    }
    let start = at + attr.length() + 1
    i = start
    if at > 0 && cs[at - 1] != ' ' && cs[at - 1] != '\t' {
      continue
    }
    if start < cs.length() && (cs[start] == '"' || cs[start] == '\'') {
      let close = docs_find(cs, cs[start].to_string(), start + 1)
      if close > start {
        out.push(docs_sub(cs, start + 1, close))
        i = close + 1
      }
    }
  }
  out
}

///|
/// `path` with its `.` and `..` segments folded; a `..` past the start is
/// kept.
pub fn docs_normal(path : String) -> String {
  let parts : Array[String] = []
  for part in path.split("/") {
    let p = part.to_owned()
    if p == "" || p == "." {
      continue
    }
    if p == ".." && !parts.is_empty() && parts[parts.length() - 1] != ".." {
      parts.pop() |> ignore
    } else {
      parts.push(p)
    }
  }
  parts.join("/")
}

///|
/// Whether `target` leaves the site: a URL with a scheme, or protocol
/// relative.
fn docs_external(target : String) -> Bool {
  target.contains("://") ||
  target.has_prefix("//") ||
  target.has_prefix("mailto:") ||
  target.has_prefix("tel:") ||
  target.has_prefix("data:") ||
  target.has_prefix("javascript:")
}

///|
/// The link `target` makes from the page at `page`: the path it names
/// under the docs root (the page's own when it names none) and its anchor;
/// `None` for a link off the site.
pub fn docs_resolve(page : String, target : String) -> (String, String)? {
  let target = target.trim().to_owned()
  if target == "" || docs_external(target) {
    return None
  }
  let (path, anchor) = match target.find("#") {
    Some(i) => {
      let cs = target.to_array()
      (docs_sub(cs, 0, i), docs_sub(cs, i + 1, cs.length()))
    }
    None => (target, "")
  }
  let path = match path.find("?") {
    Some(i) => docs_sub(path.to_array(), 0, i)
    None => path
  }
  if path == "" {
    return Some((page, anchor))
  }
  let full = if path.has_prefix("/") {
    path
  } else {
    match page.rev_find("/") {
      Some(i) => docs_sub(page.to_array(), 0, i) + "/" + path
      None => path
    }
  }
  let normal = docs_normal(full)
  Some((if path.has_suffix("/") { normal + "/" } else { normal }, anchor))
}

///|
/// The page files a resolved link path may name: itself, then with each
/// page extension, then its index.
pub fn docs_candidates(path : String) -> Array[String] {
  if path.has_suffix("/") || path == "" {
    let base = path
    return [base + "index.md", base + "index.mdx", base + "index.html"]
  }
  let out = [path, path + ".md", path + ".mdx", path + ".html"]
  if path.has_suffix(".html") {
    let cs = path.to_array()
    out.push(docs_sub(cs, 0, cs.length() - 5) + ".md")
  }
  out.push(path + "/index.md")
  out.push(path + "/index.mdx")
  out.push(path + "/index.html")
  out
}

///|
/// Whether `path` is a page the checks read: Markdown, MDX or HTML.
pub fn docs_is_page(path : String) -> Bool {
  path.has_suffix(".md") || path.has_suffix(".mdx") || path.has_suffix(".html")
}

///|
/// The link spans of a Markdown line: each `[text](target)`, its text and
/// target, and each `[label]: target` definition.
fn docs_line_links(line : String) -> Array[(String, String)] {
  let cs = line.to_array()
  let out = []
  let trimmed = line.trim_start()
  if trimmed.has_prefix("[") {
    let tc = trimmed.to_array()
    let close = docs_find(tc, "]:", 1)
    if close > 0 {
      let rest = docs_sub(tc, close + 2, tc.length()).trim()
      let target = rest.split(" ").next().unwrap_or("").to_owned()
      return [("", target.trim_start(chars="<").trim_end(chars=">").to_owned())]
    }
  }
  let mut i = 0
  while true {
    let mid = docs_find(cs, "](", i)
    if mid < 0 {
      break
    }
    // The text runs back to the `[` that opens it, past nested ticks.
    let mut open = mid - 1
    let mut depth = 0
    while open >= 0 {
      if cs[open] == ']' {
        depth = depth + 1
      } else if cs[open] == '[' {
        if depth == 0 {
          break
        }
        depth = depth - 1
      }
      open = open - 1
    }
    let close = docs_find(cs, ")", mid + 2)
    if close < 0 {
      break
    }
    let inner = docs_sub(cs, mid + 2, close).trim()
    let target = inner.split(" ").next().unwrap_or("").to_owned()
    let text = if open >= 0 { docs_sub(cs, open + 1, mid) } else { "" }
    out.push(
      (text, target.trim_start(chars="<").trim_end(chars=">").to_owned()),
    )
    i = close + 1
  }
  out
}

///|
/// The code of `text` when it is one code span and nothing else; empty
/// otherwise.
fn docs_only_code(text : String) -> String {
  let t = text.trim()
  if t.length() >= 3 && t.has_prefix("`") && t.has_suffix("`") {
    let inner = t.trim(chars="`")
    if !inner.contains("`") {
      return inner.to_owned()
    }
  }
  ""
}

///|
/// The inline code spans of `line` that are not a link's text.
fn docs_line_mentions(line : String) -> Array[String] {
  let cs = line.to_array()
  let out = []
  let mut i = 0
  while i < cs.length() {
    if cs[i] != '`' {
      i = i + 1
      continue
    }
    let close = docs_find(cs, "`", i + 1)
    if close < 0 {
      break
    }
    let code = docs_sub(cs, i + 1, close)
    let in_link = i > 0 &&
      cs[i - 1] == '[' &&
      close + 2 < cs.length() &&
      cs[close + 1] == ']' &&
      cs[close + 2] == '('
    if !in_link && code != "" {
      out.push(code)
    }
    i = close + 1
  }
  out
}

///|
/// The headings, anchors, links, fenced blocks and code mentions of the
/// page at `path`. An HTML page answers its `id`s and `href`s only.
pub fn docs_scan(path : String, text : String) -> DocsScan {
  let headings = []
  let anchors = []
  let links = []
  let blocks = []
  let mentions = []
  let seen : Map[String, Int32] = Map([])
  let html = path.has_suffix(".html")
  let lines = text_lines(text)
  let mut fence = ""
  let mut block_line = 0
  let mut block_info = ""
  let body : Array[String] = []
  for i, line in lines {
    let n = i + 1
    let trimmed = line.trim_start().to_owned()
    if !html && fence != "" {
      if trimmed.has_prefix(fence) &&
        trimmed.trim_start(chars=fence.to_array()[0].to_string()).trim() == "" {
        blocks.push({
          line: block_line,
          info: block_info,
          text: body.join("\n"),
        })
        fence = ""
        body.clear()
      } else {
        body.push(line)
      }
      continue
    }
    if !html && (trimmed.has_prefix("```") || trimmed.has_prefix("~~~")) {
      let ch = trimmed.to_array()[0]
      let cs = trimmed.to_array()
      let mut k = 0
      while k < cs.length() && cs[k] == ch {
        k = k + 1
      }
      fence = docs_sub(cs, 0, k)
      block_line = n
      block_info = docs_sub(cs, k, cs.length()).trim().to_owned()
      continue
    }
    for id in docs_attr_values(line, "id") + docs_attr_values(line, "name") {
      if !anchors.contains(id) {
        anchors.push(id)
      }
    }
    for href in docs_attr_values(line, "href") {
      if docs_resolve(path, href) is Some((p, a)) {
        links.push({ line: n, target: href, path: p, anchor: a, code: "", })
      }
    }
    if html {
      continue
    }
    if trimmed.has_prefix("#") && !line.has_prefix("    ") {
      let cs = trimmed.to_array()
      let mut level = 0
      while level < cs.length() && cs[level] == '#' {
        level = level + 1
      }
      if level <= 6 && (level == cs.length() || cs[level] == ' ') {
        let mut title = docs_sub(cs, level, cs.length()).trim().to_owned()
        title = title.trim_end(chars="#").trim().to_owned()
        let mut explicit = ""
        if title.has_suffix("}") {
          match title.rev_find("{#") {
            Some(at) => {
              let tc = title.to_array()
              explicit = docs_sub(tc, at + 2, tc.length() - 1)
              title = docs_sub(tc, 0, at).trim().to_owned()
            }
            None => ()
          }
        }
        let anchor = if explicit != "" {
          explicit
        } else {
          let base = docs_slug(docs_plain(title))
          let count = seen.get(base).unwrap_or(0)
          seen[base] = count + 1
          if count == 0 {
            base
          } else {
            "\{base}-\{count}"
          }
        }
        let name = if explicit != "" {
          explicit
        } else {
          let plain = docs_plain(title).trim()
          if plain.has_suffix("()") {
            plain.trim_end(chars="()").to_owned()
          } else {
            plain.to_owned()
          }
        }
        headings.push({ level, text: title, anchor, name, line: n, })
        if !anchors.contains(anchor) {
          anchors.push(anchor)
        }
        continue
      }
    }
    for pair in docs_line_links(line) {
      if docs_resolve(path, pair.1) is Some((p, a)) {
        links.push({
          line: n,
          target: pair.1,
          path: p,
          anchor: a,
          code: docs_only_code(pair.0),
        })
      }
    }
    for code in docs_line_mentions(line) {
      mentions.push({ line: n, code, })
    }
  }
  { headings, anchors, links, blocks, mentions, }
}

///|
/// The page of `pages` a link path names, by `docs_candidates`.
fn docs_page_of(pages : Array[DocsPage], path : String) -> DocsPage? {
  for candidate in docs_candidates(path) {
    for page in pages {
      if page.path == candidate {
        return Some(page)
      }
    }
  }
  None
}

///|
/// Each link target that leaves the docs root: the paths to look for
/// outside it, each candidate once.
pub fn docs_outside(pages : Array[DocsPage]) -> Array[String] {
  let out = []
  for page in pages {
    if page.path.has_prefix("../") {
      continue
    }
    for link in docs_scan(page.path, page.text).links {
      if link.path.has_prefix("../") {
        for c in docs_candidates(link.path) {
          if !out.contains(c) {
            out.push(c)
          }
        }
      }
    }
  }
  out
}

///|
/// The broken links of the pages under the root: each link to no page and
/// no file of `files`, or to an anchor its page does not have. `files` are
/// the other files that exist, by their path under the root.
pub fn docs_broken(
  pages : Array[DocsPage],
  files : Array[String],
) -> (Array[Json], Array[Fault]) {
  let anchors_of : Map[String, Array[String]] = Map([])
  for page in pages {
    anchors_of[page.path] = docs_scan(page.path, page.text).anchors
  }
  let out = []
  let faults = []
  for page in pages {
    if page.path.has_prefix("../") {
      continue
    }
    for link in docs_scan(page.path, page.text).links {
      let why = match docs_page_of(pages, link.path) {
        Some(target) =>
          if link.anchor != "" &&
            !anchors_of.get(target.path).unwrap_or([]).contains(link.anchor) {
            "no heading or id `#\{link.anchor}` in `\{target.path}`"
          } else {
            ""
          }
        None =>
          if docs_candidates(link.path).iter().any(c => files.contains(c)) {
            ""
          } else {
            "no page or file `\{link.path}`"
          }
      }
      if why != "" {
        out.push(
          Json::object({
            "page": Json::string(page.path),
            "line": Json::number(link.line.to_double()),
            "target": Json::string(link.target),
            "why": Json::string(why),
          }),
        )
        faults.push({
          code: Found,
          message: "`\{page.path}`:\{link.line} links `\{link.target}`: \{why}",
          fix: "point the link at a page and heading that exist, or add the heading's alias",
        })
      }
    }
  }
  (out, faults)
}

///|
/// The URL a page is published at: its path without its extension, an
/// `index` page at its directory.
pub fn docs_url(path : String) -> String {
  let mut p = path
  for ext in [".mdx", ".md", ".html"] {
    if p.has_suffix(ext) {
      let cs = p.to_array()
      p = docs_sub(cs, 0, cs.length() - ext.length())
      break
    }
  }
  if p == "index" {
    return "/"
  }
  if p.has_suffix("/index") {
    let cs = p.to_array()
    p = docs_sub(cs, 0, cs.length() - 5)
  }
  "/" + p
}

///|
/// `a` against `b` character by character, as a dictionary orders them.
fn docs_order(a : String, b : String) -> Int32 {
  let x = a.to_array()
  let y = b.to_array()
  for i in 0..<(if x.length() < y.length() { x.length() } else { y.length() }) {
    if x[i] != y[i] {
      return x[i].compare(y[i])
    }
  }
  x.length().compare(y.length())
}

///|
/// The list of every published URL: each page under the root, sorted, then
/// each of its anchors in reading order, as `/page#anchor`.
pub fn docs_url_list(pages : Array[DocsPage]) -> Array[String] {
  let own = pages.filter(p => !p.path.has_prefix("../"))
  own.sort_by((a, b) => docs_order(docs_url(a.path), docs_url(b.path)))
  let out = []
  for page in own {
    let url = docs_url(page.path)
    out.push(url)
    for anchor in docs_scan(page.path, page.text).anchors {
      out.push(url + "#" + anchor)
    }
  }
  out
}

///|
/// The redirects of a redirects file: each `from to` line, comments and
/// blank lines skipped.
pub fn docs_redirects(text : String) -> Array[(String, String)] {
  let out = []
  for line in text_lines(text) {
    let t = line.trim()
    if t == "" || t.has_prefix("#") {
      continue
    }
    let words = t
      .split(" ")
      .filter(w => w != "")
      .map(w => w.to_owned())
      .collect()
    if words.length() >= 2 {
      out.push((words[0], words[1]))
    }
  }
  out
}

///|
/// The URL check: what left the committed list and what joined it, and a
/// fault for each URL that left with no new home: a page with no redirect
/// to a listed page, an anchor with no alias where its page now lives and
/// no redirect of its own.
pub fn docs_url_check(
  committed : Array[String],
  now : Array[String],
  redirects : Array[(String, String)],
) -> (Array[String], Array[String], Array[Fault]) {
  let removed = committed.filter(u => !now.contains(u))
  let added = now.filter(u => !committed.contains(u))
  let target_ok = fn(t : String) {
    docs_external(t) ||
    now.contains(t) ||
    now.contains(t.split("#").next().unwrap_or("").to_owned())
  }
  let redirect_of = fn(from : String) -> String? {
    for r in redirects {
      if r.0 == from {
        return Some(r.1)
      }
    }
    None
  }
  let faults = []
  for url in removed {
    match url.find("#") {
      None =>
        match redirect_of(url) {
          Some(t) if target_ok(t) => ()
          Some(t) =>
            faults.push({
              code: Found,
              message: "`\{url}` left the URL list and redirects to `\{t}`, which is not a listed page",
              fix: "point its redirect at the page that holds its content now",
            })
          None =>
            faults.push({
              code: Found,
              message: "`\{url}` left the URL list with no redirect",
              fix: "add `\{url} <its new page>` to the redirects file",
            })
        }
      Some(i) => {
        let cs = url.to_array()
        let page = docs_sub(cs, 0, i)
        let anchor = docs_sub(cs, i + 1, cs.length())
        let moved = match redirect_of(page) {
          Some(t) if !now.contains(page) => now.contains(t + "#" + anchor)
          _ => false
        }
        let own = match redirect_of(url) {
          Some(t) => target_ok(t)
          None => false
        }
        if !moved && !own {
          faults.push({
            code: Found,
            message: "`\{url}` left the URL list: no heading answers `#\{anchor}` where the page lives now",
            fix: "add the alias `{#\{anchor}}` (or `<a id=\"\{anchor}\"></a>`) to its new heading; for a deleted export, add `\{url} <its parent page>` to the redirects file",
          })
        }
      }
    }
  }
  (removed, added, faults)
}

///|
/// Whether the page at `path` is in the section `prefix`: the prefix
/// itself, a page under it, or the prefix with a page extension.
pub fn docs_in_section(path : String, prefix : String) -> Bool {
  let p = prefix.trim(chars="/").to_owned()
  p != "" && (path.has_prefix(p + "/") || docs_url(path) == "/" + p)
}

///|
/// A Reference entry: its name, anchor, page and line.
#derive(Eq, Debug)
pub(all) struct DocsEntry {
  name : String
  anchor : String
  page : String
  line : Int32
}

///|
/// The entries of the Reference pages: each heading of `level` there.
pub fn docs_entries(
  pages : Array[DocsPage],
  reference : String,
  level : Int32,
) -> Array[DocsEntry] {
  let out = []
  for page in pages {
    if !docs_in_section(page.path, reference) {
      continue
    }
    for h in docs_scan(page.path, page.text).headings {
      if h.level == level {
        out.push({
          name: h.name,
          anchor: h.anchor,
          page: page.path,
          line: h.line,
        })
      }
    }
  }
  out
}

///|
/// The export names a tool printed: a JSON list of strings, or one name a
/// line, blank lines and `#` comments skipped.
pub fn docs_export_names(text : String) -> Array[String] {
  let t = text.trim()
  if t.has_prefix("[") {
    let parsed = @json.parse(t.to_owned()) catch { _ => Json::null() }
    if parsed is Array(items) {
      return items
        .iter()
        .filter_map(i => if i is String(s) { Some(s) } else { None })
        .collect()
    }
  }
  let out = []
  for line in text_lines(text) {
    let name = line.trim().to_owned()
    if name != "" && !name.has_prefix("#") && !out.contains(name) {
      out.push(name)
    }
  }
  out
}

///|
/// The coverage check both ways: each export with no entry, and each entry
/// naming no export.
pub fn docs_coverage(
  exports : Array[String],
  entries : Array[DocsEntry],
) -> (Array[String], Array[DocsEntry], Array[Fault]) {
  let names = entries.map(e => e.name)
  let missing = exports.filter(x => !names.contains(x))
  let stale = entries.filter(e => !exports.contains(e.name))
  let faults = []
  for x in missing {
    faults.push({
      code: Found,
      message: "the export `\{x}` has no Reference entry",
      fix: "write its entry: a heading whose anchor is `\{x}`, its checked signature, what it does, a link to Learn",
    })
  }
  for e in stale {
    faults.push({
      code: Found,
      message: "the entry `\{e.name}` (`\{e.page}`:\{e.line}) names no public export",
      fix: "rename it to the export it describes, or delete it with a redirect to its parent page",
    })
  }
  (missing, stale, faults)
}

///|
/// The cross-links check: in Learn and Guides, each inline-code mention of
/// an export that is not a link to its entry; in Reference, each entry with
/// no link to a Learn heading.
pub fn docs_crosslinks(
  pages : Array[DocsPage],
  exports : Array[String],
  entries : Array[DocsEntry],
  learn : String,
  guides : String,
) -> (Array[Json], Array[Fault]) {
  let found = []
  let faults = []
  let entry_of = fn(name : String) -> DocsEntry? {
    for e in entries {
      if e.name == name {
        return Some(e)
      }
    }
    None
  }
  let bare = fn(code : String) -> String {
    if code.has_suffix("()") {
      code.trim_end(chars="()").to_owned()
    } else {
      code
    }
  }
  for page in pages {
    if !docs_in_section(page.path, learn) && !docs_in_section(page.path, guides) {
      continue
    }
    let scan = docs_scan(page.path, page.text)
    for m in scan.mentions {
      let name = bare(m.code)
      if exports.contains(name) {
        found.push(
          Json::object({
            "page": Json::string(page.path),
            "line": Json::number(m.line.to_double()),
            "name": Json::string(name),
            "why": Json::string("unlinked"),
          }),
        )
        faults.push({
          code: Found,
          message: "`\{page.path}`:\{m.line} mentions `\{name}` without linking its entry",
          fix: "write it as a link to its Reference entry, every mention",
        })
      }
    }
    for link in scan.links {
      let name = bare(link.code)
      if link.code == "" || !exports.contains(name) {
        continue
      }
      let right = match (entry_of(name), docs_page_of(pages, link.path)) {
        (Some(e), Some(p)) => p.path == e.page && link.anchor == e.anchor
        _ => false
      }
      if !right {
        found.push(
          Json::object({
            "page": Json::string(page.path),
            "line": Json::number(link.line.to_double()),
            "name": Json::string(name),
            "why": Json::string("links elsewhere"),
          }),
        )
        faults.push({
          code: Found,
          message: "`\{page.path}`:\{link.line} links `\{name}` to `\{link.target}`, not its entry",
          fix: match entry_of(name) {
            Some(e) => "link it to `\{e.page}#\{e.anchor}`"
            None => "write its entry first (`docs coverage`), then link it"
          },
        })
      }
    }
  }
  for e in entries {
    let page = pages.filter(p => p.path == e.page)
    guard page is [page, ..] else { continue }
    let scan = docs_scan(page.path, page.text)
    let level = scan.headings.filter(h => h.line == e.line).map(h => h.level)
    let level = if level is [l, ..] { l } else { 1 }
    let mut end = 1 << 30
    for h in scan.headings {
      if h.line > e.line && h.level <= level && h.line < end {
        end = h.line
      }
    }
    let linked = scan.links
      .iter()
      .any(l => {
        l.line > e.line &&
        l.line < end &&
        l.anchor != "" &&
        (match docs_page_of(pages, l.path) {
          Some(p) => docs_in_section(p.path, learn)
          None => false
        })
      })
    if !linked {
      found.push(
        Json::object({
          "page": Json::string(e.page),
          "line": Json::number(e.line.to_double()),
          "name": Json::string(e.name),
          "why": Json::string("no link to Learn"),
        }),
      )
      faults.push({
        code: Found,
        message: "the entry `\{e.name}` (`\{e.page}`:\{e.line}) links no Learn heading",
        fix: "link the concept behind it: a link to a heading of a Learn page",
      })
    }
  }
  (found, faults)
}

///|
/// The languages a block may be marked with to say it is not code: shell,
/// output, pseudo-code.
pub let docs_not_code : FixedArray[String] = [
  "sh", "bash", "zsh", "shell", "console", "terminal", "shell-session", "text", "txt",
  "plaintext", "output", "pseudo", "pseudocode",
]

///|
/// The file extension of a checked language.
fn docs_extension(lang : String) -> String {
  match lang {
    "typescript" => "ts"
    "javascript" => "js"
    "python" => "py"
    "rust" => "rs"
    l => l
  }
}

///|
/// One block the examples check takes: where it is, its language, the
/// temp file name it is written to, and its text, folds included.
#derive(Eq, Debug)
pub(all) struct DocsExample {
  page : String
  line : Int32
  lang : String
  file : String
  text : String
}

///|
/// The examples check's split of every fenced block of the pages: those it
/// checks (their language is in `langs`), how many it skips (marked as not
/// code: a not-code language, or `no-check` in the info string), and a
/// fault for each block marked neither.
pub fn docs_examples(
  pages : Array[DocsPage],
  langs : Array[String],
) -> (Array[DocsExample], Int32, Array[Fault]) {
  let checked = []
  let mut skipped = 0
  let faults = []
  for page in pages {
    if page.path.has_prefix("../") {
      continue
    }
    for b in docs_scan(page.path, page.text).blocks {
      let words = b.info
        .split(" ")
        .filter(w => w != "")
        .map(w => w.to_owned())
        .collect()
      let lang = if words is [w, ..] {
        w.trim_start(chars="{.").trim_end(chars="}").to_lower().to_owned()
      } else {
        ""
      }
      if words.iter().any(w => w == "no-check" || w == "nocheck") ||
        docs_not_code.contains(lang) {
        skipped = skipped + 1
      } else if langs.contains(lang) {
        let stem = page.path
          .replace_all(old="/", new="__")
          .replace_all(old=".", new="_")
        checked.push({
          page: page.path,
          line: b.line,
          lang,
          file: "\{stem}-L\{b.line}.\{docs_extension(lang)}",
          text: b.text + "\n",
        })
      } else {
        faults.push({
          code: Invalid,
          message: if lang == "" {
            "`\{page.path}`:\{b.line} is a code block with no language"
          } else {
            "`\{page.path}`:\{b.line} is a `\{lang}` block, neither checked (`--lang`) nor marked as not code"
          },
          fix: "give it a checked language, or mark it as not code explicitly: `sh`, `output`, `pseudo`, or `no-check` after its language",
        })
      }
    }
  }
  (checked, skipped, faults)
}
