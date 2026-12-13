// The files setup-ts-deep-modules and setup-pre-commit write, decided from
// what the project holds. Pure.

///|
/// The packages root setup-ts-deep-modules step 1 picks: `src/packages`
/// when `src/` exists, else `packages`.
pub fn deepmodules_root(src_exists : Bool) -> String {
  if src_exists {
    "src/packages"
  } else {
    "packages"
  }
}

///|
/// The line of the pinned config that names the packages root.
let deepmodules_root_line : String = "const PACKAGES_ROOT = \"src/packages\";"

///|
/// The pinned dependency-cruiser config with only `PACKAGES_ROOT` set to
/// `root`.
pub fn deepmodules_config(root : String) -> String {
  pinned("in-progress/setup-ts-deep-modules/dependency-cruiser.config.cjs").replace(
    old=deepmodules_root_line,
    new="const PACKAGES_ROOT = \{Json::string(root).stringify()};",
  )
}

///|
/// The packages root a `.dependency-cruiser.cjs` names; `None` when it
/// names none.
pub fn deepmodules_config_root(text : String) -> String? {
  for line in text_lines(text) {
    let t = line.trim()
    if t.has_prefix("const PACKAGES_ROOT = ") {
      let value = t
        .trim_start(chars="const PACKAGES_ROOT = ")
        .trim_end(chars=";")
        .to_owned()
      let parsed = @json.parse(value) catch { _ => Json::null() }
      return if parsed is String(root) { Some(root) } else { None }
    }
  }
  None
}

///|
/// The script names that are a typecheck itself, never the umbrella.
let deepmodules_not_umbrella : FixedArray[String] = [
  "typecheck", "type-check", "tsc", "types", "lint:boundaries",
]

///|
/// The umbrella scripts of a package.json: those whose command already runs
/// `tsc` or `typecheck`, a `check`, `ci`, `validate` or `verify` script
/// first.
pub fn deepmodules_umbrellas(
  scripts : Array[(String, String)],
) -> Array[String] {
  let found = scripts
    .filter(s => {
      !deepmodules_not_umbrella.contains(s.0) &&
      (pm_runs(s.1, "tsc") || pm_runs(s.1, "typecheck"))
    })
    .map(s => s.0)
  let first = found.filter(n => {
    ["check", "ci", "validate", "verify"].contains(n)
  })
  first + found.filter(n => !first.contains(n))
}

///|
/// package.json with `lint:boundaries` added and appended to the umbrella
/// script: the object after, the umbrella (`None` when there is none), and
/// whether `lint:boundaries` was there already with another command.
pub fn deepmodules_scripts(
  manifest : Map[String, Json],
  root : String,
  run : Array[String],
) -> (Map[String, Json], String?, String?) {
  let after = manifest.copy()
  let scripts = match manifest.get("scripts") {
    Some(Object(s)) => s.copy()
    _ => Map([])
  }
  let wanted = "depcruise \{root}"
  let other = match scripts.get("lint:boundaries") {
    Some(String(c)) if c != wanted => Some(c)
    Some(String(_)) => None
    _ => {
      scripts["lint:boundaries"] = Json::string(wanted)
      None
    }
  }
  let umbrella = match deepmodules_umbrellas(pm_scripts(manifest)) {
    [name, ..] => {
      if scripts.get(name) is Some(String(c)) && !c.contains("lint:boundaries") {
        scripts[name] = Json::string(
          c + " && " + (run + ["lint:boundaries"]).join(" "),
        )
      }
      Some(name)
    }
    [] => None
  }
  after["scripts"] = Json::object(scripts)
  (after, umbrella, other)
}

///|
/// The example package and the packages README of setup-ts-deep-modules
/// steps 5 and 7, as paths under the project and their text.
pub fn deepmodules_scaffold(
  root : String,
  run : Array[String],
) -> Array[(String, String)] {
  let lint = (run + ["lint:boundaries"]).join(" ")
  [
    (
      "\{root}/example/index.ts",
      (
        #|import { thing } from "./lib/impl";
        #|
        #|/** The package's one entry point: it delegates to its hidden implementation. */
        #|export function greet(name: string): string {
        #|  return thing(name);
        #|}
        #|
      ),
    ),
    (
      "\{root}/example/lib/impl.ts",
      (
        #|/** The implementation, private to the package: only its entry points import it. */
        #|export function thing(name: string): string {
        #|  return `Hello, ${name}!`;
        #|}
        #|
      ),
    ),
    (
      "\{root}/example/tests/example.test.ts",
      (
        #|import { expect, test } from "vitest";
        #|import { greet } from "../index";
        #|
        #|test("greet answers through the entry point", () => {
        #|  expect(greet("world")).toBe("Hello, world!");
        #|});
        #|
      ),
    ),
    (
      "\{root}/README.md",
      (
        $|# Packages
        $|
        $|Every manifest here is a deep module: a lot of behaviour behind a small interface. Copy `example/` to start one, or delete it.
        $|
        $|```
        $|\{root}/
        $|  <name>/
        $|    index.ts        ← an entry point (public). Import this from outside.
        $|    client.ts       ← another entry point. Packages may expose several.
        $|    lib/            ← implementation: hidden from outside, free to import each other.
        $|    tests/          ← co-located tests and fixtures (a subfolder, so private).
        $|```
        $|
        $|**Entry-point boundary.** Code outside a manifest, app code or another manifest, imports only that package's entry points: its root files. Nothing inside its subfolders.
        $|
        $|**Intra-manifest freedom.** A package's own files import each other freely.
        $|
        $|**Tests through the entry points.** Files under `<package>/tests/` import any package's entry points and their own `tests/` fixtures, never any package's subfolder internals, not even their own.
        $|
        $|**No cycles.** No dependency cycles.
        $|
        $|Do not write barrel files that re-export a whole subtree through one `index.ts`: expose several small entry points instead, and keep the implementation in subfolders.
        $|
        $|Check the rules with `\{lint}`.
        $|
      ),
    ),
  ]
}

///|
/// The line that points an agent at the packages README.
pub fn deepmodules_pointer(root : String) -> String {
  "Packages are deep modules: see [\{root}/README.md](./\{root}/README.md) before adding or importing one."
}

///|
/// The import step 6 of setup-ts-deep-modules adds to the example test.
pub let deepmodules_deep_import : String = "import { thing } from \"../lib/impl\";\n"

///|
/// The count of modules a dependency-cruiser run says it cruised; `None`
/// when it says none.
pub fn deepmodules_modules(out : String) -> Int32? {
  let cs = out.to_array()
  let mut i = 0
  while i < cs.length() {
    if cs[i] >= '0' &&
      cs[i] <= '9' &&
      (i == 0 || !(cs[i - 1] >= '0' && cs[i - 1] <= '9')) {
      let mut j = i
      let mut n = 0
      while j < cs.length() && cs[j] >= '0' && cs[j] <= '9' {
        n = n * 10 + (cs[j].to_int() - '0'.to_int())
        j = j + 1
      }
      let rest = String::from_array(cs[j:])
      if rest.has_prefix(" modules") || rest.has_prefix(" module ") {
        return Some(n)
      }
      i = j
    } else {
      i = i + 1
    }
  }
  None
}

///|
/// The lines of `depcruise --info` that name TypeScript: its supported
/// range.
pub fn deepmodules_typescript(info : String) -> Array[String] {
  text_lines(info)
  .filter(l => l.to_lower().contains("typescript"))
  .map(l => l.trim().to_owned())
}

///|
/// The text of `.husky/pre-commit` for `run`, the manager's run form: `npx
/// lint-staged`, then typecheck and test, each only when the script exists;
/// and the scripts left out.
pub fn precommit_hook(
  run : Array[String],
  scripts : Array[(String, String)],
) -> (String, Array[String]) {
  let lines = ["npx lint-staged"]
  let omitted = []
  for name in ["typecheck", "test"] {
    if scripts.iter().any(s => s.0 == name) {
      lines.push((run + [name]).join(" "))
    } else {
      omitted.push(name)
    }
  }
  (lines.join("\n") + "\n", omitted)
}

///|
/// The hook `npx husky init` writes, which the tool replaces.
pub fn precommit_husky_default(text : String) -> Bool {
  text.trim() == "npm test"
}

///|
/// `.lintstagedrc`, as setup-pre-commit step 5 writes it.
pub let precommit_lintstaged : String =
  #|{
  #|  "*": "prettier --ignore-unknown --write"
  #|}
  #|

///|
/// `.prettierrc`, the defaults setup-pre-commit step 6 lists.
pub let precommit_prettierrc : String =
  #|{
  #|  "useTabs": false,
  #|  "tabWidth": 2,
  #|  "printWidth": 80,
  #|  "singleQuote": false,
  #|  "trailingComma": "es5",
  #|  "semi": true,
  #|  "arrowParens": "always"
  #|}
  #|

///|
/// The files any of which is a Prettier config.
pub let precommit_prettier_files : FixedArray[String] = [
  ".prettierrc", ".prettierrc.json", ".prettierrc.yaml", ".prettierrc.yml", ".prettierrc.json5",
  ".prettierrc.js", ".prettierrc.cjs", ".prettierrc.mjs", ".prettierrc.ts", ".prettierrc.cts",
  ".prettierrc.mts", ".prettierrc.toml", "prettier.config.js", "prettier.config.cjs",
  "prettier.config.mjs", "prettier.config.ts", "prettier.config.cts", "prettier.config.mts",
]

///|
/// The Prettier config a project has: the first such file among `names`, or
/// `package.json` when it holds a `prettier` key; `None` when it has none.
pub fn precommit_prettier_config(
  names : Array[String],
  manifest : Map[String, Json],
) -> String? {
  for file in precommit_prettier_files {
    if names.contains(file) {
      return Some(file)
    }
  }
  if manifest.get("prettier") is Some(_) {
    Some("package.json")
  } else {
    None
  }
}

///|
/// The commit message setup-pre-commit step 8 fixes.
pub let precommit_message : String = "Add pre-commit hooks (husky + lint-staged + prettier)"
