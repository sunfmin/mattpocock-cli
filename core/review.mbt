///|
/// One file changed since the merge base.
#derive(Eq, Debug)
pub(all) struct Change {
  path : String
  /// git's status letter: `A`, `M`, `D`, `T`.
  status : String
  /// Lines added and deleted; `None` for a binary file.
  added : Int32?
  deleted : Int32?
}

///|
/// One commit since the fixed point.
#derive(Eq, Debug, ToJson)
pub(all) struct Commit {
  sha : String
  subject : String
}

///|
/// One code smell of the baseline every standards review carries.
#derive(Eq, Debug, ToJson)
pub(all) struct Smell {
  name : String
  what : String
  fix : String
}

///|
/// What the effect package read of the repository for a review.
#derive(Eq, Debug)
pub(all) struct Repo {
  base : String
  commit : String
  merge_base : String
  head : String
  /// The branch checked out; empty when HEAD is detached.
  branch : String
  /// `git diff --merge-base <base> --no-renames --name-status`.
  name_status : String
  /// `git diff --merge-base <base> --no-renames --numstat`.
  numstat : String
  untracked : FixedArray[String]
  /// `git log <base>..HEAD --format=%H%x1f%s%x1f%b%x1e`.
  log : String
  /// Every file git knows of the work tree, tracked or untracked.
  files : FixedArray[String]
}

///|
/// What `review prepare` answers: everything the two reviews start from.
#derive(Eq, Debug)
pub(all) struct Review {
  base : String
  commit : String
  merge_base : String
  head : String
  branch : String
  /// The commands that show the change, for the sub-agents to run.
  commands : FixedArray[String]
  changed : FixedArray[Change]
  untracked : FixedArray[String]
  commits : FixedArray[Commit]
  /// Issue references in the commit messages: `#123`, `!67`, in the order
  /// first seen.
  issue_refs : FixedArray[String]
  /// Files under `docs/`, `specs/` or `.scratch/` whose path shares a word
  /// with the branch, most words first.
  spec_candidates : FixedArray[String]
  /// Files that document how code should be written here.
  standards : FixedArray[String]
  smells : FixedArray[Smell]
  standards_prompt : String
  spec_prompt : String
  /// What is left to the agent, in order.
  next : FixedArray[String]
}

///|
/// The smell baseline the standards axis always carries: Fowler's, from
/// *Refactoring* ch. 3, as the code-review skill lists them.
pub fn smells() -> FixedArray[Smell] {
  [
    {
      name: "Mysterious Name",
      what: "a function, variable, or type whose name doesn't reveal what it does or holds",
      fix: "rename it; if no honest name comes, the design's murky",
    },
    {
      name: "Duplicated Code",
      what: "the same logic shape appears in more than one hunk or file in the change",
      fix: "extract the shared shape, call it from both",
    },
    {
      name: "Feature Envy",
      what: "a method that reaches into another object's data more than its own",
      fix: "move the method onto the data it envies",
    },
    {
      name: "Data Clumps",
      what: "the same few fields or params keep travelling together (a type wanting to be born)",
      fix: "bundle them into one type, pass that",
    },
    {
      name: "Primitive Obsession",
      what: "a primitive or string standing in for a domain concept that deserves its own type",
      fix: "give the concept its own small type",
    },
    {
      name: "Repeated Switches",
      what: "the same `switch`/`if`-cascade on the same type recurs across the change",
      fix: "replace with polymorphism, or one map both sites share",
    },
    {
      name: "Shotgun Surgery",
      what: "one logical change forces scattered edits across many files in the diff",
      fix: "gather what changes together into one module",
    },
    {
      name: "Divergent Change",
      what: "one file or module is edited for several unrelated reasons",
      fix: "split so each module changes for one reason",
    },
    {
      name: "Speculative Generality",
      what: "abstraction, parameters, or hooks added for needs the spec doesn't have",
      fix: "delete it; inline back until a real need shows",
    },
    {
      name: "Message Chains",
      what: "long `a.b().c().d()` navigation the caller shouldn't depend on",
      fix: "hide the walk behind one method on the first object",
    },
    {
      name: "Middle Man",
      what: "a class or function that mostly just delegates onward",
      fix: "cut it, call the real target direct",
    },
    {
      name: "Refused Bequest",
      what: "a subclass or implementer that ignores or overrides most of what it inherits",
      fix: "drop the inheritance, use composition",
    },
  ]
}

///|
/// Whether anything changed: a diff against the merge base or an untracked
/// file.
pub fn Repo::is_empty(self : Repo) -> Bool {
  self.name_status.trim(chars="\n ") == "" && self.untracked.length() == 0
}

///|
/// The review's starting point, from what was read of the repository.
pub fn Repo::review(self : Repo) -> Review {
  let changed = changes(self.name_status, self.numstat)
  let commits = []
  let refs = []
  for record in self.log.split("\u{1e}") {
    let record = record.trim_start(chars="\n")
    let fields = record.split("\u{1f}").map(f => f.to_owned()).to_array()
    if fields.length() >= 2 && fields[0] != "" {
      commits.push(Commit::{ sha: fields[0], subject: fields[1], })
      for field in fields[1:] {
        for r in issue_refs(field) {
          if !refs.contains(r) {
            refs.push(r)
          }
        }
      }
    }
  }
  let base = shell_word(self.base)
  let commands = [
    "git diff --merge-base \{base}",
    "git ls-files --others --exclude-standard",
    "git log \{base}..HEAD --oneline",
  ]
  let standards = standards_sources(self.files)
  let specs = spec_candidates(self.files, self.branch)
  let shared = StringBuilder()
  shared.write_string(
    "The change: `\{commands[0]}` plus the untracked files (`\{commands[1]}`",
  )
  if self.untracked.length() > 0 {
    shared.write_string(
      ": \{self.untracked.iter().map(p => "`" + p + "`").collect().join(", ")}",
    )
  }
  shared.write_string("). The commits: `\{commands[2]}`.\n\n")
  let standards_prompt = StringBuilder()
  standards_prompt.write_string(shared.to_string())
  standards_prompt.write_string("The documented standards of this repository: ")
  standards_prompt.write_string(
    if standards.is_empty() {
      "none found; review against the smell baseline alone"
    } else {
      standards.map(s => "`" + s + "`").join(", ")
    },
  )
  standards_prompt.write_string(
    ".\n\nThe smell baseline (Fowler, Refactoring ch. 3): a documented repo standard overrides it, and each smell is a judgement call, never a hard violation:\n\n",
  )
  for smell in smells() {
    standards_prompt.write_string(
      "- **\{smell.name}**: \{smell.what}. → \{smell.fix}.\n",
    )
  }
  standards_prompt.write_string(
    "\nReport, per file/hunk where relevant, (a) every place the diff violates a documented standard: cite the standard (file + the rule); and (b) any baseline smell you spot: name it and quote the hunk. Distinguish hard violations from judgement calls: documented-standard breaches can be hard, but baseline smells are always judgement calls, and a documented repo standard overrides the baseline. Skip anything tooling enforces. Under 400 words.",
  )
  let spec_prompt = shared.to_string() +
    "The spec: <the spec's path or fetched contents>.\n\nReport: (a) requirements the spec asked for that are missing or partial; (b) behaviour in the diff that wasn't asked for (scope creep); (c) requirements that look implemented but where the implementation looks wrong. Quote the spec line for each finding. Under 400 words."
  let next = [
    if refs.is_empty() && specs.is_empty() {
      "Find the spec: no issue reference and no spec file matched. Ask the person where it is; if there is none, skip the Spec review and say \"no spec available\"."
    } else {
      "Choose the spec: fetch each issue reference through the tracker, or read a candidate file, or a path the person gave; put it in `spec_prompt`."
    },
    "Add any other file that documents how code is written here to the standards, then run both reviews as parallel sub-agents, each with a fresh context: `standards_prompt` and `spec_prompt`.",
    "Report them under `## Standards` and `## Spec`, not merged or reranked, and end with one line: findings per axis and the worst within each.",
  ]
  {
    base: self.base,
    commit: self.commit,
    merge_base: self.merge_base,
    head: self.head,
    branch: self.branch,
    commands: FixedArray::from_array(commands),
    changed: FixedArray::from_array(changed),
    untracked: self.untracked,
    commits: FixedArray::from_array(commits),
    issue_refs: FixedArray::from_array(refs),
    spec_candidates: FixedArray::from_array(specs),
    standards: FixedArray::from_array(standards),
    smells: smells(),
    standards_prompt: standards_prompt.to_string(),
    spec_prompt,
    next: FixedArray::from_array(next),
  }
}

///|
/// The changed files, from `--name-status` and `--numstat` of one diff.
fn changes(name_status : String, numstat : String) -> Array[Change] {
  let counts : Map[String, (Int32?, Int32?)] = Map([])
  for line in numstat.split("\n") {
    let parts = line.split("\t").map(p => p.to_owned()).to_array()
    if parts.length() == 3 {
      counts[parts[2]] = (count(parts[0]), count(parts[1]))
    }
  }
  let out = []
  for line in name_status.split("\n") {
    let parts = line.split("\t").map(p => p.to_owned()).to_array()
    if parts.length() == 2 {
      let (added, deleted) = counts.get(parts[1]).unwrap_or((None, None))
      out.push(Change::{ path: parts[1], status: parts[0], added, deleted, })
    }
  }
  out
}

///|
fn count(text : String) -> Int32? {
  if text == "-" {
    return None
  }
  let mut n = 0
  for c in text {
    if c < '0' || c > '9' {
      return None
    }
    n = n * 10 + (c.to_int() - '0'.to_int())
  }
  Some(n)
}

///|
/// The issue references in `text`: `#` or `!` then digits, at a word's start.
pub fn issue_refs(text : String) -> Array[String] {
  let out = []
  let chars = text.iter().collect()
  for i, c in chars {
    if (c == '#' || c == '!') &&
      (i == 0 || " \t\n(,[".contains_char(chars[i - 1])) {
      let mut j = i + 1
      while j < chars.length() && chars[j] >= '0' && chars[j] <= '9' {
        j = j + 1
      }
      if j > i + 1 && (j == chars.length() || !chars[j].is_ascii_alphabetic()) {
        let r = String::from_array(chars[i:j].to_owned())
        if !out.contains(r) {
          out.push(r)
        }
      }
    }
  }
  out
}

///|
/// Words of a branch name too common to name a feature.
let common_words : Array[String] = [
  "feature", "feat", "fix", "bugfix", "hotfix", "chore", "main", "master", "develop",
  "wip", "refs", "heads", "the", "and", "for",
]

///|
/// The files under `docs/`, `specs/` or `.scratch/` whose path shares a word
/// of three letters or more with `branch`, most shared words first, then by
/// path.
pub fn spec_candidates(
  files : FixedArray[String],
  branch : String,
) -> Array[String] {
  let words = []
  let word = StringBuilder()
  for c in branch.to_lower() + "/" {
    if c.is_ascii_alphabetic() || c.is_ascii_digit() {
      word.write_char(c)
    } else {
      let w = word.to_string()
      word.reset()
      if w.length() >= 3 && !common_words.contains(w) && !words.contains(w) {
        words.push(w)
      }
    }
  }
  let scored = []
  for path in files {
    if path.has_prefix("docs/") ||
      path.has_prefix("specs/") ||
      path.has_prefix(".scratch/") {
      let lower = path.to_lower()
      let mut n = 0
      for w in words {
        if lower.contains(w) {
          n = n + 1
        }
      }
      if n > 0 {
        scored.push((n, path))
      }
    }
  }
  scored.sort_by((a, b) => {
    if a.0 != b.0 {
      b.0 - a.0
    } else {
      @upstream.lexical(a.1, b.1)
    }
  })
  scored.map(pair => pair.1)
}

///|
/// Names of files that document how code is written, in the order listed.
let standards_names : Array[String] = [
  "coding_standards.md", "coding-standards.md", "contributing.md", "agents.md", "claude.md",
  "styleguide.md", "style.md", "conventions.md", "copilot-instructions.md",
]

///|
/// The files of `files` that document how code should be written:
/// `CODING_STANDARDS.md` and `CONTRIBUTING.md` first, then the other known
/// names, then documents under `docs/` named for standards, style,
/// conventions or guidelines.
pub fn standards_sources(files : FixedArray[String]) -> Array[String] {
  let ranked = []
  for path in files {
    let name = match path.rev_find("/") {
      Some(i) => path[i + 1:].to_owned().to_lower()
      None => path.to_lower()
    }
    let known = standards_names.search(name)
    let rank = match known {
      Some(i) => i
      None =>
        if path.has_prefix("docs/") &&
          (name.has_suffix(".md") || name.has_suffix(".txt")) &&
          (
            name.contains("standard") ||
            name.contains("style") ||
            name.contains("convention") ||
            name.contains("guideline")
          ) {
          standards_names.length()
        } else {
          -1
        }
    }
    if rank >= 0 {
      ranked.push((rank, path))
    }
  }
  ranked.sort_by((a, b) => {
    if a.0 != b.0 {
      a.0 - b.0
    } else {
      @upstream.lexical(a.1, b.1)
    }
  })
  ranked.map(pair => pair.1)
}
