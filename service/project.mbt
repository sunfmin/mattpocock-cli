///|
/// The commands of this section: `docs`, `pm`, `deepmodules`, `precommit`.
async fn project_op(op : @core.Op) -> Json {
  let dir = op.value("dir")
  match (op.command, op.verb) {
    ("docs", "links") => project_docs_links(op, dir)
    ("docs", "urls") => project_docs_urls(op, dir)
    ("docs", "coverage") => project_docs_coverage(op, dir)
    ("docs", "crosslinks") => project_docs_crosslinks(op, dir)
    ("docs", "examples") => project_docs_examples(op, dir)
    ("pm", "detect") => project_pm_detect(op, dir)
    ("pm", "add") => project_pm_add(op, dir)
    ("deepmodules", "install") => project_deepmodules_install(op, dir)
    ("deepmodules", "scaffold") => project_deepmodules_scaffold(op, dir)
    ("deepmodules", "prove") => project_deepmodules_prove(op, dir)
    ("precommit", "setup") => project_precommit_setup(op, dir)
    ("precommit", "verify") => project_precommit_verify(dir)
    _ => not_yet(op)
  }
}

///|
/// The docs root `--docs` names under `dir`.
fn project_docs_root(op : @core.Op, dir : String) -> String {
  join(
    dir,
    match op.value("docs") {
      "" => "docs"
      d => d
    },
  )
}

///|
/// The relative paths of every file under `root`, hidden files and
/// `node_modules` left out, sorted.
async fn project_walk(root : String, under : String) -> Array[String] {
  let out = []
  for name in names(join(root, under)) {
    if name == "node_modules" {
      continue
    }
    let rel = if under == "" { name } else { under + "/" + name }
    if is_dir(join(root, rel)) {
      out.append(project_walk(root, rel))
    } else {
      out.push(rel)
    }
  }
  out
}

///|
/// The pages under the docs root and the other files there; and, read as
/// pages or files too, each target outside the root a link names that
/// exists. Refused `unreadable` when the root is no directory.
async fn project_docs_read(
  root : String,
) -> (Array[@core.DocsPage], Array[String]) {
  if !is_dir(root) {
    @core.refuse(
      Unreadable,
      "the docs root `\{root}` is not a directory",
      "give `--docs` the directory the pages live in, under `--dir`",
    )
  }
  let pages = []
  let files = []
  for rel in project_walk(root, "") {
    if @core.docs_is_page(rel) {
      match read_maybe(join(root, rel)) {
        Some(text) => pages.push(@core.DocsPage::{ path: rel, text, })
        None => files.push(rel)
      }
    } else {
      files.push(rel)
    }
  }
  for rel in @core.docs_outside(pages) {
    let full = join(root, rel)
    if @core.docs_is_page(rel) && read_maybe(full) is Some(text) {
      pages.push({ path: rel, text, })
    } else if (@fs.exists(full) catch { _ => false }) {
      files.push(rel)
    }
  }
  (pages, files)
}

///|
/// The pages a check reports on: those under the root.
fn project_own(pages : Array[@core.DocsPage]) -> Array[@core.DocsPage] {
  pages.filter(p => !p.path.has_prefix("../"))
}

///|
/// `docs links`: every internal link and anchor resolves.
async fn project_docs_links(op : @core.Op, dir : String) -> Json {
  let root = project_docs_root(op, dir)
  let (pages, files) = project_docs_read(root)
  let own = project_own(pages)
  let mut links = 0
  for page in own {
    links = links + @core.docs_scan(page.path, page.text).links.length()
  }
  let (broken, faults) = @core.docs_broken(pages, files)
  @core.report(
    {
      "root": Json::string(root),
      "pages": Json::number(own.length().to_double()),
      "links": Json::number(links.to_double()),
      "broken": Json::array(broken),
    },
    faults,
  )
}

///|
/// The path an option names under `dir`, `default` when not given.
fn project_path(
  op : @core.Op,
  dir : String,
  name : String,
  default : String,
) -> String {
  match op.value(name) {
    "" => default
    v => join(dir, v)
  }
}

///|
/// `docs urls`: the regenerated URL list against the committed one.
async fn project_docs_urls(op : @core.Op, dir : String) -> Json {
  let root = project_docs_root(op, dir)
  let (pages, _) = project_docs_read(root)
  let list = project_path(op, dir, "list", join(root, "urls.txt"))
  let redirects_path = project_path(
    op,
    dir,
    "redirects",
    join(root, "redirects.txt"),
  )
  let before = read_maybe(list)
  let committed = match before {
    Some(text) => @core.text_lines(text).filter(l => l.trim() != "")
    None => []
  }
  let now = @core.docs_url_list(pages)
  let redirects = match read_maybe(redirects_path) {
    Some(text) => @core.docs_redirects(text)
    None => []
  }
  let (removed, added, faults) = @core.docs_url_check(committed, now, redirects)
  let extra : Map[String, Json] = {
    "list": Json::string(list),
    "committed": Json::boolean(before is Some(_)),
    "urls": Json::number(now.length().to_double()),
    "added": @core.json_texts(added),
    "removed": @core.json_texts(removed),
  }
  if !faults.is_empty() {
    extra["write"] = Json::boolean(false)
    return @core.report(Json::object(extra), faults)
  }
  let changes = match @core.change_to(list, before, now.join("\n") + "\n") {
    Some(c) => [c]
    None => []
  }
  wrote(changes, op.flag("write"), extra~)
}

///|
/// The public exports `--exports <cmd>` prints or `--exports-file` holds;
/// `None` when neither is given.
async fn project_exports(op : @core.Op, dir : String) -> Array[String]? {
  match (op.value("exports"), op.value("exports-file")) {
    ("", "") => None
    ("", file) => Some(@core.docs_export_names(read_need(file)))
    (command, _) => {
      let ran = program(
        "/bin/sh",
        ["-c", command],
        why="it runs the command that lists the exports",
        dir~,
      )
      if ran.code == 127 {
        @core.refuse(
          NoProgram,
          "`\{command}` cannot be run: \{ran.err.trim(chars="\n ")}",
          "install the tool it runs, or give `--exports-file`",
        )
      }
      Some(@core.docs_export_names(succeeded(ran, command).out))
    }
  }
}

///|
/// The section prefixes `--learn`, `--guides` and `--reference` name.
fn project_section(op : @core.Op, name : String) -> String {
  op.value(name)
}

///|
/// `docs coverage`: the exports against the Reference entries, both ways.
async fn project_docs_coverage(op : @core.Op, dir : String) -> Json {
  let exports = match project_exports(op, dir) {
    Some(x) => x
    None =>
      @core.refuse(
        Usage,
        "`docs coverage` takes `--exports <cmd>` or `--exports-file <file>`",
        "give the command that prints the package's public exports with the language's own tooling, one a line",
      )
  }
  let root = project_docs_root(op, dir)
  let (pages, _) = project_docs_read(root)
  let entries = @core.docs_entries(
    pages,
    project_section(op, "reference"),
    op.count("entry-level", default=2),
  )
  let (missing, stale, faults) = @core.docs_coverage(exports, entries)
  @core.report(
    {
      "exports": Json::number(exports.length().to_double()),
      "entries": Json::number(entries.length().to_double()),
      "missing": @core.json_texts(missing),
      "stale": Json::array(
        stale.map(e => {
          "name": Json::string(e.name),
          "page": Json::string(e.page),
          "line": Json::number(e.line.to_double()),
        }),
      ),
    },
    faults,
  )
}

///|
/// `docs crosslinks`: export mentions link their entries; entries link
/// Learn.
async fn project_docs_crosslinks(op : @core.Op, dir : String) -> Json {
  let root = project_docs_root(op, dir)
  let (pages, _) = project_docs_read(root)
  let entries = @core.docs_entries(
    pages,
    project_section(op, "reference"),
    op.count("entry-level", default=2),
  )
  let exports = match project_exports(op, dir) {
    Some(x) => x
    None => entries.map(e => e.name)
  }
  let (found, faults) = @core.docs_crosslinks(
    pages,
    exports,
    entries,
    project_section(op, "learn"),
    project_section(op, "guides"),
  )
  @core.report(
    {
      "exports": Json::number(exports.length().to_double()),
      "entries": Json::number(entries.length().to_double()),
      "found": Json::array(found),
    },
    faults,
  )
}

///|
/// `docs examples`: every block not marked as not code, written out and
/// checked by the project's own checker.
async fn project_docs_examples(op : @core.Op, dir : String) -> Json {
  let check = op.need("check", "the checker's command")
  let langs = op.values("lang").map(l => l.to_lower())
  if langs.is_empty() {
    @core.refuse(
      Usage,
      "`docs examples` takes `--lang <language>`, once for each checked language",
      "give `--lang ts` (and `--lang tsx`, …): the languages `--check` checks",
    )
  }
  let root = project_docs_root(op, dir)
  let (pages, _) = project_docs_read(root)
  let (examples, skipped, unmarked) = @core.docs_examples(pages, langs)
  if !unmarked.is_empty() {
    raise @core.Refuse(FixedArray::from_array(unmarked))
  }
  let answer : Map[String, Json] = {
    "check": Json::string(check),
    "checked": Json::number(examples.length().to_double()),
    "skipped": Json::number(skipped.to_double()),
    "failed": Json::array([]),
  }
  if examples.is_empty() {
    return Json::object(answer)
  }
  let into = match op.value("into") {
    "" => @fs.tmpdir(prefix="mattpocock-cli-docs-examples-")
    v => {
      let d = join(dir, v)
      @fs.mkdir(d, recursive=true, allow_existing=true)
      d
    }
  }
  let files = examples.map(e => absolute_path(join(into, e.file)))
  let ran = project_check(check, examples, files, dir)
  if ran.code == 127 {
    @core.refuse(
      NoProgram,
      "`\{check}` cannot be run: \{ran.err.trim(chars="\n ")}",
      "install the checker, or put it on PATH",
    )
  }
  if ran.code == 0 {
    return Json::object(answer)
  }
  let said = ran.out + ran.err
  let failed = examples.filter(e => said.contains(e.file))
  answer["failed"] = Json::array(
    failed.map(e => {
      "page": Json::string(e.page),
      "line": Json::number(e.line.to_double()),
      "file": Json::string(e.file),
    }),
  )
  answer["output"] = Json::string(said)
  let faults = if failed.is_empty() {
    [
      @core.Fault::{
        code: ProgramFailed,
        message: "`\{check}` exited \{ran.code} and named no example: \{said.trim(chars="\n ")}",
        fix: "read its output, fix the examples or the command",
      },
    ]
  } else {
    failed.map(e => @core.Fault::{
      code: Found,
      message: "the example at `\{e.page}`:\{e.line} does not check against the current source",
      fix: "fix the example (its folds too), then run the check again",
    })
  }
  @core.report(Json::object(answer), faults)
}

///|
/// Writes each example to its file, runs `check` on them all, and removes
/// them again, whatever happens.
async fn project_check(
  check : String,
  examples : Array[@core.DocsExample],
  files : Array[String],
  dir : String,
) -> Ran {
  let ran : Result[Ran, Error] = Ok(
    {
      for i, e in examples {
        write_whole(files[i], e.text)
      }
      program(
        "/bin/sh",
        ["-c", check + " \"$@\"", "docs-examples"] + files,
        why="it runs the checker",
        dir~,
      )
    },
  ) catch {
    e => Err(e)
  }
  project_remove(files)
  match ran {
    Ok(r) => r
    Err(e) => raise e
  }
}

///|
/// Removes `files`, each only when there; never refuses.
async fn project_remove(files : Array[String]) -> Unit {
  for f in files {
    @fs.remove(f, allow_missing=true) catch {
      _ => ()
    }
  }
}

///|
/// The manager `--manager` names, else the one the lockfiles under `dir`
/// pick: the manager, the lockfiles there, whether it fell back to npm, and
/// whether several lockfiles were there.
async fn project_manager(
  op : @core.Op,
  dir : String,
) -> (String, Array[String], Bool, Bool) {
  if !is_dir(dir) {
    @core.refuse(
      Unreadable,
      "`\{dir}` is not a directory",
      "give `--dir` the project's directory",
    )
  }
  let here = names(dir, hidden=true)
  let present = @core.pm_lockfiles
    .iter()
    .filter(l => here.contains(l.0))
    .map(l => l.0)
    .collect()
  let given = op.value("manager")
  if given != "" {
    let m = op.choice("manager", @core.pm_managers.iter().collect())
    return (m, present, false, false)
  }
  let (m, several) = @core.pm_pick(present)
  (m, present, present.is_empty(), several)
}

///|
/// `pm detect`: the manager and its command forms.
async fn project_pm_detect(op : @core.Op, dir : String) -> Json {
  let (manager, present, fallback, several) = project_manager(op, dir)
  let forms = @core.pm_forms(manager)
  {
    "manager": Json::string(manager),
    "lockfiles": @core.json_texts(present),
    "default": Json::boolean(fallback),
    "ambiguous": Json::boolean(several),
    "add": Json::string(forms.add_dev.join(" ")),
    "add_prod": Json::string(forms.add.join(" ")),
    "run": Json::string(forms.run.join(" ")),
    "exec": Json::string(forms.exec.join(" ")),
    "next": Json::string(
      if several {
        "Several lockfiles are present: confirm the manager with the person, then give it with `--manager`."
      } else {
        "Use these forms for every command the skill runs."
      },
    ),
  }
}

///|
/// The package.json under `dir`: its text and object, refused
/// `not_configured` when there is none.
async fn project_manifest(dir : String) -> (String, Map[String, Json]) {
  match read_maybe(join(dir, "package.json")) {
    Some(text) => (text, @core.pm_package(text))
    None =>
      @core.refuse(
        NotConfigured,
        "no `package.json` in `\{dir}`: it is not a JavaScript project",
        "run it in the project's root, or give `--dir`",
      )
  }
}

///|
/// `pm add`: the packages not yet present, added with the manager.
async fn project_pm_add(op : @core.Op, dir : String) -> Json {
  let specs = op.values("package")
  if specs.is_empty() {
    @core.refuse(
      Usage,
      "`pm add` takes `--package <name>`, once for each package",
      "give each package to add with `--package`",
    )
  }
  let kind = op.value("dep")
  if kind != "" {
    op.choice("dep", ["dev", "prod"]) |> ignore
  }
  let (manager, _, _, _) = project_manager(op, dir)
  let (_, manifest) = project_manifest(dir)
  let present = @core.pm_present(manifest)
  let forms = @core.pm_forms(manager)
  let dev = []
  let prod = []
  let skipped = []
  for spec in specs {
    let name = @core.pm_name(spec)
    if present.contains(name) {
      skipped.push(name)
    } else if (if kind == "" { @core.pm_default_kind(name) } else { kind }) ==
      "prod" {
      prod.push(spec)
    } else {
      dev.push(spec)
    }
  }
  let commands = []
  if !dev.is_empty() {
    commands.push(forms.add_dev + dev)
  }
  if !prod.is_empty() {
    commands.push(forms.add + prod)
  }
  let added = (dev + prod).map(@core.pm_name)
  let write = op.flag("write")
  if write {
    for c in commands {
      succeeded(
        program(c[0], c[1:].to_owned(), why="it installs the packages", dir~),
        c.join(" "),
      )
      |> ignore
    }
  }
  let undo = if added.is_empty() {
    []
  } else {
    [
      "cd \{@core.shell_word(absolute_path(dir))} && " +
      (forms.remove + added).map(@core.shell_word).join(" "),
    ]
  }
  let answer : Map[String, Json] = {
    "manager": Json::string(manager),
    "add": @core.json_texts(added),
    "dev": @core.json_texts(dev),
    "prod": @core.json_texts(prod),
    "present": @core.json_texts(skipped),
    "commands": @core.json_texts(
      commands.map(c => c.map(@core.shell_word).join(" ")),
    ),
    "write": Json::boolean(write),
    "changed": Json::boolean(write && !commands.is_empty()),
    "undo": @core.json_texts(undo),
  }
  if !write && !commands.is_empty() {
    answer["next"] = Json::string(
      "This is a preview: nothing was installed. Run it again with `--write` to run `commands`.",
    )
  }
  Json::object(answer)
}

///|
/// The packages root: `--root`, else what `.dependency-cruiser.cjs` sets,
/// else `src/packages` when `src/` exists, else `packages`.
async fn project_packages_root(op : @core.Op, dir : String) -> String {
  match op.value("root") {
    "" => ()
    root => return root.trim_end(chars="/").to_owned()
  }
  match
    read_maybe(join(dir, ".dependency-cruiser.cjs")).bind(
      @core.deepmodules_config_root,
    ) {
    Some(root) => root
    None => @core.deepmodules_root(is_dir(join(dir, "src")))
  }
}

///|
/// `deepmodules install`: the config, and `lint:boundaries` wired.
async fn project_deepmodules_install(op : @core.Op, dir : String) -> Json {
  let (text, manifest) = project_manifest(dir)
  let existing = names(dir, hidden=true).filter(n => {
    n.has_prefix(".dependency-cruiser.")
  })
  if !existing.is_empty() {
    @core.refuse(
      Conflict,
      "`\{existing[0]}` already exists: this command never overwrites a dependency-cruiser config",
      "merge the four rules and the options of `\{@core.binary} help setup-ts-deep-modules/dependency-cruiser.config.cjs` into it by hand, and tell the person what you added",
    )
  }
  let root = project_packages_root(op, dir)
  let (manager, _, _, _) = project_manager(op, dir)
  let forms = @core.pm_forms(manager)
  let (after, umbrella, other) = @core.deepmodules_scripts(
    manifest,
    root,
    forms.run,
  )
  if other is Some(c) {
    @core.refuse(
      Conflict,
      "the script `lint:boundaries` already runs `\{c}`",
      "ask the person whether to replace it with `depcruise \{root}`; this command never changes it",
    )
  }
  let changes : Array[@core.FileChange] = [
    Create(
      path=join(dir, ".dependency-cruiser.cjs"),
      text=@core.deepmodules_config(root),
    ),
  ]
  match
    @core.change_to(
      join(dir, "package.json"),
      Some(text),
      @core.pm_package_text(after),
    ) {
    Some(c) => changes.push(c)
    None => ()
  }
  let has_cruiser = @core.pm_present(manifest).contains("dependency-cruiser")
  wrote(changes, op.flag("write"), extra={
    "root": Json::string(root),
    "manager": Json::string(manager),
    "umbrella": match umbrella {
      Some(u) => Json::string(u)
      None => Json::null()
    },
    "then": @core.json_texts(
      (if has_cruiser {
        []
      } else {
        [
          "Install dependency-cruiser: `\{@core.command_line(["pm", "add", "--dir", dir, "--package", "dependency-cruiser"])}`.",
        ]
      }) +
      (if umbrella is None {
        [
          "No script runs `tsc` or `typecheck`: tell the person to run `\{(forms.run + ["lint:boundaries"]).join(" ")}` in CI.",
        ]
      } else {
        []
      }),
    ),
  })
}

///|
/// `deepmodules scaffold`: the example package and the packages README.
async fn project_deepmodules_scaffold(op : @core.Op, dir : String) -> Json {
  let root = project_packages_root(op, dir)
  let (manager, _, _, _) = project_manager(op, dir)
  let changes = []
  let faults = []
  for file in @core.deepmodules_scaffold(root, @core.pm_forms(manager).run) {
    let path = join(dir, file.0)
    let before = read_maybe(path)
    if before is Some(t) && t != file.1 {
      faults.push(@core.Fault::{
        code: Conflict,
        message: "`\{file.0}` already exists",
        fix: "the scaffold never overwrites: move it aside, or give `--root` another packages root",
      })
    }
    match @core.change_to(path, before, file.1) {
      Some(c) => changes.push(c)
      None => ()
    }
  }
  if !faults.is_empty() {
    raise @core.Refuse(FixedArray::from_array(faults))
  }
  let agent_file = if @fs.exists(join(dir, "CLAUDE.md")) {
    "CLAUDE.md"
  } else {
    "AGENTS.md"
  }
  let agent_path = join(dir, agent_file)
  let agent_before = read_maybe(agent_path)
  let pointer = @core.deepmodules_pointer(root)
  match agent_before {
    Some(t) if t.contains("\{root}/README.md") => ()
    Some(t) => {
      let base = if t == "" || t.has_suffix("\n") { t } else { t + "\n" }
      changes.push(
        Edit(path=agent_path, before=t, after=base + "\n" + pointer + "\n"),
      )
    }
    None => changes.push(Create(path=agent_path, text=pointer + "\n"))
  }
  wrote(changes, op.flag("write"), extra={
    "root": Json::string(root),
    "pointer": Json::string(agent_file),
    "then": Json::string(
      "Tell the person `\{root}/example/` is a starter template to copy or delete; then prove the rules bite: `\{@core.command_line(["deepmodules", "prove", "--dir", dir])}`.",
    ),
  })
}

///|
/// One run of `lint:boundaries` as `deepmodules prove` answers it.
fn project_run_json(step : String, ran : Ran) -> Json {
  {
    "step": Json::string(step),
    "code": Json::number(ran.code.to_double()),
    "output": Json::string((ran.out + ran.err).trim(chars="\n ").to_owned()),
  }
}

///|
/// `deepmodules prove`: a pass, a fail on a deep import, a pass again; the
/// example test always restored.
async fn project_deepmodules_prove(op : @core.Op, dir : String) -> Json {
  let root = project_packages_root(op, dir)
  let test_rel = "\{root}/example/tests/example.test.ts"
  let test_file = join(dir, test_rel)
  let original = match read_maybe(test_file) {
    Some(t) => t
    None =>
      @core.refuse(
        NotReady,
        "no `\{test_rel}`: the example package is not scaffolded",
        "run `\{@core.command_line(["deepmodules", "scaffold", "--dir", dir, "--write"])}` first",
      )
  }
  let (_, manifest) = project_manifest(dir)
  if !@core.pm_scripts(manifest).iter().any(s => s.0 == "lint:boundaries") {
    @core.refuse(
      NotConfigured,
      "`package.json` has no `lint:boundaries` script",
      "run `\{@core.command_line(["deepmodules", "install", "--dir", dir, "--write"])}` first",
    )
  }
  let (manager, _, _, _) = project_manager(op, dir)
  let forms = @core.pm_forms(manager)
  let line = forms.run + ["lint:boundaries"]
  let lint = async fn() -> Ran {
    program(line[0], line[1:].to_owned(), why="it runs `lint:boundaries`", dir~)
  }
  let clean = lint()
  let deep = project_deep_run(test_file, original, lint)
  let again = lint()
  let faults = []
  if clean.code != 0 {
    faults.push(@core.Fault::{
      code: ProgramFailed,
      message: "`\{line.join(" ")}` fails on the clean example: \{(clean.out + clean.err).trim(chars="\n ")}",
      fix: "fix what it reports, then prove again",
    })
  }
  let deep_said = deep.out + deep.err
  if deep.code == 0 || !deep_said.contains("tests-through-entrypoints") {
    faults.push({
      code: Invalid,
      message: if deep.code == 0 {
        "the deep import `../lib/impl` passed: the rules do not bite"
      } else {
        "the deep import failed, but not with `tests-through-entrypoints`"
      },
      fix: "check `.dependency-cruiser.cjs` sets `PACKAGES_ROOT` to `\{root}` and holds the four rules, then prove again",
    })
  }
  if again.code != 0 {
    faults.push({
      code: ProgramFailed,
      message: "`\{line.join(" ")}` fails after the deep import was reverted",
      fix: "read its output, fix that, then prove again",
    })
  }
  let modules = @core.deepmodules_modules(clean.out + clean.err)
  let typescript = if modules == Some(0) {
    let info = program_maybe(
      forms.exec[0],
      forms.exec[1:].to_owned() + ["depcruise", "--info"],
      dir~,
    )
    let lines = match info {
      Some(r) => @core.deepmodules_typescript(r.out + r.err)
      None => []
    }
    faults.push({
      code: Invalid,
      message: "0 modules cruised: dependency-cruiser cannot parse this project's TypeScript; it supports: \{lines.join("; ")}",
      fix: "use a TypeScript version in that range, then prove again",
    })
    lines
  } else {
    []
  }
  @core.report(
    {
      "root": Json::string(root),
      "runs": Json::array([
        project_run_json("clean", clean),
        project_run_json("deep import", deep),
        project_run_json("reverted", again),
      ]),
      "modules": match modules {
        Some(n) => Json::number(n.to_double())
        None => Json::null()
      },
      "typescript": @core.json_texts(typescript),
      "restored": Json::boolean(read_maybe(test_file) == Some(original)),
    },
    faults,
  )
}

///|
/// Runs `lint` with the deep import added to the example test, which holds
/// `original` again afterwards, whatever happens.
async fn project_deep_run(
  test_file : String,
  original : String,
  lint : async () -> Ran,
) -> Ran {
  let ran : Result[Ran, Error] = Ok(
    {
      write_whole(test_file, @core.deepmodules_deep_import + original)
      lint()
    },
  ) catch {
    e => Err(e)
  }
  write_whole(test_file, original)
  match ran {
    Ok(r) => r
    Err(e) => raise e
  }
}

///|
/// `precommit setup`: husky, the hook, lint-staged and Prettier's config.
async fn project_precommit_setup(op : @core.Op, dir : String) -> Json {
  let write = op.flag("write")
  let commit = op.flag("commit")
  let (manifest_text, manifest) = project_manifest(dir)
  let (manager, present, _, _) = project_manager(op, dir)
  let (hook, omitted) = @core.precommit_hook(
    @core.pm_forms(manager).run,
    @core.pm_scripts(manifest),
  )
  let hook_path = join(dir, ".husky/pre-commit")
  match read_maybe(hook_path) {
    Some(t) if t != hook && !@core.precommit_husky_default(t) =>
      @core.refuse(
        WouldOverwrite,
        "`.husky/pre-commit` is there with other text",
        "merge its lines by hand: this command never overwrites a hook",
      )
    _ => ()
  }
  let top = if commit { Some(repo_top(dir)) } else { None }
  let husky_dir = is_dir(join(dir, ".husky"))
  let prepared = manifest.get("scripts") is Some(Object(s)) &&
    s.get("prepare") is Some(String("husky"))
  let init = !husky_dir || !prepared
  let stage = [".husky", ".lintstagedrc", "package.json"]
  let decide = async fn() -> Array[@core.FileChange] {
    let changes = []
    match read_maybe(hook_path) {
      Some(t) if t == hook => ()
      Some(t) =>
        changes.push(
          @core.FileChange::Edit(path=hook_path, before=t, after=hook),
        )
      None => changes.push(Create(path=hook_path, text=hook))
    }
    match
      @core.change_to(
        join(dir, ".lintstagedrc"),
        read_maybe(join(dir, ".lintstagedrc")),
        @core.precommit_lintstaged,
      ) {
      Some(c) => changes.push(c)
      None => ()
    }
    let now = match read_maybe(join(dir, "package.json")) {
      Some(t) => @core.pm_package(t)
      None => manifest
    }
    if @core.precommit_prettier_config(names(dir, hidden=true), now) is None {
      changes.push(
        Create(path=join(dir, ".prettierrc"), text=@core.precommit_prettierrc),
      )
      if !stage.contains(".prettierrc") {
        stage.push(".prettierrc")
      }
    }
    changes
  }
  let commands = []
  if init {
    commands.push("npx husky init")
  }
  let preview = decide()
  stage.append(present)
  let git_lines = [
    ["git", "add", "--"] + stage,
    ["git", "commit", "-m", @core.precommit_message],
  ]
  if commit {
    commands.append(git_lines.map(c => c.map(@core.shell_word).join(" ")))
  }
  let extra : Map[String, Json] = {
    "manager": Json::string(manager),
    "hook": Json::string(hook),
    "omitted": @core.json_texts(omitted),
    "commands": @core.json_texts(commands),
    "then": Json::string(
      if omitted.is_empty() {
        "Verify: `\{@core.command_line(["precommit", "verify", "--dir", dir])}`."
      } else {
        "Tell the person the hook leaves out \{omitted.map(o => "`" + o + "`").join(" and ")}: package.json has no such script. Then verify: `\{@core.command_line(["precommit", "verify", "--dir", dir])}`."
      },
    ),
  }
  if !write {
    return wrote(preview, false, extra~)
  }
  let init_undo = []
  if init {
    succeeded(
      program("npx", ["husky", "init"], why="it runs `npx husky init`", dir~),
      "npx husky init",
    )
    |> ignore
    if read_maybe(join(dir, "package.json")) != Some(manifest_text) {
      init_undo.push(
        "printf '%s' \{@core.shell_word(manifest_text)} > \{@core.shell_word(absolute_path(join(dir, "package.json")))}",
      )
    }
    if !husky_dir {
      init_undo.push(
        "rm -rf -- \{@core.shell_word(absolute_path(join(dir, ".husky")))}",
      )
    }
  }
  let answer = wrote(decide(), true, extra~)
  if @fs.exists(hook_path) {
    @fs.chmod(hook_path, 0o755)
  }
  guard answer is Object(object) else { return answer }
  let undo = match object.get("undo") {
    Some(Array(lines)) => lines.copy()
    _ => []
  }
  for u in init_undo {
    undo.push(Json::string(u))
  }
  if top is Some(_) {
    for c in git_lines {
      git_out(dir, c[1:].to_owned()) |> ignore
    }
    undo.insert(
      0,
      Json::string(
        "git -C \{@core.shell_word(absolute_path(dir))} reset --soft HEAD~1",
      ),
    )
  }
  object["undo"] = Json::array(undo)
  object["changed"] = Json::boolean(true)
  object["ran"] = @core.json_texts(commands)
  Json::object(object)
}

///|
/// `precommit verify`: setup-pre-commit step 7's checklist.
async fn project_precommit_verify(dir : String) -> Json {
  let (_, manifest) = project_manifest(dir)
  let checks = []
  let faults = []
  let check = fn(
    name : String,
    ok : Bool,
    detail : String,
    fault : @core.Fault,
  ) {
    checks.push(
      Json::object({
        "check": Json::string(name),
        "ok": Json::boolean(ok),
        "detail": Json::string(detail),
      }),
    )
    if !ok {
      faults.push(fault)
    }
  }
  let hook = join(dir, ".husky/pre-commit")
  let hook_ok = @fs.exists(hook) && @fs.can_execute(hook)
  check(
    "hook",
    hook_ok,
    if hook_ok {
      "`.husky/pre-commit` exists and is executable"
    } else if @fs.exists(hook) {
      "`.husky/pre-commit` is not executable"
    } else {
      "no `.husky/pre-commit`"
    },
    {
      code: NotConfigured,
      message: "`.husky/pre-commit` is missing or not executable",
      fix: "run `\{@core.command_line(["precommit", "setup", "--dir", dir, "--write"])}`, or `chmod +x .husky/pre-commit`",
    },
  )
  let lintstaged = @fs.exists(join(dir, ".lintstagedrc"))
  check(
    "lintstagedrc",
    lintstaged,
    if lintstaged {
      "`.lintstagedrc` exists"
    } else {
      "no `.lintstagedrc`"
    },
    {
      code: NotConfigured,
      message: "no `.lintstagedrc`",
      fix: "run `\{@core.command_line(["precommit", "setup", "--dir", dir, "--write"])}`",
    },
  )
  let prepare = match manifest.get("scripts") {
    Some(Object(s)) =>
      match s.get("prepare") {
        Some(String(p)) => p
        _ => ""
      }
    _ => ""
  }
  check("prepare", prepare == "husky", "`prepare` is `\{prepare}`", {
    code: NotConfigured,
    message: "the `prepare` script is `\{prepare}`, not `husky`",
    fix: "run `npx husky init`, or set `\"prepare\": \"husky\"`",
  })
  let prettier = @core.precommit_prettier_config(
    names(dir, hidden=true),
    manifest,
  )
  check(
    "prettier",
    prettier is Some(_),
    match prettier {
      Some(f) => "Prettier config `\{f}`"
      None => "no Prettier config"
    },
    {
      code: NotConfigured,
      message: "no Prettier config",
      fix: "run `\{@core.command_line(["precommit", "setup", "--dir", dir, "--write"])}`",
    },
  )
  match program_maybe("npx", ["lint-staged"], dir~) {
    None =>
      check("lint-staged", false, "`npx` is not on PATH", {
        code: NoProgram,
        message: "`npx` is not on PATH: it runs `npx lint-staged`",
        fix: "install Node.js, or put `npx` on PATH",
      })
    Some(ran) =>
      check(
        "lint-staged",
        ran.code == 0,
        "`npx lint-staged` exited \{ran.code}",
        {
          code: ProgramFailed,
          message: "`npx lint-staged` exited \{ran.code}: \{(ran.err + ran.out).trim(chars="\n ")}",
          fix: "read what it printed, fix that, and verify again",
        },
      )
  }
  @core.report({ "checks": Json::array(checks) }, faults)
}
