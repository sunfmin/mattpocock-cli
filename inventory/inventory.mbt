///|
/// One step of a skill, in its source's order, as this tool carries it.
#derive(Eq, Debug)
pub(all) enum Step {
  /// `Run(title, command)`: the command does the step, such as
  /// `grill next`.
  Run(String, String)
  /// `Plan(title, command)`: the step is fixed work no command does yet;
  /// `command` is the one planned for it.
  Plan(String, String)
  /// `Judge(title, why)`: the step needs a person's or the agent's
  /// judgement, and `why` says exactly what.
  Judge(String, String)
}

///|
/// What every step's title is.
pub fn Step::title(self : Step) -> String {
  match self {
    Run(title, _) | Plan(title, _) | Judge(title, _) => title
  }
}

///|
/// The group of an upstream skill: the directory under `skills/` it is in.
#derive(Eq, Debug)
pub(all) enum Group {
  Engineering
  Productivity
  Misc
  InProgress
}

///|
/// The group's directory name.
pub fn Group::name(self : Group) -> String {
  match self {
    Engineering => "engineering"
    Productivity => "productivity"
    Misc => "misc"
    InProgress => "in-progress"
  }
}

///|
/// Every group, in the order the manual lists them.
pub fn Group::all() -> FixedArray[Group] {
  [Engineering, Productivity, Misc, InProgress]
}

///|
/// One upstream skill as the pin holds it.
#derive(Eq, Debug)
pub(all) struct Skill {
  /// Its name: its directory's, as `help <name>` takes it.
  name : String
  group : Group
  /// Its `SKILL.md`'s path upstream.
  path : String
  /// Its description, from its front matter.
  description : String
  /// Whether the upstream plugin lists it: published, rather than only in
  /// the repository.
  listed : Bool
  /// Whether its front matter keeps the model from invoking it: a person
  /// starts it.
  by_hand : Bool
  /// Its supporting files' paths upstream, `agents/` metadata aside.
  supporting : FixedArray[String]
  /// The digest of every file of its directory: its `SKILL.md`, its
  /// supporting files and their blob ids. An audit holds while it is the
  /// one the audit recorded.
  digest : String
}

///|
/// Every skill of the pinned upstream: each `SKILL.md` under `skills/`, in
/// path order.
pub fn skills() -> Array[Skill] {
  let listed = plugin_listed()
  let out = []
  for file in @upstream.files {
    guard file.path.has_prefix("skills/") && file.path.has_suffix("/SKILL.md") else {
      continue
    }
    let parts = file.path.split("/").map(p => p.to_owned()).to_array()
    guard parts.length() == 4 else { continue }
    guard group_named(parts[1]) is Some(group) else { continue }
    let dir = "skills/\{parts[1]}/\{parts[2]}/"
    let supporting = []
    let digest = StringBuilder()
    for other in @upstream.files {
      if other.path.has_prefix(dir) {
        digest.write_string("\{other.path} \{other.blob}\n")
        if other.path != file.path && !other.path.has_prefix(dir + "agents/") {
          supporting.push(other.path)
        }
      }
    }
    let front = front_matter(file.text)
    out.push({
      name: parts[2],
      group,
      path: file.path,
      description: front.0,
      listed: listed.contains("./" + dir.strip_suffix("/").unwrap().to_owned()),
      by_hand: front.1,
      supporting: FixedArray::from_array(supporting),
      digest: @upstream.blob_id(digest.to_string()),
    })
  }
  out
}

///|
fn group_named(name : String) -> Group? {
  for group in Group::all() {
    if group.name() == name {
      return Some(group)
    }
  }
  None
}

///|
/// The skill directories `.claude-plugin/plugin.json` lists, as written
/// there: `./skills/<group>/<name>`.
fn plugin_listed() -> Array[String] {
  let out = []
  guard @upstream.find(".claude-plugin/plugin.json") is Some(plugin) else {
    return out
  }
  for line in plugin.text.split("\n") {
    let line = line.trim(chars=" \t,")
    if line.has_prefix("\"./skills/") && line.has_suffix("\"") {
      out.push(line.trim(chars="\"").to_owned())
    }
  }
  out
}

///|
/// A skill's front matter: its description, and whether a person starts it
/// (`disable-model-invocation: true`).
fn front_matter(text : String) -> (String, Bool) {
  let mut description = ""
  let mut by_hand = false
  for i, line in text.split("\n").to_array() {
    if i > 0 && line == "---" {
      break
    }
    if line.strip_prefix("description:") is Some(value) {
      let value = value.trim(chars=" ")
      description = if value.has_prefix("\"") &&
        value.has_suffix("\"") &&
        value.length() >= 2 {
        value[1:value.length() - 1].to_owned().replace_all(old="\\\"", new="\"")
      } else {
        value.to_owned()
      }
    }
    if line.trim(chars=" ") == "disable-model-invocation: true" {
      by_hand = true
    }
  }
  (description, by_hand)
}

///|
/// `text` without its front matter.
pub fn body(text : String) -> String {
  guard text.has_prefix("---\n") else { return text }
  match text[4:].find("\n---\n") {
    Some(end) => text[4 + end + 5:].to_owned().trim_start(chars="\n").to_owned()
    None => text
  }
}
