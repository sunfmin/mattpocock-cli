///|
/// The help of this section's op commands: `docs`, `pm`, `deepmodules`, `precommit`.
fn project_help() -> Array[(String, @help.CommandHelp)] {
  [
    ("docs", docs_help()),
    ("pm", pm_help()),
    ("deepmodules", deepmodules_help()),
    ("precommit", precommit_help()),
  ]
}

///|
/// The option naming the manager in place of the lockfiles' pick.
let project_manager_arg : @help.Arg = @help.Arg::option(
  "manager",
  help="`npm`, `pnpm`, `yarn` or `bun`: the person's pick, in place of the lockfiles'.",
)

///|
fn docs_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "docs",
    group=by_the_agent,
    text=(
      #|The automated checks of the skill `perfect-docs`, as a generic implementation over a docs site's Markdown (`.md`, `.mdx`) and HTML pages; the project's own tools (its compiler, its export lister) plug in as commands. It also serves `teach`: give `--docs lessons`.
      #|
      #|Pages are every `.md`, `.mdx` and `.html` file under `--docs` (`docs` under `--dir`). A heading's anchor is its `{#id}` when it ends with one, else GitHub's slug of its text; an `id="…"` or `name="…"` in a page is an anchor too (an alias). A page's section is its path's first folder: `--learn` (`learn`), `--guides` (`guides`), `--reference` (`reference`); `reference.md` is in `reference` too. A Reference entry is a heading of `--entry-level` (2) on a Reference page; its name is its `{#id}`, else its text without code marks and a trailing `()`. Fenced code is never read for links.
      #|
      #|- `docs links` (links.md "The link check"): every internal link (`[text](target)`, `[label]: target`, `href="…"`) resolves to a page or file that exists (`a`, `a.md`, `a.mdx`, `a.html`, `a/index.md` are tried), and every `#anchor` to a heading or id of its page. Links leaving the root (`../`) are checked on disk. Answers `{"root", "pages": 3, "links": 12, "broken": [{"page", "line", "target", "why"}]}`; each broken link is `found`, exit 8.
      #|- `docs urls [--list <file>] [--redirects <file>] [--write]` (links.md "The URL list and redirects"): regenerates the list of every page URL (its path without extension; `x/index.md` is `/x/`) and every `page#anchor`, and diffs it against the committed list (`--list`, `<docs>/urls.txt`). A page that left needs a line `<old> <new>` in the redirects file (`--redirects`, `<docs>/redirects.txt`) whose target is listed; an anchor that left needs an alias (`{#old}` or `<a id="old"></a>`) where its page lives now, or, for a deleted export, a line `<page>#<anchor> <parent page>`. Each one without is `found`, exit 8, and nothing is written. Otherwise it answers `{"list", "committed": true, "urls": 40, "added": [...], "removed": [...]}` with the write of the regenerated list: a preview, written with `--write`.
      #|- `docs coverage --exports <cmd> | --exports-file <file>` (reference.md "The coverage check"): the public exports, one name a line (or a JSON list), as the language's own tooling prints them, against the Reference entries, both ways. Answers `{"exports": 4, "entries": 4, "missing": ["createStore"], "stale": [{"name", "page", "line"}]}`; each missing or stale entry is `found`, exit 8.
      #|- `docs crosslinks [--exports <cmd> | --exports-file <file>]` (links.md "Cross-link rules"): in Learn and Guides, every inline-code mention of an export (default: the entries' names) is a link to its entry (`[`createStore`](../reference/api.md#createstore)`), every mention; every Reference entry links at least one Learn heading (a link to a Learn page with an anchor) before its next heading. Answers `{"exports", "entries", "found": [{"page", "line", "name", "why": "unlinked|links elsewhere|no link to Learn"}]}`; each is `found`, exit 8.
      #|- `docs examples --check "<cmd>" --lang <language>… [--into <dir>]` (examples.md "The examples check"): extracts every fenced block. A block marked as not code is skipped: its language is `sh`, `bash`, `zsh`, `shell`, `console`, `terminal`, `shell-session`, `text`, `txt`, `plaintext`, `output`, `pseudo` or `pseudocode`, or its info string holds `no-check`. A block in a `--lang` language is written whole, folds included, to a file of its own (in a temp directory, or `--into` under `--dir` so imports resolve; removed after), and `<cmd> <files…>` runs once in `--dir` (`tsc --noEmit`). Any other block, a block with no language among them, is refused `invalid` before anything runs: mark it. Answers `{"check", "checked": 9, "skipped": 3, "failed": [{"page", "line", "file"}]}`; each failing block (its file named in the checker's output) is `found`, exit 8; a failure naming none is `program_failed`.
      #|
      #|## Refusals
      #|
      #|`found` with what the check found (exit 8); `invalid` for an unmarked block; `unreadable` when `--docs` is no directory; `usage` without `--exports`/`--exports-file` (coverage), `--check` or `--lang` (examples); `no_program` when the checker or the export command cannot be run (exit 127); `program_failed` when the export command fails.
    ),
    args=[
      verbs([
        ("links", "Every internal link and anchor resolves."),
        ("urls", "The URL list against the committed one; redirects."),
        ("coverage", "Every export has an entry; every entry an export."),
        ("crosslinks", "Export mentions link entries; entries link Learn."),
        ("examples", "Every code block checks, unless marked not code."),
      ]),
      dir_arg,
      @help.Arg::option(
        "docs",
        help="The docs root under `--dir`: the pages are every `.md`, `.mdx` and `.html` file under it.",
        default="docs",
      ),
      @help.Arg::option(
        "learn",
        help="The Learn section's folder under the root.",
        default="learn",
      ),
      @help.Arg::option(
        "guides",
        help="The Guides section's folder under the root.",
        default="guides",
      ),
      @help.Arg::option(
        "reference",
        help="The Reference section's folder under the root.",
        default="reference",
      ),
      @help.Arg::option(
        "entry-level",
        help="The heading level of a Reference entry.",
        default="2",
      ),
      @help.Arg::option(
        "exports",
        help="A shell command printing the public exports, one a line, run in `--dir`.",
      ),
      @help.Arg::option(
        "exports-file",
        help="A file holding the public exports, one a line or a JSON list.",
      ),
      @help.Arg::option(
        "check",
        help="The checker's shell command; the example files are appended.",
      ),
      many(
        "lang",
        help="A language the checker checks (`ts`, `tsx`): once for each.",
      ),
      @help.Arg::option(
        "into",
        help="A folder under `--dir` to write the examples into, in place of a temp directory.",
      ),
      @help.Arg::option(
        "list",
        help="The committed URL list, under `--dir`; default `<docs>/urls.txt`.",
      ),
      @help.Arg::option(
        "redirects",
        help="The redirects file, `<from> <to>` a line, under `--dir`; default `<docs>/redirects.txt`.",
      ),
      write_arg,
    ],
  )
}

///|
fn pm_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "pm",
    group=by_the_agent,
    text=(
      #|The package manager of a JavaScript project, as `setup-pre-commit` and `setup-ts-deep-modules` step 1 detect it, and the installs they and `migrate-to-shoehorn` make.
      #|
      #|- `pm detect [--manager <m>]` reads the lockfiles: `pnpm-lock.yaml` (pnpm), `yarn.lock` (yarn), `bun.lockb` (bun), `package-lock.json` (npm), the first present in that order; npm when none is (`default`). Several present is `ambiguous`: confirm with the person and give `--manager`. Answers `{"manager": "pnpm", "lockfiles": ["pnpm-lock.yaml"], "default": false, "ambiguous": false, "add": "pnpm add -D", "add_prod": "pnpm add", "run": "pnpm run", "exec": "pnpm exec"}`.
      #|- `pm add --package <name>… [--dep dev|prod] [--write]` installs the packages `package.json` does not already depend on, with the detected manager; those present are skipped (`present`), so running it again changes nothing. Each is a devDependency, as the skills say, but for `@total-typescript/shoehorn`, which `migrate-to-shoehorn` installs with `npm i`, no `-D`; `--dep` sets the kind for all. Without `--write` it answers the command lines it would run; with it, it runs them. Answers `{"manager", "add": ["husky"], "dev": ["husky"], "prod": [], "present": ["prettier"], "commands": ["npm install -D husky"], "write", "changed", "undo": ["cd /p && npm uninstall husky"]}`.
      #|
      #|## Refusals
      #|
      #|`not_configured` without `package.json` (add); `bad_input` when it is not a JSON object; `unreadable` when `--dir` is no directory; `usage` without `--package`, or for an unknown `--manager` or `--dep`; `no_program` when the manager is not on PATH and `program_failed` when it fails (with `--write`).
    ),
    args=[
      verbs([
        ("detect", "The manager the lockfiles pick, and its command forms."),
        ("add", "Installs the packages not yet present."),
      ]),
      dir_arg,
      project_manager_arg,
      many("package", help="A package to install: once for each."),
      @help.Arg::option(
        "dep",
        help="`dev` or `prod`: the kind of dependency, for every package.",
      ),
      write_arg,
    ],
  )
}

///|
fn deepmodules_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "deepmodules",
    group=by_the_agent,
    text=(
      #|Installs and proves the deep-module rules of the skill `setup-ts-deep-modules`: dependency-cruiser enforcing that a package's root files are its only way in.
      #|
      #|The packages root is `--root`, else the `PACKAGES_ROOT` of `.dependency-cruiser.cjs`, else `src/packages` when `src/` exists, else `packages` (step 1; confirm it with the person when the repo has another obvious convention).
      #|
      #|- `deepmodules install [--root <dir>] [--write]` (steps 1, 3, 4) copies the pinned `dependency-cruiser.config.cjs` to `.dependency-cruiser.cjs` with only `PACKAGES_ROOT` set, adds the script `"lint:boundaries": "depcruise <root>"` to `package.json`, and appends `&& <pm> run lint:boundaries` to the umbrella script: the one whose command already runs `tsc` or `typecheck` (`check`, `ci`, `validate`, `verify` first; never `typecheck` itself). With no umbrella, `then` says to put it in CI. `package.json` is written back with two-space indent. It never touches `tsconfig`. Answers the write and `{"root": "src/packages", "manager", "umbrella": "check" | null, "then": ["Install dependency-cruiser: …"]}`; install it with `pm add --package dependency-cruiser` (step 2).
      #|- `deepmodules scaffold [--root <dir>] [--write]` (steps 5, 7) creates `<root>/example/index.ts` (an entry point delegating to `lib/impl.ts`), `lib/impl.ts`, `tests/example.test.ts` (vitest, importing only `../index`), and `<root>/README.md`: the layout snippet, the four rules a paragraph each, barrels discouraged, how to run `lint:boundaries`. It adds the one-line pointer to the README to `CLAUDE.md`, else `AGENTS.md` (created when neither exists). Answers the write and `{"root", "pointer": "CLAUDE.md", "then"}`.
      #|- `deepmodules prove [--root <dir>]` (step 6) runs `<pm> run lint:boundaries`, which must pass; adds `import { thing } from "../lib/impl"` to the example test and runs it again, which must fail naming `tests-through-entrypoints`; restores the test, always, even when a run errs, and runs it once more, which must pass. When the clean run reports 0 modules cruised it answers the TypeScript lines of `<exec> depcruise --info`. Answers `{"root", "runs": [{"step": "clean|deep import|reverted", "code", "output"}], "modules": 3, "typescript": [], "restored": true}`.
      #|
      #|A write previews without `--write` and answers its `undo`.
      #|
      #|## Refusals
      #|
      #|`conflict` when any `.dependency-cruiser.*` exists (merging into it is yours), when `lint:boundaries` already runs something else, or when a scaffold file exists with other text; `not_configured` without `package.json`, or (prove) without `lint:boundaries`; `not_ready` (prove) before the scaffold; `program_failed` when a run that must pass fails; `invalid` when the deep import does not fail with `tests-through-entrypoints`, or 0 modules were cruised; `no_program` without the manager.
    ),
    args=[
      verbs([
        ("install", "The config and the `lint:boundaries` script."),
        ("scaffold", "The example package and the packages README."),
        ("prove", "A pass, a fail on a deep import, a pass again."),
      ]),
      dir_arg,
      @help.Arg::option("root", help="The packages root, under `--dir`."),
      project_manager_arg,
      write_arg,
    ],
  )
}

///|
fn precommit_help() -> @help.CommandHelp {
  @help.CommandHelp::new(
    "precommit",
    group=by_the_agent,
    text=(
      #|Sets up and verifies the pre-commit hooks of the skill `setup-pre-commit`: Husky, lint-staged running Prettier, typecheck and test. Install the packages first: `pm add --package husky --package lint-staged --package prettier` (step 2).
      #|
      #|- `precommit setup [--commit] [--write]` (steps 3 to 6, 8) runs `npx husky init` (only when `.husky/` or the `prepare: "husky"` script is missing), writes `.husky/pre-commit` as `npx lint-staged`, `<pm> run typecheck`, `<pm> run test` (executable), leaving out each line whose script `package.json` lacks and answering it in `omitted`: tell the person. It replaces the `npm test` hook `husky init` writes, never another. It writes `.lintstagedrc` as `{"*": "prettier --ignore-unknown --write"}`, and `.prettierrc` with the skill's defaults only when no Prettier config exists (`.prettierrc*`, `prettier.config.*`, or a `prettier` key in `package.json`). With `--commit` it stages those files, `package.json` and the lockfile, and commits as `Add pre-commit hooks (husky + lint-staged + prettier)`. Without `--write` it runs nothing and answers the files and `commands`. Answers the write and `{"manager", "hook", "omitted": ["typecheck"], "commands": ["npx husky init"], "ran": [...]}`; `undo` also reverts what `husky init` changed and the commit.
      #|- `precommit verify` (step 7) checks: `.husky/pre-commit` exists and is executable, `.lintstagedrc` exists, `prepare` is `"husky"`, a Prettier config exists, and `npx lint-staged` exits 0. Answers `{"checks": [{"check": "hook|lintstagedrc|prepare|prettier|lint-staged", "ok", "detail"}]}`; each failed check is a fault.
      #|
      #|## Refusals
      #|
      #|`not_configured` without `package.json`, or (verify) for each missing piece; `would_overwrite` for a hook with other text; `bad_input` for a `package.json` that is not JSON; `no_program` without `npx`; `program_failed` when `npx husky init` or `npx lint-staged` fails; `not_a_repo` or `no_git` with `--commit` outside a repository.
    ),
    args=[
      verbs([
        ("setup", "Husky, the hook, lint-staged and Prettier's config."),
        ("verify", "Step 7's checklist."),
      ]),
      dir_arg,
      project_manager_arg,
      @help.Arg::flag(
        "commit",
        help="Stage and commit the setup with the skill's message (with `--write`).",
      ),
      write_arg,
    ],
  )
}
