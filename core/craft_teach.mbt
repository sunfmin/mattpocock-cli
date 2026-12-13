///|
/// The workspace paths of the skill teach, as its "Teaching Workspace"
/// lists them: files by name, directories with a trailing `/`.
pub fn teach_paths() -> Array[String] {
  let out = []
  let mut inside = false
  for line in text_lines(pinned("productivity/teach/SKILL.md")) {
    if line.has_prefix("## ") {
      inside = line == "## Teaching Workspace"
      continue
    }
    guard inside && line.has_prefix("- `") else { continue }
    let rest = line[3:].to_owned()
    guard rest.find("`") is Some(end) else { continue }
    let path = rest[:end].to_owned()
    let path = path.strip_prefix("./").map(p => p.to_owned()).unwrap_or(path)
    let path = match path.find("/") {
      Some(i) => path[:i + 1].to_owned()
      None => path
    }
    if !out.contains(path) {
      out.push(path)
    }
  }
  out
}

///|
/// The next number of a directory of numbered records holding `names`,
/// four digits.
pub fn teach_next(names : Array[String]) -> String {
  let mut n = 0
  for name in names {
    if record_number(name) is Some(k) && k > n {
      n = k
    }
  }
  let s = (n + 1).to_string()
  "0000"[:4 - s.length().min(4)].to_owned() + s
}

///|
/// One option of a quiz question: its text, its counts, and whether it is
/// the correct one.
#derive(Eq, Debug)
pub(all) struct QuizOption {
  text : String
  words : Int32
  chars : Int32
  correct : Bool
}

///|
/// `html` with its tags dropped, its common entities read, and its runs of
/// white space made one space.
fn quiz_text(html : String) -> String {
  let b = StringBuilder()
  let mut tag = false
  for c in html {
    if c == '<' {
      tag = true
      b.write_char(' ')
    } else if c == '>' {
      tag = false
    } else if !tag {
      b.write_char(c)
    }
  }
  let mut text = b.to_string()
  for
    pair in [
      ("&nbsp;", " "),
      ("&lt;", "<"),
      ("&gt;", ">"),
      ("&quot;", "\""),
      ("&#39;", "'"),
      ("&amp;", "&"),
    ] {
    text = text.replace_all(old=pair.0, new=pair.1)
  }
  text
  .split(" ")
  .flat_map(w => w.split("\n"))
  .flat_map(w => w.split("\t"))
  .map(w => w.to_owned())
  .filter(w => w != "")
  .collect()
  .join(" ")
}

///|
/// The options of each question of a lesson's quiz: an element marked
/// `data-question` opens a question, each element marked `data-option` in
/// it is an option, and `data-correct` on an option marks the answer.
pub fn quiz_questions(html : String) -> Array[Array[QuizOption]] {
  let starts = []
  let mut from = 0
  while html[from:].find("data-question") is Some(i) {
    starts.push(from + i)
    from = from + i + 13
  }
  let out = []
  for q, start in starts {
    let end = if q + 1 < starts.length() {
      starts[q + 1]
    } else {
      html.length()
    }
    let part = html[start:end].to_owned()
    let options = []
    let mut at = 0
    while part[at:].find("data-option") is Some(i) {
      let pos = at + i
      at = pos + 11
      guard part[:pos].rev_find("<") is Some(open) else { continue }
      guard part[pos:].find(">") is Some(close) else { continue }
      let close = pos + close
      let opening = part[open:close].to_owned()
      let name = opening[1:]
        .to_owned()
        .split(" ")
        .next()
        .map(s => s.to_owned())
        .unwrap_or("")
      let inner_end = match part[close:].find("</" + name) {
        Some(j) => close + j
        None => part.length()
      }
      let text = quiz_text(part[close + 1:inner_end].to_owned())
      options.push({
        text,
        words: if text == "" {
          0
        } else {
          text.split(" ").count()
        },
        chars: text.length(),
        correct: opening.contains("data-correct"),
      })
      at = inner_end
    }
    out.push(options)
  }
  out
}

///|
/// The faults of a quiz: a question without one correct option or without
/// two options (`invalid`), options of unequal word counts (`found`), and
/// the correct option in the same position in every question (`found`).
pub fn quiz_faults(questions : Array[Array[QuizOption]]) -> Array[Fault] {
  let faults : Array[Fault] = []
  if questions.is_empty() {
    faults.push({
      code: BadInput,
      message: "the lesson marks no question: no `data-question`",
      fix: "mark each question `data-question`, each option `data-option`, the answer `data-correct`, as `--help` shows",
    })
    return faults
  }
  let positions = []
  for i, options in questions {
    let n = i + 1
    let correct = options.filter(o => o.correct).length()
    if options.length() < 2 || correct != 1 {
      faults.push({
        code: Invalid,
        message: "question \{n} has \{options.length()} options and \{correct} marked correct",
        fix: "give it two options or more, and mark exactly one `data-correct`",
      })
    }
    if options.search_by(o => o.correct) is Some(p) {
      positions.push(p)
    }
    let words = options.map(o => o.words)
    if words.iter().any(w => w != words[0]) {
      faults.push({
        code: Found,
        message: "question \{n}'s options have \{words.map(w => w.to_string()).join(", ")} words: the count gives the answer away",
        fix: "rewrite its options to the same number of words (and, where you can, characters)",
      })
    }
  }
  if questions.length() > 1 &&
    positions.length() == questions.length() &&
    positions.iter().all(p => p == positions[0]) {
    faults.push({
      code: Found,
      message: "every question has its correct option in position \{positions[0] + 1}",
      fix: "vary which position holds the correct option across questions",
    })
  }
  faults
}

///|
/// The JSON of each question of a quiz.
pub fn quiz_json(questions : Array[Array[QuizOption]]) -> Json {
  Json::array(
    questions.mapi((i, options) => {
      let chars = options.map(o => o.chars)
      let spread = if chars.is_empty() {
        0
      } else {
        chars.fold(init=chars[0], (m, c) => m.max(c)) -
        chars.fold(init=chars[0], (m, c) => m.min(c))
      }
      {
        "question": Json::number((i + 1).to_double()),
        "options": Json::array(
          options.map(o => {
            "text": Json::string(o.text),
            "words": Json::number(o.words.to_double()),
            "chars": Json::number(o.chars.to_double()),
            "correct": Json::boolean(o.correct),
          }),
        ),
        "same_words": Json::boolean(
          options.iter().all(o => o.words == options[0].words),
        ),
        "char_spread": Json::number(spread.to_double()),
        "correct_position": match options.search_by(o => o.correct) {
          Some(p) => Json::number((p + 1).to_double())
          None => Json::null()
        },
      }
    }),
  )
}
