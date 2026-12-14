///|
/// An environment of `dirs` and git's, with a commit identity: what `branch
/// capture --write` needs to make a commit.
async fn author_env(dirs : Array[String]) -> Map[String, String] {
  let env = path_with(dirs)
  env["GIT_AUTHOR_NAME"] = "Fixture"
  env["GIT_AUTHOR_EMAIL"] = "fixture@example.com"
  env["GIT_COMMITTER_NAME"] = "Fixture"
  env["GIT_COMMITTER_EMAIL"] = "fixture@example.com"
  env
}

///|
async test "review aggregate answers both reports verbatim, and no spec available without one" {
  @scratch.hold()
  defer @scratch.release()
  let standards = file_of("- possible Feature Envy in `pay()`\n")
  let spec = file_of("(a) Missing: refunds.\n")
  let (code, out, err) = run([
    "review", "aggregate", "--standards", standards, "--spec", spec,
  ])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(
    str(field(out, "text")),
    "## Standards\n\n- possible Feature Envy in `pay()`\n\n## Spec\n\n(a) Missing: refunds.\n",
  )
  assert_eq(field(out, "spec"), true)
  // No spec: the Spec axis skipped, and said so.
  let (code, out, _) = run(
    ["review", "aggregate", "--standards", "-"],
    stdin=standards,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(
    str(field(out, "text")),
    "## Standards\n\n- possible Feature Envy in `pay()`\n\n## Spec\n\nno spec available\n",
  )
  assert_eq(field(out, "spec"), false)
}

///|
async test "review aggregate refuses no Standards report, and an empty one" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(["review", "aggregate"])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
  let (code, out, _) = run([
    "review",
    "aggregate",
    "--standards",
    file_of("\n"),
    "--spec",
    file_of(""),
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid", "invalid"])
}

///|
let author_spec : String =
  #|{"Problem Statement": "Customers cannot see their balance.",
  #| "Solution": "Show it on the account page.",
  #| "User Stories": ["As a mobile bank customer, I want to see balance on my accounts, so that I can make better informed decisions about my spending",
  #|                  "2. As an auditor, I want a history of balances, so that I can trace changes"],
  #| "Implementation Decisions": "The Balance module answers it.",
  #| "Testing Decisions": "Through the Balance module's interface.",
  #| "Out of Scope": "Transfers.",
  #| "Further Notes": "None."}

///|
async test "spec assemble answers the template's sections in order, the stories numbered, and writes --out" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, err) = run([
    "spec",
    "assemble",
    "--from",
    file_of(author_spec),
  ])
  assert_eq((code, err), (0, ""), msg=out)
  let body = str(field(out, "body"))
  assert_eq(
    body,
    (
      #|## Problem Statement
      #|
      #|Customers cannot see their balance.
      #|
      #|## Solution
      #|
      #|Show it on the account page.
      #|
      #|## User Stories
      #|
      #|1. As a mobile bank customer, I want to see balance on my accounts, so that I can make better informed decisions about my spending
      #|2. As an auditor, I want a history of balances, so that I can trace changes
      #|
      #|## Implementation Decisions
      #|
      #|The Balance module answers it.
      #|
      #|## Testing Decisions
      #|
      #|Through the Balance module's interface.
      #|
      #|## Out of Scope
      #|
      #|Transfers.
      #|
      #|## Further Notes
      #|
      #|None.
      #|
    ),
  )
  let dir = scratch()
  let (code, out, _) = run([
    "spec",
    "assemble",
    "--from",
    file_of(author_spec),
    "--out",
    dir + "/spec.md",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "write"), false)
  assert_eq(text_of(dir, "spec.md"), "")
  let (code, out, _) = run([
    "spec",
    "assemble",
    "--from",
    file_of(author_spec),
    "--out",
    dir + "/spec.md",
    "--write",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(text_of(dir, "spec.md"), body)
}

///|
async test "spec assemble refuses a missing section, an unknown one and a story out of shape, every fault at once" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(
    ["spec", "assemble"],
    stdin=file_of(
      "{\"Problem Statement\": \"P\", \"Solution\": \"\", \"User Stories\": [\"Users want stuff\"], \"Extras\": \"x\"}",
    ),
  )
  assert_eq(code, 3)
  assert_eq(codes(out), [
    "invalid", "invalid", "invalid", "invalid", "invalid", "invalid", "invalid",
  ])
  let (code, out, _) = run(["spec", "assemble", "--from", file_of("[1]")])
  assert_eq(code, 3)
  assert_eq(codes(out), ["bad_input"])
}

///|
async test "pr assemble answers pr's template filled, optional lines dropped or kept" {
  @scratch.hold()
  defer @scratch.release()
  let input = file_of(
    "{\"summary\": \"```text\\nsubmitForm\\n  createSession\\n```\", \"before\": \"save test fails\", \"after\": \"save test passes\\n(12 ms)\", \"door\": \"two-way\", \"blast_radius\": \"sessions\", \"ramifications\": \"Open sessions reload once.\"}",
  )
  let (code, out, err) = run(["pr", "assemble", "--from", input])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(
    str(field(out, "body")),
    (
      #|## Summary
      #|
      #|```text
      #|submitForm
      #|  createSession
      #|```
      #|
      #|## Evidence
      #|
      #|- **Before:** save test fails
      #|  **After:** save test passes
      #|  (12 ms)
      #|
      #|## Merge Danger
      #|
      #|**Door:** two-way
      #|
      #|**Blast Radius:** sessions
      #|
      #|Open sessions reload once.
      #|
    ),
  )
}

///|
async test "pr assemble refuses a door neither one-way nor two-way, a multi-word blast radius and a missing field" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(
    ["pr", "assemble"],
    stdin=file_of(
      "{\"summary\": \"s\", \"before\": \"b\", \"door\": \"revolving\", \"blast_radius\": \"the whole app\"}",
    ),
  )
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid", "invalid", "invalid"])
  let messages = items(field(out, "faults")).map(f => str(at(f, "message")))
  assert_eq(messages, [
    "`after` is missing", "`door` is `revolving`, not one of one-way, two-way", "`blast_radius` is `the whole app`, not one word",
  ])
}

///|
async test "design prompts answers one prompt per constraint, verbatim, with both vocabularies and the five outputs" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "GLOSSARY.md", shop)
  let brief = file_of("Order intake: src/order/*.ts, in-process.\n")
  let (code, out, err) = run([
    "design", "prompts", "--brief", brief, "--dir", dir,
  ])
  assert_eq((code, err), (0, ""), msg=out)
  let prompts = items(field(out, "prompts"))
  assert_eq(prompts.map(p => str(at(p, "constraint"))), [
    "Minimize the interface: aim for 1–3 entry points max. Maximise leverage per entry point.",
    "Maximise flexibility: support many use cases and extension.", "Optimise for the most common caller: make the default case trivial.",
  ])
  let prompt = str(at(prompts[1], "prompt"))
  assert_true(prompt.contains("Order intake: src/order/*.ts, in-process."))
  assert_true(
    prompt.contains(
      "\"Maximise flexibility: support many use cases and extension.\"",
    ),
  )
  assert_true(prompt.contains("**Seam** _(Michael Feathers)_"))
  assert_true(
    prompt.contains(
      "- **Customer**: A person who places an **Order**. _Avoid_: client, buyer",
    ),
  )
  assert_true(
    prompt.contains("5. Trade-offs: where leverage is high, where it's thin"),
  )
  let (_, out, _) = run(["design", "prompts", "--brief", brief, "--agents", "4"])
  assert_eq(
    items(field(out, "prompts")).map(p => str(at(p, "constraint"))).last(),
    Some("Design around ports & adapters for cross-seam dependencies."),
  )
}

///|
async test "design prompts refuses an empty brief and five agents" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(["design", "prompts", "--brief", file_of(" \n")])
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  let (code, out, _) = run([
    "design",
    "prompts",
    "--brief",
    file_of("b"),
    "--agents",
    "5",
  ])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
async test "architecture hotspots answers the most touched files and directories and the scatter share" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([("src/order/intake.ts", "1"), ("README.md", "r")])
  for i in 0..<3 {
    put(dir, "src/order/intake.ts", "v\{i}")
    put(dir, "src/order/price.ts", "p\{i}")
    git(dir, ["add", "-A"]) |> ignore
    git(dir, ["commit", "-q", "-m", "change \{i}"]) |> ignore
  }
  let (code, out, err) = run(
    ["architecture", "hotspots", "--dir", dir, "--top", "2"],
    env=path_with([]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "commits"), 4)
  assert_eq(field(out, "touches"), 8)
  assert_eq(field(out, "files"), [
    { "path": "src/order/intake.ts", "touches": 4 },
    { "path": "src/order/price.ts", "touches": 3 },
  ])
  assert_eq(field(out, "directories"), [
    { "path": "src/order", "touches": 4 },
    { "path": ".", "touches": 1 },
  ])
  assert_eq(field(out, "scatter"), { "top": 10, "touches": 8, "share": 1 })
  // `--commits` reads only the last ones.
  let (_, out, _) = run(
    ["architecture", "hotspots", "--dir", dir, "--commits", "1"],
    env=path_with([]),
  )
  assert_eq(field(out, "commits"), 1)
}

///|
async test "architecture hotspots refuses a repository with no commits, git missing, and no repository" {
  @scratch.hold()
  defer @scratch.release()
  let empty = scratch()
  git(empty, ["init", "-q", "-b", "main"]) |> ignore
  let (code, out, _) = run(
    ["architecture", "hotspots", "--dir", empty],
    env=path_with([]),
  )
  assert_eq(code, 7, msg=out)
  assert_eq(codes(out), ["empty_change"])
  let (code, out, _) = run(
    ["architecture", "hotspots", "--dir", empty],
    env=isolated([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_git"])
  let (code, out, _) = run(
    ["architecture", "hotspots", "--dir", scratch()],
    env=path_with([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["not_a_repo"])
}

///|
let author_candidates : String =
  #|{"repo": "shop",
  #| "candidates": [{"title": "Collapse the Order intake", "strength": "Worth exploring",
  #|   "category": "ports & adapters", "files": ["src/order/intake.ts", "src/order/price.ts"],
  #|   "problem": "Intake bounces across <4> modules.", "solution": "One deep module.",
  #|   "wins": ["Tests hit one interface", "Pricing stops leaking"],
  #|   "adr": "Contradicts ADR-0007, but worth reopening",
  #|   "before": "<pre class=\"mermaid\">flowchart LR\n A --> B</pre>", "after": "<div class=\"deep\">Order intake</div>"}],
  #| "top": {"candidate": "Collapse the Order intake", "why": "It changes most."}}

///|
async test "architecture report answers the scaffold with each card and the top recommendation, written under TMPDIR" {
  @scratch.hold()
  defer @scratch.release()
  let tmp = scratch()
  let env = path_with([])
  env["TMPDIR"] = tmp + "/"
  let input = file_of(author_candidates)
  let (code, out, err) = run(
    ["architecture", "report", "--from", input, "--dir", scratch()],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  let path = str(field(out, "path"))
  assert_true(path.has_prefix(tmp + "/architecture-review-"), msg=path)
  assert_true(path.has_suffix(".html"))
  assert_false(@fs.exists(path))
  let (code, out, _) = run(
    ["architecture", "report", "--from", input, "--write"],
    env~,
  )
  assert_eq(code, 0, msg=out)
  let html = @fs.read_text(str(field(out, "path")))
  assert_true(html.has_prefix("<!doctype html>"))
  assert_true(html.contains("<title>Architecture review for shop</title>"))
  assert_true(
    html.contains("<script src=\"https://cdn.tailwindcss.com\"></script>"),
  )
  assert_true(
    html.contains(
      "import mermaid from \"https://cdn.jsdelivr.net/npm/mermaid@11/dist/mermaid.esm.min.mjs\";",
    ),
  )
  assert_eq(html.split("<script").count(), 3)
  assert_true(html.contains("<li>dashed line = seam</li>"))
  assert_true(
    html.contains("<article id=\"candidate-collapse-the-order-intake\""),
  )
  assert_true(html.contains("bg-amber-100"), msg="Worth exploring is amber")
  assert_true(html.contains(">ports &amp; adapters</span>"))
  assert_true(html.contains("Intake bounces across &lt;4&gt; modules."))
  assert_true(html.contains("<div class=\"deep\">Order intake</div>"))
  assert_true(html.contains("Contradicts ADR-0007, but worth reopening"))
  assert_true(html.contains("<section id=\"top-recommendation\">"))
  assert_true(html.contains("href=\"#candidate-collapse-the-order-intake\""))
}

///|
async test "architecture report refuses a long win, an unknown badge, a script and a top naming no card, every fault at once" {
  @scratch.hold()
  defer @scratch.release()
  let env = path_with([])
  env["TMPDIR"] = scratch()
  let input = file_of(
    author_candidates
    .replace(old="\"Worth exploring\"", new="\"Maybe\"")
    .replace(old="\"ports & adapters\"", new="\"database\"")
    .replace(
      old="\"Tests hit one interface\"",
      new="\"Tests hit one interface and nothing else\"",
    )
    .replace(
      old="<div class=\\\"deep\\\">",
      new="<script>alert(1)</script><div>",
    )
    .replace(
      old="\"candidate\": \"Collapse the Order intake\"",
      new="\"candidate\": \"Another\"",
    ),
  )
  let (code, out, _) = run(["architecture", "report", "--from", input], env~)
  assert_eq(code, 3, msg=out)
  assert_eq(codes(out), ["invalid", "invalid", "invalid", "invalid", "invalid"])
  assert_eq(@fs.readdir(env["TMPDIR"]), [])
}

///|
async test "file open answers the absolute path, run by the platform's opener" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "report.html", "<p>hi</p>")
  let opener = standin("open")
  let (code, out, err) = run(
    ["file", "open", dir + "/report.html", "--platform", "macos"],
    env=path_with([opener]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "path"), Json::string(dir + "/report.html"))
  assert_eq(field(out, "opened"), true)
  assert_eq(recorded(opener, "open", "calls"), dir + "/report.html\n")
  let linux = standin("xdg-open")
  let (code, out, _) = run(
    ["file", "open", dir + "/report.html", "--platform", "linux"],
    env=path_with([linux]),
  )
  assert_eq(code, 0, msg=out)
  assert_eq(
    field(out, "command"),
    Json::string("xdg-open " + dir + "/report.html"),
  )
  assert_eq(recorded(linux, "xdg-open", "calls"), dir + "/report.html\n")
  let wsl = standin("wslview")
  let env = path_with([wsl])
  env["WSL_DISTRO_NAME"] = "Ubuntu"
  let (code, out, _) = run(["file", "open", dir + "/report.html"], env~)
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "platform"), "wsl")
  assert_eq(recorded(wsl, "wslview", "calls"), dir + "/report.html\n")
}

///|
async test "file open refuses the opener missing, a failing opener and a file not there" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "lesson.html", "<p>hi</p>")
  let (code, out, _) = run(
    ["file", "open", dir + "/lesson.html", "--platform", "linux"],
    env=isolated([scratch()]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
  let broken = path_with([standin("open")])
  broken["TRUEFIT_FAULT"] = "fails"
  let (code, out, _) = run(
    ["file", "open", dir + "/lesson.html", "--platform", "macos"],
    env=broken,
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["program_failed"])
  let (code, out, _) = run(
    ["file", "open", dir + "/gone.html", "--platform", "macos"],
    env=broken,
  )
  assert_eq(code, 6)
  assert_eq(codes(out), ["unreadable"])
}

///|
async test "branch capture answers a preview, then commits onto the throwaway branch without switching, and the push and comment lines" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([("README.md", "shop\n")])
  git(dir, ["remote", "add", "origin", "git@github.com:acme/shop.git"])
  |> ignore
  git(dir, ["checkout", "-q", "-b", "feature"]) |> ignore
  put(dir, "proto/checkout.html", "<p>prototype</p>\n")
  let args = [
    "branch", "capture", "--dir", dir, "--branch", "prototype/checkout-flow", "--path",
    "proto", "--issue", "#12",
  ]
  let objects = git(dir, ["count-objects"])
  let (code, out, err) = run(args, env=author_env([]))
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "commit"), Json::null())
  assert_eq(git(dir, ["branch", "--list", "prototype/*"]), "")
  // A preview writes no object into the repository's store.
  assert_eq(git(dir, ["count-objects"]), objects)
  let (code, out, _) = run(args + ["--write"], env=author_env([]))
  assert_eq(code, 0, msg=out)
  let commit = str(field(out, "commit"))
  assert_eq(field(out, "state"), "new")
  assert_eq(
    git(dir, ["rev-parse", "prototype/checkout-flow"]).trim(chars="\n"),
    commit,
  )
  assert_eq(
    git(dir, ["show", "prototype/checkout-flow:proto/checkout.html"]),
    "<p>prototype</p>\n",
  )
  assert_eq(
    git(dir, ["rev-parse", "prototype/checkout-flow~1"]),
    git(dir, ["rev-parse", "main"]),
  )
  // The person's branch, index and work tree are as they were.
  assert_eq(git(dir, ["branch", "--show-current"]), "feature\n")
  assert_eq(git(dir, ["status", "--short"]), "?? proto/\n")
  let pointer = "The prototype captured on the throwaway branch [`prototype/checkout-flow`](https://github.com/acme/shop/tree/prototype/checkout-flow) (never merged), commit [\{commit}](https://github.com/acme/shop/commit/\{commit})."
  assert_eq(field(out, "pointer"), Json::string(pointer))
  assert_eq(field(out, "commands"), [
    "git push origin prototype/checkout-flow",
    Json::string("gh issue comment 12 --body '" + pointer + "'"),
  ])
  assert_eq(field(out, "undo"), [
    Json::string(
      "git update-ref -d refs/heads/prototype/checkout-flow " + commit,
    ),
  ])
  // Again, the same content: nothing new.
  let (code, out, _) = run(args + ["--write"], env=author_env([]))
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "state"), "same")
  assert_eq(field(out, "changed"), false)
}

///|
async test "branch capture refuses main, a branch with other content, nothing to capture and git missing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = repo([("README.md", "shop\n")])
  put(dir, "research/findings.md", "# Findings\n")
  let base = ["branch", "capture", "--dir", dir, "--path", "research"]
  let (code, out, _) = run(base + ["--branch", "main"], env=author_env([]))
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  let (code, out, _) = run(
    base + ["--branch", "research/pricing", "--write"],
    env=author_env([]),
  )
  assert_eq(code, 0, msg=out)
  put(dir, "research/findings.md", "# Findings, revised\n")
  let (code, out, _) = run(
    base + ["--branch", "research/pricing"],
    env=author_env([]),
  )
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  let (code, out, _) = run(
    [
      "branch", "capture", "--dir", dir, "--path", "README.md", "--branch", "research/none",
    ],
    env=author_env([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["empty_change"])
  let (code, out, _) = run(
    base + ["--branch", "research/pricing", "--base", "nope"],
    env=author_env([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["bad_ref"])
  let (code, out, _) = run(
    base + ["--branch", "research/pricing"],
    env=isolated([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_git"])
}

///|
let author_logic : String =
  #|function reduce(state, action) {
  #|  if (action.type === "pay") {
  #|    if (state.status !== "open") throw new Error("already paid");
  #|    return { ...state, balance: 0, status: "paid" };
  #|  }
  #|  return state;
  #|}

///|
let author_shell : String =
  #|{"title": "Invoice payments", "question": "Can an invoice be paid twice?",
  #| "initial": {"balance": 100, "status": "open"},
  #| "actions": [{"label": "Pay in full", "dispatch": "reduce(state, {type: 'pay'})"}],
  #| "fields": [{"label": "Balance owed", "key": "balance"}, {"label": "Status", "key": "status"}],
  #| "scenarios": [{"name": "Pay twice", "description": "The second payment must be refused.", "steps": ["Pay in full", "Pay in full"]}]}

///|
async test "prototype shell answers the one-file shell around the module, previewed, then written" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let logic = file_of(author_logic)
  let args = [
    "prototype",
    "shell",
    "--module",
    logic,
    "--from",
    file_of(author_shell),
    "--out",
    dir + "/invoice.prototype.html",
  ]
  let (code, out, err) = run(args)
  assert_eq((code, err), (0, ""), msg=out)
  assert_false(@fs.exists(dir + "/invoice.prototype.html"))
  let (code, out, _) = run(args + ["--write"])
  assert_eq(code, 0, msg=out)
  let html = text_of(dir, "invoice.prototype.html")
  assert_true(html.has_prefix("<!doctype html>"))
  assert_true(html.contains("<h1>Invoice payments</h1>"))
  assert_true(
    html.contains("<p class=\"intro\">Can an invoice be paid twice?</p>"),
  )
  assert_true(html.contains(author_logic))
  assert_true(
    html.contains("const INITIAL = {\"balance\":100,\"status\":\"open\"};"),
  )
  assert_true(
    html.contains(
      "{ label: \"Pay in full\", run: (state) => (reduce(state, {type: 'pay'})) },",
    ),
  )
  assert_true(html.contains("\"steps\":[\"Pay in full\",\"Pay in full\"]"))
  assert_true(html.contains("state = structuredClone(INITIAL);"))
  assert_false(html.contains("<script src"))
}

///|
async test "prototype shell refuses a module that reaches the page and a step naming no action, writing nothing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let logic = file_of(
    author_logic +
    "\nfunction paint(s) { document.getElementById(\"x\").innerHTML = s; }\n",
  )
  let (code, out, _) = run([
    "prototype",
    "shell",
    "--module",
    logic,
    "--from",
    file_of(author_shell.replace(old="\"Pay in full\"]", new="\"Refund\"]")),
    "--out",
    dir + "/p.html",
    "--write",
  ])
  assert_eq(code, 3, msg=out)
  assert_eq(codes(out), ["invalid", "invalid"])
  let first = str(at(items(field(out, "faults"))[0], "message"))
  assert_eq(
    first, "the module references the page: `document`, `getElementById`, `innerHTML`. Don't blur the logic and the page",
  )
  assert_false(@fs.exists(dir + "/p.html"))
  let (code, out, _) = run(["prototype", "shell", "--out", dir + "/p.html"])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}
