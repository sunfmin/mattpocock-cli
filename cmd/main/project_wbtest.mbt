///|
/// A small docs site: a Learn page, a Reference page and a Guide, every
/// link, cross-link and example as perfect-docs asks.
async fn project_site() -> String {
  let dir = scratch()
  put(
    dir,
    "docs/learn/stores.md",
    (
      #|# Stores
      #|
      #|## What a store is
      #|
      #|Call [`createStore`](../reference/api.md#createstore) to make one, then read it with [`useStore()`](../reference/api.md#usestore).
      #|
      #|```ts
      #|import { createStore } from "lib";
      #|const store = createStore();
      #|```
      #|
      #|```sh
      #|npm i lib
      #|```
      #|
    ),
  )
  put(
    dir,
    "docs/reference/api.md",
    (
      #|# API
      #|
      #|## `createStore()`
      #|
      #|Makes a store: see [stores](../learn/stores.md#what-a-store-is).
      #|
      #|## useStore
      #|
      #|Reads a store: see [stores](../learn/stores.md#what-a-store-is).
      #|
      #|```ts no-check
      #|useStore(store)
      #|```
      #|
    ),
  )
  put(
    dir, "docs/guides/persist.md", "# Persist a store\n\nMake it with [`createStore`](../reference/api.md#createstore), as [Stores](../learn/stores.md) teaches.\n",
  )
  dir
}

///|
async test "docs links answers every link resolved, lessons' anchors among them" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_site()
  let (code, out, err) = run(["docs", "links", "--dir", dir])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "pages"), 3)
  assert_eq(field(out, "links"), 6)
  assert_eq(field(out, "broken"), [])
  // teach: lessons link each other's anchors and a reference document
  // outside their folder.
  put(
    dir, "lessons/0001-intro.html", "<h1 id=\"intro\">Intro</h1><a href=\"0002-next.html#deep\">next</a> <a href=\"../docs/reference/api.md#usestore\">ref</a>\n",
  )
  put(dir, "lessons/0002-next.html", "<h2 id=\"deep\">Deep</h2>\n")
  let (code, out, _) = run(["docs", "links", "--dir", dir, "--docs", "lessons"])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "links"), 2)
}

///|
async test "docs links refuses a link to no page and an anchor to no heading: found, exit 8" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_site()
  put(
    dir, "docs/learn/more.md", "# More\n\nSee [gone](./gone.md) and [stores](stores.md#nothing).\n\n```md\n[not a link](nowhere.md)\n```\n",
  )
  let (code, out, _) = run(["docs", "links", "--dir", dir])
  assert_eq(code, 8, msg=out)
  assert_eq(codes(out), ["found", "found"])
  assert_eq(items(field(out, "broken")).map(b => at(b, "target")), [
    "./gone.md", "stores.md#nothing",
  ])
  let (code, out, _) = run(["docs", "links", "--dir", dir, "--docs", "nowhere"])
  assert_eq(code, 6)
  assert_eq(codes(out), ["unreadable"])
}

///|
async test "docs urls answers the regenerated list, writes it with --write, and passes a renamed heading with its alias" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_site()
  let (code, out, _) = run(["docs", "urls", "--dir", dir])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "write"), false)
  assert_eq(field(out, "committed"), false)
  assert_eq(text_of(dir, "docs/urls.txt"), "")
  let (code, out, _) = run(["docs", "urls", "--dir", dir, "--write"])
  assert_eq(code, 0, msg=out)
  assert_eq(
    text_of(dir, "docs/urls.txt"),
    (
      #|/guides/persist
      #|/guides/persist#persist-a-store
      #|/learn/stores
      #|/learn/stores#stores
      #|/learn/stores#what-a-store-is
      #|/reference/api
      #|/reference/api#api
      #|/reference/api#createstore
      #|/reference/api#usestore
      #|
    ),
  )
  // A renamed heading keeps its old anchor as an alias; a moved page has
  // its redirect, and its anchor lives on at the new page.
  let page = text_of(dir, "docs/learn/stores.md").replace(
    old="## What a store is",
    new="## Stores, explained {#what-a-store-is}",
  )
  put(dir, "docs/learn/stores.md", page)
  put(dir, "docs/guides/persisting.md", text_of(dir, "docs/guides/persist.md"))
  @fs.remove(dir + "/docs/guides/persist.md")
  put(
    dir, "docs/redirects.txt", "# moved\n/guides/persist /guides/persisting\n",
  )
  let (code, out, _) = run(["docs", "urls", "--dir", dir, "--write"])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "removed"), [
    "/guides/persist", "/guides/persist#persist-a-store",
  ])
  assert_true(text_of(dir, "docs/urls.txt").contains("/guides/persisting\n"))
}

///|
async test "docs urls refuses a page that left with no redirect and an anchor with no alias: found, exit 8, nothing written" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_site()
  let (code, _, _) = run(["docs", "urls", "--dir", dir, "--write"])
  assert_eq(code, 0)
  let before = text_of(dir, "docs/urls.txt")
  @fs.remove(dir + "/docs/guides/persist.md")
  put(
    dir,
    "docs/learn/stores.md",
    text_of(dir, "docs/learn/stores.md").replace(
      old="## What a store is",
      new="## Stores, explained",
    ),
  )
  let (code, out, _) = run(["docs", "urls", "--dir", dir, "--write"])
  assert_eq(code, 8, msg=out)
  assert_eq(codes(out), ["found", "found", "found"])
  assert_true(out.contains("with no redirect"), msg=out)
  assert_true(out.contains("{#what-a-store-is}"), msg=out)
  assert_eq(text_of(dir, "docs/urls.txt"), before)
  // A deleted export redirects to its parent page.
  put(
    dir, "docs/redirects.txt", "/guides/persist /learn/stores\n/guides/persist#persist-a-store /learn/stores\n/learn/stores#what-a-store-is /learn/stores\n",
  )
  let (code, out, _) = run(["docs", "urls", "--dir", dir])
  assert_eq(code, 0, msg=out)
}

///|
async test "docs coverage answers every export with an entry, the exports from the project's own lister" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_site()
  let bin = fake("list-exports", "printf 'createStore\\nuseStore\\n'")
  let (code, out, err) = run(
    ["docs", "coverage", "--dir", dir, "--exports", "list-exports src/index.ts"],
    env=path_with([bin]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "exports"), 2)
  assert_eq(field(out, "entries"), 2)
  assert_eq(field(out, "missing"), [])
  let (code, out, _) = run([
    "docs",
    "coverage",
    "--dir",
    dir,
    "--exports-file",
    file_of("[\"createStore\", \"useStore\"]"),
  ])
  assert_eq(code, 0, msg=out)
}

///|
async test "docs coverage refuses an export with no entry and an entry with no export, and a lister not on PATH" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_site()
  let (code, out, _) = run([
    "docs",
    "coverage",
    "--dir",
    dir,
    "--exports-file",
    file_of("createStore\ndestroyStore\n"),
  ])
  assert_eq(code, 8, msg=out)
  assert_eq(codes(out), ["found", "found"])
  assert_eq(field(out, "missing"), ["destroyStore"])
  assert_eq(items(field(out, "stale")).map(s => at(s, "name")), ["useStore"])
  let (code, out, _) = run(
    ["docs", "coverage", "--dir", dir, "--exports", "list-exports"],
    env=path_with([]),
  )
  assert_eq(code, 7, msg=out)
  assert_eq(codes(out), ["no_program"])
  let (code, out, _) = run(["docs", "coverage", "--dir", dir])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
async test "docs crosslinks answers every export mention linked and every entry linking Learn" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, err) = run(["docs", "crosslinks", "--dir", project_site()])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "entries"), 2)
  assert_eq(field(out, "found"), [])
}

///|
async test "docs crosslinks refuses a bare export mention, a link to elsewhere and an entry with no Learn link: found, exit 8" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_site()
  put(
    dir, "docs/guides/share.md", "# Share\n\nPass `createStore` around, or [`useStore`](../learn/stores.md).\n",
  )
  put(
    dir,
    "docs/reference/api.md",
    text_of(dir, "docs/reference/api.md") +
    "\n## destroyStore\n\nEnds a store.\n",
  )
  let (code, out, _) = run(["docs", "crosslinks", "--dir", dir])
  assert_eq(code, 8, msg=out)
  assert_eq(items(field(out, "found")).map(f => at(f, "why")), [
    "unlinked", "links elsewhere", "no link to Learn",
  ])
}

///|
async test "docs examples answers the blocks checked by the project's checker and those marked not code, its files removed after" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_site()
  let log = scratch() + "/args"
  let bin = fake(
    "tsc",
    "for f in \"$@\"; do echo \"$f\" >> \{log}; cat \"$f\" >> \{log}; done; exit 0",
  )
  let (code, out, err) = run(
    [
      "docs", "examples", "--dir", dir, "--check", "tsc --noEmit", "--lang", "ts",
    ],
    env=path_with([bin]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "checked"), 1)
  assert_eq(field(out, "skipped"), 2)
  let logged = @fs.read_text(log)
  assert_true(logged.contains("const store = createStore();"), msg=logged)
  let file = logged
    .split("\n")
    .filter(l => l.has_suffix(".ts"))
    .next()
    .unwrap_or("")
    .to_owned()
  assert_true(file.has_suffix("learn__stores_md-L7.ts"), msg=file)
  assert_false(@fs.exists(file))
}

///|
async test "docs examples refuses a block that does not check, an unmarked block, and a checker not on PATH" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_site()
  let bin = fake("tsc", "echo \"$1(2,7): error TS2304\"; exit 2")
  let (code, out, _) = run(
    ["docs", "examples", "--dir", dir, "--check", "tsc", "--lang", "ts"],
    env=path_with([bin]),
  )
  assert_eq(code, 8, msg=out)
  assert_eq(codes(out), ["found"])
  assert_eq(items(field(out, "failed")).map(f => at(f, "line")), [7])
  let (code, out, _) = run(
    ["docs", "examples", "--dir", dir, "--check", "tsc", "--lang", "ts"],
    env=path_with([]),
  )
  assert_eq(code, 7, msg=out)
  assert_eq(codes(out), ["no_program"])
  put(
    dir, "docs/learn/raw.md", "# Raw\n\n```\nsomething\n```\n\n```json\n{}\n```\n",
  )
  let (code, out, _) = run(
    ["docs", "examples", "--dir", dir, "--check", "tsc", "--lang", "ts"],
    env=path_with([bin]),
  )
  assert_eq(code, 3, msg=out)
  assert_eq(codes(out), ["invalid", "invalid"])
}

///|
async test "pm detect answers the manager the lockfiles pick, npm when none, and flags several" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let (code, out, _) = run(["pm", "detect", "--dir", dir])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "manager"), "npm")
  assert_eq(field(out, "default"), true)
  assert_eq(field(out, "exec"), "npx")
  put(dir, "pnpm-lock.yaml", "")
  let (_, out, _) = run(["pm", "detect", "--dir", dir])
  assert_eq(field(out, "manager"), "pnpm")
  assert_eq(field(out, "add"), "pnpm add -D")
  assert_eq(field(out, "run"), "pnpm run")
  assert_eq(field(out, "ambiguous"), false)
  put(dir, "package-lock.json", "{}")
  let (_, out, _) = run(["pm", "detect", "--dir", dir])
  assert_eq(field(out, "lockfiles"), ["pnpm-lock.yaml", "package-lock.json"])
  assert_eq(field(out, "ambiguous"), true)
  let (_, out, _) = run(["pm", "detect", "--dir", dir, "--manager", "bun"])
  assert_eq(field(out, "exec"), "bunx")
}

///|
async test "pm detect refuses an unknown manager and a directory that is not there" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run([
    "pm",
    "detect",
    "--dir",
    scratch(),
    "--manager",
    "cargo",
  ])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
  let (code, out, _) = run(["pm", "detect", "--dir", "/nonexistent/project"])
  assert_eq(code, 6)
  assert_eq(codes(out), ["unreadable"])
}

///|
/// A JavaScript project holding `manifest` as its package.json.
async fn project_js(manifest : String) -> String {
  let dir = scratch()
  put(dir, "package.json", manifest)
  dir
}

///|
async test "pm add answers the install lines, skips what is present, and runs them with --write" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_js(
    "{\"name\": \"p\", \"devDependencies\": {\"prettier\": \"^3\"}}\n",
  )
  let (code, out, _) = run([
    "pm", "add", "--dir", dir, "--package", "husky", "--package", "prettier", "--package",
    "@total-typescript/shoehorn@1",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "present"), ["prettier"])
  assert_eq(field(out, "commands"), [
    "npm install -D husky", "npm install @total-typescript/shoehorn@1",
  ])
  assert_eq(field(out, "write"), false)
  let npm = standin("npm")
  let (code, out, err) = run(
    ["pm", "add", "--dir", dir, "--package", "husky", "--dep", "dev", "--write"],
    env=path_with([npm]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "changed"), true)
  assert_eq(recorded(npm, "npm", "calls"), "install -D husky\n")
  assert_true(
    str(items(field(out, "undo"))[0]).has_suffix("npm uninstall husky"),
  )
  // All present: nothing to run.
  let (code, out, _) = run([
    "pm", "add", "--dir", dir, "--package", "prettier", "--write",
  ])
  assert_eq(code, 0)
  assert_eq(field(out, "commands"), [])
  assert_eq(field(out, "changed"), false)
}

///|
async test "pm add refuses a project with no package.json, and a manager missing or failing" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(["pm", "add", "--dir", scratch(), "--package", "x"])
  assert_eq(code, 5)
  assert_eq(codes(out), ["not_configured"])
  let dir = project_js("{}")
  put(dir, "yarn.lock", "")
  let (code, out, _) = run(
    ["pm", "add", "--dir", dir, "--package", "x", "--write"],
    env=path_with([]),
  )
  assert_eq(code, 7, msg=out)
  assert_eq(codes(out), ["no_program"])
  assert_true(out.contains("yarn"), msg=out)
  let (code, out, _) = run(
    ["pm", "add", "--dir", dir, "--package", "x", "--write"],
    env={
      let env = path_with([standin("yarn")])
      env["TRUEFIT_FAULT"] = "offline"
      env
    },
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["program_failed"])
  let (code, out, _) = run(["pm", "add", "--dir", dir])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
let project_scripts : String =
  #|{
  #|  "name": "p",
  #|  "scripts": {
  #|    "typecheck": "tsc --noEmit",
  #|    "test": "vitest run",
  #|    "check": "pnpm typecheck && pnpm test"
  #|  }
  #|}
  #|

///|
async test "deepmodules install answers the config and the wired script, and writes them with --write" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_js(project_scripts)
  put(dir, "src/main.ts", "")
  put(dir, "pnpm-lock.yaml", "")
  let (code, out, _) = run(["deepmodules", "install", "--dir", dir])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "root"), "src/packages")
  assert_eq(field(out, "umbrella"), "check")
  assert_false(@fs.exists(dir + "/.dependency-cruiser.cjs"))
  let (code, out, _) = run(["deepmodules", "install", "--dir", dir, "--write"])
  assert_eq(code, 0, msg=out)
  let config = text_of(dir, ".dependency-cruiser.cjs")
  assert_true(config.contains("const PACKAGES_ROOT = \"src/packages\";"))
  assert_true(config.contains("tests-through-entrypoints"))
  assert_eq(
    text_of(dir, "package.json"),
    (
      #|{
      #|  "name": "p",
      #|  "scripts": {
      #|    "typecheck": "tsc --noEmit",
      #|    "test": "vitest run",
      #|    "check": "pnpm typecheck && pnpm test && pnpm run lint:boundaries",
      #|    "lint:boundaries": "depcruise src/packages"
      #|  }
      #|}
      #|
    ),
  )
  // No umbrella and no src/: `packages`, and CI is the person's.
  let dir = project_js("{\"scripts\": {\"typecheck\": \"tsc\"}}")
  let (code, out, _) = run(["deepmodules", "install", "--dir", dir])
  assert_eq(code, 0)
  assert_eq(field(out, "root"), "packages")
  assert_eq(field(out, "umbrella"), Json::null())
  assert_true(out.contains("in CI"), msg=out)
}

///|
async test "deepmodules install refuses an existing dependency-cruiser config: conflict, exit 5" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_js(project_scripts)
  put(dir, ".dependency-cruiser.js", "module.exports = {};\n")
  let (code, out, _) = run(["deepmodules", "install", "--dir", dir, "--write"])
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  assert_eq(text_of(dir, "package.json"), project_scripts)
  let (code, out, _) = run(["deepmodules", "install", "--dir", scratch()])
  assert_eq(code, 5)
  assert_eq(codes(out), ["not_configured"])
}

///|
async test "deepmodules scaffold answers the example package and README, and points CLAUDE.md at it" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_js(project_scripts)
  put(dir, "CLAUDE.md", "# Project")
  let (code, out, _) = run([
    "deepmodules", "scaffold", "--dir", dir, "--root", "packages", "--write",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "pointer"), "CLAUDE.md")
  assert_true(
    text_of(dir, "packages/example/index.ts").contains("from \"./lib/impl\""),
  )
  assert_true(
    text_of(dir, "packages/example/tests/example.test.ts").contains(
      "from \"../index\"",
    ),
  )
  let readme = text_of(dir, "packages/README.md")
  assert_true(readme.contains("barrel"), msg=readme)
  assert_true(readme.contains("npm run lint:boundaries"), msg=readme)
  assert_eq(
    text_of(dir, "CLAUDE.md"),
    "# Project\n\nPackages are deep modules: see [packages/README.md](./packages/README.md) before adding or importing one.\n",
  )
  // Again: nothing to change.
  let (code, out, _) = run([
    "deepmodules", "scaffold", "--dir", dir, "--root", "packages",
  ])
  assert_eq(code, 0)
  assert_eq(field(out, "changes"), [])
}

///|
async test "deepmodules scaffold refuses a scaffold file already there with other text: conflict, exit 5" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_js(project_scripts)
  put(dir, "packages/example/index.ts", "export {};\n")
  let (code, out, _) = run(["deepmodules", "scaffold", "--dir", dir, "--write"])
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  assert_false(@fs.exists(dir + "/packages/README.md"))
}

///|
/// A project scaffolded and installed under `packages`, its test file's
/// path.
async fn project_proving() -> (String, String) {
  let dir = project_js(project_scripts)
  let (code, out, _) = run(["deepmodules", "install", "--dir", dir, "--write"])
  assert_eq(code, 0, msg=out)
  let (code, out, _) = run(["deepmodules", "scaffold", "--dir", dir, "--write"])
  assert_eq(code, 0, msg=out)
  (dir, "packages/example/tests/example.test.ts")
}

///|
/// An `npm` for the project `dir`, its dependency-cruiser (`depcruise`)
/// failing on a deep import in the example test when `bites`, cruising
/// `modules` modules, and answering `--info` with the TypeScript it reads.
async fn project_cruiser(
  dir : String,
  bites : Bool,
  modules~ : Int32 = 3,
) -> String {
  let fail = if bites {
    "echo 'error tests-through-entrypoints: packages/example/tests/example.test.ts → packages/example/lib/impl.ts'; exit 1"
  } else {
    "true"
  }
  project_bin(
    dir,
    "depcruise",
    "if [ \"$1\" = --info ]; then echo 'dependency-cruiser@16'; echo 'typescript  >=2.0.0 <6.0.0'; exit 0; fi\nif grep -q 'lib/impl' packages/example/tests/example.test.ts; then \{fail}; fi\necho '✔ no dependency violations found (\{modules} modules, 2 dependencies cruised)'",
  )
  standin("npm")
}

///|
async test "deepmodules prove answers a pass, a fail on the deep import, and a pass again, the test restored" {
  @scratch.hold()
  defer @scratch.release()
  let (dir, test_file) = project_proving()
  let original = text_of(dir, test_file)
  let (code, out, err) = run(
    ["deepmodules", "prove", "--dir", dir],
    env=path_with([project_cruiser(dir, true)]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(items(field(out, "runs")).map(r => at(r, "code")), [0, 1, 0])
  assert_eq(field(out, "modules"), 3)
  assert_eq(field(out, "restored"), true)
  assert_eq(text_of(dir, test_file), original)
}

///|
async test "deepmodules prove refuses rules that do not bite, 0 modules cruised, no scaffold and no manager, the test always restored" {
  @scratch.hold()
  defer @scratch.release()
  let (dir, test_file) = project_proving()
  let original = text_of(dir, test_file)
  let (code, out, _) = run(
    ["deepmodules", "prove", "--dir", dir],
    env=path_with([project_cruiser(dir, false)]),
  )
  assert_eq(code, 3, msg=out)
  assert_eq(codes(out), ["invalid"])
  assert_eq(text_of(dir, test_file), original)
  let (code, out, _) = run(
    ["deepmodules", "prove", "--dir", dir],
    env=path_with([project_cruiser(dir, false, modules=0), standin("npx")]),
  )
  assert_eq(code, 3, msg=out)
  assert_eq(field(out, "typescript"), ["typescript  >=2.0.0 <6.0.0"])
  let (code, out, _) = run(
    ["deepmodules", "prove", "--dir", dir],
    env=path_with([]),
  )
  assert_eq(code, 7, msg=out)
  assert_eq(codes(out), ["no_program"])
  assert_eq(text_of(dir, test_file), original)
  let (code, out, _) = run([
    "deepmodules",
    "prove",
    "--dir",
    project_js(project_scripts),
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["not_ready"])
}

///|
/// Puts the bin `name` in the project `dir`, where its package manager
/// installs it (node_modules/.bin): a shell script running `body`.
async fn project_bin(dir : String, name : String, body : String) -> Unit {
  put(dir, "node_modules/.bin/" + name, "#!/bin/sh\n" + body + "\n")
  @fs.chmod(dir + "/node_modules/.bin/" + name, 0o755)
}

///|
/// An `npx` for the project `dir`, its bins `husky` (whose `init` does as
/// Husky v9's: the `npm test` hook, `prepare: husky`) and `lint-staged`
/// (exiting `lint`) installed.
async fn project_npx(dir : String, lint~ : Int32 = 0) -> String {
  project_bin(
    dir,
    "husky",
    (
      #|mkdir -p .husky/_ && printf 'npm test\n' > .husky/pre-commit
      #|perl -0pi -e 's/"scripts": \{/"scripts": {\n    "prepare": "husky",/' package.json
    ),
  )
  project_bin(dir, "lint-staged", "exit \{lint}")
  standin("npx")
}

///|
async test "precommit setup answers the hook, lint-staged and Prettier files, runs husky init and commits with --write" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([
    (
      "package.json",
      project_scripts.replace(
        old="\"typecheck\": \"tsc --noEmit\",\n    ",
        new="",
      ),
    ),
  ])
  put(dir, "pnpm-lock.yaml", "")
  let (code, out, _) = run(["precommit", "setup", "--dir", dir])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "write"), false)
  assert_eq(field(out, "commands"), ["npx husky init"])
  assert_eq(field(out, "omitted"), ["typecheck"])
  assert_eq(field(out, "hook"), "npx lint-staged\npnpm run test\n")
  assert_false(@fs.exists(dir + "/.husky"))
  let env = path_with([project_npx(dir)])
  env["GIT_AUTHOR_NAME"] = "Fixture"
  env["GIT_AUTHOR_EMAIL"] = "fixture@example.com"
  env["GIT_COMMITTER_NAME"] = "Fixture"
  env["GIT_COMMITTER_EMAIL"] = "fixture@example.com"
  let (code, out, err) = run(
    ["precommit", "setup", "--dir", dir, "--write", "--commit"],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(
    text_of(dir, ".husky/pre-commit"),
    "npx lint-staged\npnpm run test\n",
  )
  assert_true(@fs.can_execute(dir + "/.husky/pre-commit"))
  assert_eq(
    text_of(dir, ".lintstagedrc"),
    "{\n  \"*\": \"prettier --ignore-unknown --write\"\n}\n",
  )
  assert_true(
    text_of(dir, ".prettierrc").contains("\"trailingComma\": \"es5\""),
  )
  assert_true(text_of(dir, "package.json").contains("\"prepare\": \"husky\""))
  assert_eq(
    git(dir, ["log", "-1", "--format=%s"]),
    "Add pre-commit hooks (husky + lint-staged + prettier)\n",
  )
  assert_true(
    items(field(out, "undo")).map(str)[0].contains("reset --soft HEAD~1"),
  )
  // With a Prettier config there, none is written; set up, no init.
  let dir = project_js(project_scripts)
  put(dir, "prettier.config.js", "export default {};\n")
  let (code, out, _) = run(["precommit", "setup", "--dir", dir])
  assert_eq(code, 0)
  assert_false(out.contains(".prettierrc"), msg=out)
}

///|
async test "precommit setup refuses a hook with other text, npx missing, and no package.json" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_js(project_scripts)
  put(dir, ".husky/pre-commit", "make lint\n")
  let (code, out, _) = run(["precommit", "setup", "--dir", dir, "--write"])
  assert_eq(code, 6)
  assert_eq(codes(out), ["would_overwrite"])
  assert_eq(text_of(dir, ".husky/pre-commit"), "make lint\n")
  let dir = project_js(project_scripts)
  let (code, out, _) = run(
    ["precommit", "setup", "--dir", dir, "--write"],
    env=path_with([]),
  )
  assert_eq(code, 7, msg=out)
  assert_eq(codes(out), ["no_program"])
  assert_false(@fs.exists(dir + "/.lintstagedrc"))
  let (code, out, _) = run(["precommit", "setup", "--dir", scratch()])
  assert_eq(code, 5)
  assert_eq(codes(out), ["not_configured"])
}

///|
async test "precommit verify answers each check passed after setup" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_js(project_scripts)
  let env = path_with([project_npx(dir)])
  let (code, out, _) = run(
    ["precommit", "setup", "--dir", dir, "--write"],
    env~,
  )
  assert_eq(code, 0, msg=out)
  let (code, out, err) = run(["precommit", "verify", "--dir", dir], env~)
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(items(field(out, "checks")).map(c => at(c, "ok")), [
    true, true, true, true, true,
  ])
}

///|
async test "precommit verify refuses each missing piece, a failing lint-staged and a missing npx" {
  @scratch.hold()
  defer @scratch.release()
  let dir = project_js(project_scripts)
  let (code, out, _) = run(
    ["precommit", "verify", "--dir", dir],
    env=path_with([]),
  )
  assert_eq(code, 5, msg=out)
  assert_eq(codes(out), [
    "not_configured", "not_configured", "not_configured", "not_configured", "no_program",
  ])
  let env = path_with([project_npx(dir)])
  let (code, _, _) = run(["precommit", "setup", "--dir", dir, "--write"], env~)
  assert_eq(code, 0)
  @fs.chmod(dir + "/.husky/pre-commit", 0o644)
  let (code, out, _) = run(
    ["precommit", "verify", "--dir", dir],
    env=path_with([project_npx(dir, lint=1)]),
  )
  assert_eq(code, 5, msg=out)
  assert_eq(codes(out), ["not_configured", "program_failed"])
}
