// The package manager of a JavaScript project, and the package.json edits
// setup-pre-commit and setup-ts-deep-modules make. Pure.

///|
/// The lockfiles, in the order setup-ts-deep-modules step 1 reads them,
/// and the manager each names.
pub let pm_lockfiles : FixedArray[(String, String)] = [
  ("pnpm-lock.yaml", "pnpm"),
  ("yarn.lock", "yarn"),
  ("bun.lockb", "bun"),
  ("package-lock.json", "npm"),
]

///|
/// The managers `--manager` may name.
pub let pm_managers : FixedArray[String] = ["npm", "pnpm", "yarn", "bun"]

///|
/// The manager the present lockfiles pick: the first of `pm_lockfiles`
/// present, npm when none is; and whether several were present.
pub fn pm_pick(present : Array[String]) -> (String, Bool) {
  let found = pm_lockfiles.iter().filter(l => present.contains(l.0)).collect()
  match found {
    [] => ("npm", false)
    [first, ..] => (first.1, found.length() > 1)
  }
}

///|
/// The command forms of a manager: how it adds a devDependency, adds a
/// dependency, runs a script, runs a package's binary, and removes a
/// package.
#derive(Eq, Debug)
pub(all) struct PmForms {
  add_dev : Array[String]
  add : Array[String]
  run : Array[String]
  exec : Array[String]
  remove : Array[String]
}

///|
pub fn pm_forms(manager : String) -> PmForms {
  match manager {
    "pnpm" =>
      {
        add_dev: ["pnpm", "add", "-D"],
        add: ["pnpm", "add"],
        run: ["pnpm", "run"],
        exec: ["pnpm", "exec"],
        remove: ["pnpm", "remove"],
      }
    "yarn" =>
      {
        add_dev: ["yarn", "add", "-D"],
        add: ["yarn", "add"],
        run: ["yarn", "run"],
        exec: ["yarn"],
        remove: ["yarn", "remove"],
      }
    "bun" =>
      {
        add_dev: ["bun", "add", "-d"],
        add: ["bun", "add"],
        run: ["bun", "run"],
        exec: ["bunx"],
        remove: ["bun", "remove"],
      }
    _ =>
      {
        add_dev: ["npm", "install", "-D"],
        add: ["npm", "install"],
        run: ["npm", "run"],
        exec: ["npx"],
        remove: ["npm", "uninstall"],
      }
  }
}

///|
/// The package a spec names, its version dropped: `@scope/name@1` is
/// `@scope/name`.
pub fn pm_name(spec : String) -> String {
  let cs = spec.to_array()
  let from = if spec.has_prefix("@") { 1 } else { 0 }
  for i in from..<cs.length() {
    if cs[i] == '@' {
      return String::from_array(cs[0:i])
    }
  }
  spec
}

///|
/// The package.json of a project, read: its object, refused `bad_input`
/// when it is not a JSON object.
pub fn pm_package(text : String) -> Map[String, Json] raise Refuse {
  let parsed = @json.parse(text) catch {
    e =>
      refuse(
        BadInput,
        "`package.json` is not valid JSON: \{e}",
        "fix `package.json`, then run the command again",
      )
  }
  guard parsed is Object(object) else {
    refuse(
      BadInput,
      "`package.json` is not a JSON object",
      "fix `package.json`, then run the command again",
    )
  }
  object
}

///|
/// The packages a package.json already depends on, of any kind.
pub fn pm_present(manifest : Map[String, Json]) -> Array[String] {
  let out = []
  for
    key in [
      "dependencies", "devDependencies", "peerDependencies", "optionalDependencies",
    ] {
    if manifest.get(key) is Some(Object(deps)) {
      for name, _ in deps {
        if !out.contains(name) {
          out.push(name)
        }
      }
    }
  }
  out
}

///|
/// The scripts of a package.json, by name, in its order.
pub fn pm_scripts(manifest : Map[String, Json]) -> Array[(String, String)] {
  let out = []
  if manifest.get("scripts") is Some(Object(scripts)) {
    for name, command in scripts {
      if command is String(c) {
        out.push((name, c))
      }
    }
  }
  out
}

///|
/// The kind of dependency a package is added as by default: the source of
/// the skill that installs it. migrate-to-shoehorn installs
/// `@total-typescript/shoehorn` with `npm i`, no `-D`; every other skill
/// says devDependencies.
pub fn pm_default_kind(name : String) -> String {
  if name == "@total-typescript/shoehorn" {
    "prod"
  } else {
    "dev"
  }
}

///|
/// package.json as the tool writes it back: two-space indent, a newline at
/// the end.
pub fn pm_package_text(manifest : Map[String, Json]) -> String {
  Json::object(manifest).stringify(indent=2) + "\n"
}

///|
/// Whether `command` runs the word `word` (a program or script name):
/// bounded by anything but a letter, digit, `-`, `_` or `:`.
pub fn pm_runs(command : String, word : String) -> Bool {
  let cs = command.to_array()
  let ws = word.to_array()
  let inside = fn(c : Char) {
    (c >= 'a' && c <= 'z') ||
    (c >= 'A' && c <= 'Z') ||
    (c >= '0' && c <= '9') ||
    c == '-' ||
    c == '_' ||
    c == ':'
  }
  let mut i = 0
  while i + ws.length() <= cs.length() {
    let mut same = true
    for k in 0..<ws.length() {
      if cs[i + k] != ws[k] {
        same = false
        break
      }
    }
    if same &&
      (i == 0 || !inside(cs[i - 1])) &&
      (i + ws.length() == cs.length() || !inside(cs[i + ws.length()])) {
      return true
    }
    i = i + 1
  }
  false
}
