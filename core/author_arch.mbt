///|
/// The hot spots of a stretch of history: how often each file and each
/// directory was touched, the most touched first.
#derive(Eq, Debug)
pub(all) struct Hotspots {
  /// The commits read.
  commits : Int32
  /// Every file touch: a file named by one commit is one touch.
  touches : Int32
  /// Each file and its touches, the most first, then by path.
  files : Array[(String, Int32)]
  /// Each directory (`.` for the top) and the commits that touched a file
  /// directly in it, the most first, then by path.
  directories : Array[(String, Int32)]
  /// The touches of the 10 most touched files.
  top_touches : Int32
}

///|
/// How many of the most touched files the scatter score weighs.
pub let hotspots_scatter_top : Int32 = 10

///|
/// `counts` sorted the most first, then by name.
fn hotspots_sorted(counts : Map[String, Int32]) -> Array[(String, Int32)] {
  let out = counts.iter().collect()
  out.sort_by((a, b) => {
    if a.1 != b.1 {
      b.1.compare(a.1)
    } else {
      a.0.compare(b.0)
    }
  })
  out
}

///|
/// The hot spots of `log`, the output of `git log --name-only
/// --format=%x1e`: one record per commit, each the paths it touched.
pub fn hotspots(log : String) -> Hotspots {
  let files : Map[String, Int32] = Map([])
  let dirs : Map[String, Int32] = Map([])
  let mut commits = 0
  let mut touches = 0
  for record in log.split("\u{1e}") {
    let paths = record
      .split("\n")
      .map(p => p.trim(chars=" \r").to_owned())
      .filter(p => p != "")
      .collect()
    commits = commits + 1
    let seen = []
    for path in paths {
      touches = touches + 1
      files[path] = files.get(path).unwrap_or(0) + 1
      let dir = match path.rev_find("/") {
        Some(i) => path[:i].to_owned()
        None => "."
      }
      if !seen.contains(dir) {
        seen.push(dir)
        dirs[dir] = dirs.get(dir).unwrap_or(0) + 1
      }
    }
  }
  // The text before the first separator is no commit.
  commits = if commits > 0 { commits - 1 } else { 0 }
  let files = hotspots_sorted(files)
  let mut top_touches = 0
  for i, pair in files {
    if i < hotspots_scatter_top {
      top_touches = top_touches + pair.1
    }
  }
  { commits, touches, files, directories: hotspots_sorted(dirs), top_touches, }
}

///|
/// HTML-REPORT.md, as pinned.
fn report_format() -> String {
  pinned("engineering/improve-codebase-architecture/HTML-REPORT.md")
}

///|
/// The report's scaffold, as HTML-REPORT.md gives it.
pub fn report_scaffold() -> String {
  author_between(report_format(), "## Scaffold\n\n```html\n", "\n```")
}

///|
/// The backquoted words of `text`, in order.
fn report_quoted(text : String) -> Array[String] {
  let parts = text.split("`").map(p => p.to_owned()).collect()
  let out = []
  for i, part in parts {
    if i % 2 == 1 {
      out.push(part)
    }
  }
  out
}

///|
/// The recommendation strengths and their colours, as HTML-REPORT.md's
/// badge row names them: `Strong` emerald, `Worth exploring` amber,
/// `Speculative` slate.
pub fn report_strengths() -> Array[(String, String)] {
  let row = author_between(report_format(), "**Badge row**", "\n")
  let strengths = author_between(row, "(", "plus a tag")
  let out = []
  for part in strengths.split(", ") {
    let part = part.to_owned()
    let name = report_quoted(part)
    match (name, part.find("= ")) {
      ([name, ..], Some(i)) =>
        out.push((name, part[i + 2:].trim(chars="), ").to_owned()))
      _ => ()
    }
  }
  out
}

///|
/// The dependency categories a card's tag names, as HTML-REPORT.md lists
/// them.
pub fn report_categories() -> Array[String] {
  let row = author_between(report_format(), "**Badge row**", "\n")
  match row.find("plus a tag") {
    Some(i) => report_quoted(row[i:].to_owned())
    None => []
  }
}

///|
/// The header's legend, as HTML-REPORT.md writes it: `solid box = module`…
pub fn report_legend() -> Array[String] {
  author_between(report_format(), "a compact legend: ", ". ")
  .split(", ")
  .map(s => s.to_owned())
  .collect()
}

///|
/// How many words HTML-REPORT.md allows a win.
pub let report_win_words : Int32 = 6

///|
/// The anchor of the card titled `title`.
pub fn report_anchor(title : String) -> String {
  "candidate-" + slug(title)
}

///|
/// The report HTML-REPORT.md lays out, rendered from `input`: `{"repo"?,
/// "candidates": [{"title", "strength", "category", "files", "problem",
/// "solution", "wins", "adr"?, "before", "after"}], "top": {"candidate",
/// "why"}}`. `repo` and `date` fill the header when `input` names no repo.
/// Refused `invalid` for a missing field, an unknown strength or category,
/// a win past six words, a script in a fragment, and a top recommendation
/// naming no candidate, every fault at once.
pub fn report_html(
  input : String,
  repo : String,
  date : String,
) -> String raise Refuse {
  let object = author_object(input, "the report's candidates")
  let faults : Array[Fault] = []
  let fault = fn(message : String, fix : String) {
    faults.push({ code: Invalid, message, fix, })
  }
  let strengths = report_strengths()
  let categories = report_categories()
  let repo = match author_text(object, "repo") {
    "" => repo
    name => name
  }
  let candidates = match object.get("candidates") {
    Some(Array(items)) if !items.is_empty() => items
    _ => {
      fault(
        "`candidates` is missing: the report takes one card per candidate", "give `\"candidates\": [{…}]`, as `architecture report --help` shows",
      )
      []
    }
  }
  let titles = []
  let cards = []
  for n, item in candidates {
    guard item is Object(card) else {
      fault(
        "candidate \{n + 1} is not a JSON object",
        "give each candidate as an object",
      )
      continue
    }
    let title = author_text(card, "title")
    let at = if title == "" { "candidate \{n + 1}" } else { "`\{title}`" }
    let need = fn(key : String) {
      let text = author_text(card, key)
      if text == "" {
        fault("\{at} has no `\{key}`", "give each candidate its `\{key}`")
      }
      text
    }
    need("title") |> ignore
    titles.push(title)
    let strength = need("strength")
    let colour = match strengths.iter().find_first(s => s.0 == strength) {
      Some(s) => s.1
      None => {
        if strength != "" {
          fault(
            "\{at} has the strength `\{strength}`, not one of \{strengths.map(s => s.0).join(", ")}",
            "rate it Strong, Worth exploring or Speculative",
          )
        }
        "slate"
      }
    }
    let category = need("category")
    if category != "" && !categories.contains(category) {
      fault(
        "\{at} has the dependency category `\{category}`, not one of \{categories.join(", ")}",
        "tag it with one of those",
      )
    }
    let problem = need("problem")
    let solution = need("solution")
    let before = need("before")
    let after = need("after")
    let adr = author_text(card, "adr")
    for pair in [("before", before), ("after", after)] {
      if pair.1.to_lower().contains("<script") {
        fault(
          "\{at}'s `\{pair.0}` holds a script: the only scripts are the Tailwind CDN and the Mermaid ESM import",
          "draw it with Mermaid (`<pre class=\"mermaid\">`), divs or inline SVG",
        )
      }
    }
    let files = match author_texts(card, "files") {
      Some(files) if !files.is_empty() => files
      _ => {
        fault("\{at} has no `files`", "list the files or modules involved")
        []
      }
    }
    let wins = match author_texts(card, "wins") {
      Some(wins) if !wins.is_empty() => wins
      _ => {
        fault("\{at} has no `wins`", "list its wins, six words at most each")
        []
      }
    }
    for win in wins {
      let words = win.split(" ").filter(w => w.trim(chars="\n\t") != "").count()
      if words > report_win_words {
        fault(
          "\{at} has the win `\{win}`, \{words} words: at most \{report_win_words}",
          "cut it to six words or fewer",
        )
      }
    }
    let adr_line = if adr == "" {
      ""
    } else {
      "\n        <p class=\"rounded-md border border-amber-200 bg-amber-50 px-3 py-2 text-sm text-amber-900\">\{author_html(adr)}</p>"
    }
    let card =
      $|      <article id="\{report_anchor(title)}" class="space-y-5 rounded-xl border border-slate-200 bg-white p-6">
      $|        <header class="space-y-2">
      $|          <h2 class="font-serif text-2xl">\{author_html(title)}</h2>
      $|          <div class="flex flex-wrap gap-2 text-xs">
      $|            <span class="rounded-full bg-\{colour}-100 px-2 py-0.5 font-medium text-\{colour}-800">\{author_html(strength)}</span>
      $|            <span class="rounded-full border border-slate-300 px-2 py-0.5 text-slate-600">\{author_html(category)}</span>
      $|          </div>
      $|        </header>
      $|        <ul class="font-mono text-sm text-slate-700">
      $|\{files.map(f => "          <li>" + author_html(f) + "</li>").join("\n")}
      $|        </ul>
      $|        <div class="grid grid-cols-2 gap-4">
      $|          <div>
      $|            <p class="mb-2 text-xs uppercase tracking-wider text-slate-500">Before</p>
      $|\{before}
      $|          </div>
      $|          <div>
      $|            <p class="mb-2 text-xs uppercase tracking-wider text-slate-500">After</p>
      $|\{after}
      $|          </div>
      $|        </div>
      $|        <p><span class="font-semibold">Problem:</span> \{author_html(problem)}</p>
      $|        <p><span class="font-semibold">Solution:</span> \{author_html(solution)}</p>
      $|        <ul class="list-disc pl-5 text-sm">
      $|\{wins.map(w => "          <li>" + author_html(w) + "</li>").join("\n")}
      $|        </ul>\{adr_line}
      $|      </article>
    cards.push(card)
  }
  let top = match object.get("top") {
    Some(Object(top)) => top
    _ => Map([])
  }
  let pick = author_text(top, "candidate")
  let why = author_text(top, "why")
  if pick == "" || why == "" {
    fault(
      "`top` is missing its `candidate` or `why`", "end with `\"top\": {\"candidate\": \"<a card's title>\", \"why\": \"<one sentence>\"}`",
    )
  } else if !titles.contains(pick) {
    fault(
      "`top` names `\{pick}`, no candidate's title",
      "name one of the cards' titles",
    )
  }
  if !faults.is_empty() {
    raise Refuse(FixedArray::from_array(faults))
  }
  let legend = report_legend()
    .map(item => "          <li>" + author_html(item) + "</li>")
    .join("\n")
  let header =
    $|<header class="space-y-3">
    $|        <h1 class="font-serif text-3xl">Architecture review for \{author_html(repo)}</h1>
    $|        <p class="text-sm text-slate-500">\{author_html(date)}</p>
    $|        <ul class="flex flex-wrap gap-4 text-xs uppercase tracking-wider text-slate-600">
    $|\{legend}
    $|        </ul>
    $|      </header>
  let top_section =
    $|<section id="top-recommendation">
    $|        <div class="space-y-3 rounded-xl border-2 border-slate-900 bg-white p-8">
    $|          <p class="text-xs uppercase tracking-wider text-slate-500">Top recommendation</p>
    $|          <h2 class="font-serif text-2xl"><a class="underline" href="#\{report_anchor(pick)}">\{author_html(pick)}</a></h2>
    $|          <p>\{author_html(why)}</p>
    $|        </div>
    $|      </section>
  report_scaffold()
  .replace(old="{{repo name}}", new=author_html(repo))
  .replace(old="<header>...</header>", new=header)
  .replace(
    old="<section id=\"candidates\" class=\"space-y-10\">...</section>",
    new="<section id=\"candidates\" class=\"space-y-10\">\n" +
      cards.join("\n") +
      "\n      </section>",
  )
  .replace(
    old="<section id=\"top-recommendation\">...</section>",
    new=top_section,
  ) +
  "\n"
}
