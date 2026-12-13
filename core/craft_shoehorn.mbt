///|
/// Whether `name` is a test file migrate-to-shoehorn reaches: `*.test.ts`
/// or `*.spec.ts`, as its `grep --include` names them.
pub fn shoehorn_is_test(name : String) -> Bool {
  name.has_suffix(".test.ts") || name.has_suffix(".spec.ts")
}

///|
/// The lines of `text` that `grep " as [A-Z]"` matches: each line's number
/// (from 1) and text.
pub fn shoehorn_hits(text : String) -> Array[(Int32, String)] {
  let out = []
  for i, line in text_lines(text) {
    let cs = line.to_array()
    for j in 0..<(cs.length() - 4) {
      if cs[j] == ' ' &&
        cs[j + 1] == 'a' &&
        cs[j + 2] == 's' &&
        cs[j + 3] == ' ' &&
        cs[j + 4] >= 'A' &&
        cs[j + 4] <= 'Z' {
        out.push((i + 1, line))
        break
      }
    }
  }
  out
}

///|
/// One `as` the codemod rewrote, or left with why: its line (from 1), the
/// text it was, and what it became or why it was left.
#derive(Eq, Debug)
pub(all) struct ShoehornEdit {
  line : Int32
  before : String
  after : String
  why : String
}

///|
fn shoehorn_text(cs : Array[Char], from : Int32, to : Int32) -> String {
  let b = StringBuilder()
  for i in from..<to {
    b.write_char(cs[i])
  }
  b.to_string()
}

///|
fn shoehorn_ident(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '$'
}

///|
/// The index of the quote that opens the string closing at `close`.
fn shoehorn_quote_open(cs : Array[Char], close : Int32) -> Int32? {
  let q = cs[close]
  let mut k = close - 1
  while k >= 0 {
    if cs[k] == q && (k == 0 || cs[k - 1] != '\\') {
      return Some(k)
    }
    k = k - 1
  }
  None
}

///|
/// The index of the bracket that opens the one at `close`, strings skipped.
fn shoehorn_open(cs : Array[Char], close : Int32) -> Int32? {
  let mut depth = 0
  let mut k = close
  while k >= 0 {
    let c = cs[k]
    if c == '"' || c == '\'' || c == '`' {
      match shoehorn_quote_open(cs, k) {
        Some(o) => {
          k = o - 1
          continue
        }
        None => return None
      }
    }
    if c == ')' || c == ']' || c == '}' {
      depth = depth + 1
    } else if c == '(' || c == '[' || c == '{' {
      depth = depth - 1
      if depth == 0 {
        return Some(k)
      }
    }
    k = k - 1
  }
  None
}

///|
/// Where the expression ending before `end` starts: a chain of names,
/// calls, indexes, a bracketed literal or a string, with `new` or `await`
/// before it; `None` when there is none.
fn shoehorn_expr_start(cs : Array[Char], end : Int32) -> Int32? {
  let mut k = end
  while k > 0 {
    let c = cs[k - 1]
    if c == '!' {
      k = k - 1
      continue
    }
    if c == ')' || c == ']' || c == '}' {
      guard shoehorn_open(cs, k - 1) is Some(o) else { return None }
      k = o
      if c == '}' || k == 0 {
        break
      }
      let p = cs[k - 1]
      if shoehorn_ident(p) || p == '.' || p == ')' || p == ']' || p == '!' {
        continue
      }
      break
    }
    if c == '"' || c == '\'' || c == '`' {
      guard shoehorn_quote_open(cs, k - 1) is Some(o) else { return None }
      k = o
      break
    }
    if shoehorn_ident(c) || c == '.' {
      while k > 0 && (shoehorn_ident(cs[k - 1]) || cs[k - 1] == '.') {
        k = k - 1
      }
      if k > 1 && cs[k - 1] == '.' && cs[k - 2] == '?' {
        k = k - 2
        continue
      }
      if k > 0 && (cs[k - 1] == ')' || cs[k - 1] == ']') {
        continue
      }
      break
    }
    break
  }
  if k == end {
    return None
  }
  for word in ["new", "await"] {
    let n = word.length()
    let at = k - n - 1
    if at >= 0 &&
      cs[k - 1] == ' ' &&
      shoehorn_text(cs, at, k - 1) == word &&
      (at == 0 || !shoehorn_ident(cs[at - 1])) {
      return Some(at)
    }
  }
  Some(k)
}

///|
/// The end of the type starting at `from`: a dotted name, its `<…>`
/// arguments, and `[]`s.
fn shoehorn_type_end(cs : Array[Char], from : Int32) -> Int32 {
  let mut k = from
  while k < cs.length() && (shoehorn_ident(cs[k]) || cs[k] == '.') {
    k = k + 1
  }
  if k < cs.length() && cs[k] == '<' {
    let mut depth = 0
    while k < cs.length() {
      if cs[k] == '<' {
        depth = depth + 1
      } else if cs[k] == '>' {
        depth = depth - 1
        if depth == 0 {
          k = k + 1
          break
        }
      }
      k = k + 1
    }
  }
  while k + 1 < cs.length() && cs[k] == '[' && cs[k + 1] == ']' {
    k = k + 2
  }
  k
}

///|
/// Whether `at` is in a line comment, or in an `import` or `export { … }`
/// statement, where `as` renames and is no assertion.
fn shoehorn_not_code(cs : Array[Char], at : Int32) -> Bool {
  let mut start = at
  while start > 0 && cs[start - 1] != '\n' {
    start = start - 1
  }
  let line = shoehorn_text(cs, start, at)
  if line.contains("//") {
    return true
  }
  let t = line.trim(chars=" \t").to_owned()
  if t.has_prefix("*") || t.has_prefix("/*") {
    return true
  }
  // Back to the statement's first line: an import's names may span lines.
  let mut s = start
  while true {
    let mut e = s
    while e < cs.length() && cs[e] != '\n' {
      e = e + 1
    }
    let l = shoehorn_text(cs, s, e).trim(chars=" \t").to_owned()
    if s < start && (l.has_suffix(";") || l.contains(" from ")) {
      return false
    }
    if l.has_prefix("import ") ||
      l.has_prefix("import{") ||
      l.has_prefix("export {") ||
      l.has_prefix("export type {") {
      return true
    }
    if s == 0 || l == "" {
      return false
    }
    s = s - 1
    while s > 0 && cs[s - 1] != '\n' {
      s = s - 1
    }
  }
  false
}

///|
fn shoehorn_line(cs : Array[Char], at : Int32) -> Int32 {
  let mut n = 1
  for i in 0..<at {
    if cs[i] == '\n' {
      n = n + 1
    }
  }
  n
}

///|
/// `text` with each `e as unknown as T` rewritten to `fromAny(e)` and each
/// `e as T` (`T` a capitalised type) to `fromPartial(e)`, the import of what
/// it used added or merged; each rewrite, and each `as` it left with why.
/// `as const` is left silently.
pub fn shoehorn_migrate(
  text : String,
) -> (String, Array[ShoehornEdit], Array[ShoehornEdit]) {
  let mut cs = text.to_array()
  let done = []
  let left = []
  let used = []
  let mut i = 0
  while i + 4 <= cs.length() {
    guard cs[i] == ' ' &&
      cs[i + 1] == 'a' &&
      cs[i + 2] == 's' &&
      cs[i + 3] == ' ' &&
      i > 0 &&
      cs[i - 1] != ' ' &&
      cs[i - 1] != '\n' else {
      i = i + 1
      continue
    }
    if shoehorn_not_code(cs, i) {
      i = i + 4
      continue
    }
    let mut t = i + 4
    let mut fn_name = "fromPartial"
    if shoehorn_text(cs, t, (t + 11).min(cs.length())) == "unknown as " {
      fn_name = "fromAny"
      t = t + 11
    }
    let type_end = shoehorn_type_end(cs, t)
    let type_name = shoehorn_text(cs, t, type_end)
    if type_name == "const" {
      i = type_end
      continue
    }
    let line = shoehorn_line(cs, i)
    let mut next = type_end
    while next < cs.length() && cs[next] == ' ' {
      next = next + 1
    }
    let why = if type_name == "" || !(cs[t] >= 'A' && cs[t] <= 'Z') {
      "the type `\{type_name}` is not a capitalised type name: rewrite it by hand if it should be"
    } else if next < cs.length() && (cs[next] == '|' || cs[next] == '&') {
      "the type is a union or intersection: rewrite it by hand"
    } else {
      ""
    }
    let start = if why == "" { shoehorn_expr_start(cs, i) } else { None }
    guard start is Some(s) else {
      left.push({
        line,
        before: text_lines(shoehorn_text(cs, 0, cs.length()))[line - 1]
        .trim(chars=" \t")
        .to_owned(),
        after: "",
        why: if why == "" {
          "no expression the codemod can read ends before `as`: rewrite it by hand"
        } else {
          why
        },
      })
      i = type_end
      continue
    }
    let after = "\{fn_name}(\{shoehorn_text(cs, s, i)})"
    done.push({ line, before: shoehorn_text(cs, s, type_end), after, why: "", })
    if !used.contains(fn_name) {
      used.push(fn_name)
    }
    let rebuilt = cs[:s].to_owned()
    rebuilt.append(after.to_array())
    rebuilt.append(cs[type_end:].to_owned())
    cs = rebuilt
    i = s
  }
  let names = ["fromPartial", "fromAny"].filter(n => used.contains(n))
  let out = shoehorn_text(cs, 0, cs.length())
  if names.is_empty() {
    return (out, done, left)
  }
  (shoehorn_import(out, names), done, left)
}

///|
/// `text` importing `names` from `@total-typescript/shoehorn`: merged into
/// its import when it has one, else a line before its first import.
fn shoehorn_import(text : String, names : Array[String]) -> String {
  let module_at = match text.find("\"@total-typescript/shoehorn\"") {
    Some(i) => Some(i)
    None => text.find("'@total-typescript/shoehorn'")
  }
  if module_at is Some(m) {
    let head = text[:m].to_owned()
    if head.rev_find("}") is Some(close) &&
      head[:close].rev_find("{") is Some(open) {
      let have = head[open + 1:close]
        .to_owned()
        .split(",")
        .map(n => n.trim(chars=" \n\t").to_owned())
        .filter(n => n != "")
        .collect()
      let all = have.copy()
      for n in names {
        if !all.contains(n) {
          all.push(n)
        }
      }
      if all == have {
        return text
      }
      return head[:open].to_owned() +
        "{ " +
        all.join(", ") +
        " }" +
        text[close + 1:].to_owned()
    }
  }
  let line = "import { \{names.join(", ")} } from \"@total-typescript/shoehorn\";\n"
  let lines = text.split("\n").map(l => l.to_owned()).collect()
  match lines.search_by(l => l.has_prefix("import ")) {
    Some(i) => {
      let before = lines[:i].to_owned()
      (if before.is_empty() { "" } else { before.join("\n") + "\n" }) +
      line +
      lines[i:].to_owned().join("\n")
    }
    None => line + text
  }
}
