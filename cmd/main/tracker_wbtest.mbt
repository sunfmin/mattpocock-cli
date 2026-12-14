///|
/// A `gh` answering the reads the tracker tests make: the repo `me/app` of
/// the user `me`, `gh` 2.95 (the stand-in's own version), PR 42, issues 7,
/// 12 (claimed by nobody), 13 (research), 14 (a task), 15 (assigned), 16
/// (closed) and the map 40 with its sub-issues and their native blockers.
async fn tracker_gh() -> String {
  standin("gh", answers=[
    answer("repo view --json nameWithOwner --jq .nameWithOwner", out="me/app\n"),
    answer("api user --jq .login", out="me\n"),
    answer(
      "pr view 42 --json *",
      out="{\"number\":42,\"title\":\"Fix the cart\",\"body\":\"Part of #40\\n\\nFixes it.\",\"state\":\"OPEN\",\"labels\":[{\"name\":\"bug\"}],\"comments\":[{\"author\":{\"login\":\"ann\"},\"body\":\"lgtm\",\"createdAt\":\"2026-01-02\"}],\"author\":{\"login\":\"bob\"},\"createdAt\":\"2026-01-01\",\"updatedAt\":\"2026-01-03\",\"assignees\":[],\"url\":\"https://github.com/me/app/pull/42\"}\n",
    ),
    answer("pr diff 42", out="diff --git a/cart b/cart\n"),
    answer("pr view *", err="no pull requests found\n", exit=1),
    answer(
      "issue view 7 --json number*",
      out="{\"number\":7,\"title\":\"Which store?\",\"body\":\"Blocked by: #3, #4\\n\\nThe question.\",\"state\":\"OPEN\",\"labels\":[{\"name\":\"wayfinder:grilling\"}],\"comments\":[],\"author\":{\"login\":\"bob\"},\"createdAt\":\"a\",\"updatedAt\":\"b\",\"assignees\":[],\"url\":\"u7\"}\n",
    ),
    answer(
      "issue view 7 --json blockedBy",
      err="unknown field blockedBy\n",
      exit=1,
    ),
    answer("issue view 40 --json title --jq .title", out="The spec\n"),
    answer(
      "issue view 12 --json assignees,labels,state",
      out="{\"assignees\":[],\"labels\":[{\"name\":\"wayfinder:grilling\"}],\"state\":\"OPEN\"}\n",
    ),
    answer(
      "issue view 13 --json assignees,labels,state",
      out="{\"assignees\":[],\"labels\":[{\"name\":\"wayfinder:research\"}],\"state\":\"OPEN\"}\n",
    ),
    answer(
      "issue view 14 --json assignees,labels,state",
      out="{\"assignees\":[],\"labels\":[{\"name\":\"wayfinder:task\"}],\"state\":\"OPEN\"}\n",
    ),
    answer(
      "issue view 15 --json assignees,labels,state",
      out="{\"assignees\":[{\"login\":\"ann\"}],\"labels\":[],\"state\":\"OPEN\"}\n",
    ),
    answer("issue view 42 --json state --jq .state", out="OPEN\n"),
    answer("issue view 16 --json state --jq .state", out="CLOSED\n"),
    answer("issue view 12 --json body --jq .body", out="The question.\n"),
    answer(
      "issue view 99 --json number,title,state,assignees,body",
      out="{\"number\":99,\"title\":\"Outside\",\"state\":\"OPEN\",\"assignees\":[],\"body\":\"\"}\n",
    ),
    answer(
      "api repos/me/app/issues/40/sub_issues?per_page=100",
      out="[{\"number\":11,\"title\":\"A\",\"state\":\"closed\",\"assignees\":[],\"body\":\"\"},{\"number\":12,\"title\":\"B\",\"state\":\"open\",\"assignees\":[{\"login\":\"ann\"}],\"body\":\"\"},{\"number\":13,\"title\":\"C\",\"state\":\"open\",\"assignees\":[],\"body\":\"Blocked by: #99\"}]\n",
    ),
    answer(
      "api repos/me/app/issues/12/dependencies/blocked_by",
      out="[{\"number\":11,\"title\":\"A\",\"state\":\"closed\"}]\n",
    ),
    answer("api repos/me/app/issues/*/dependencies/blocked_by", out="[]\n"),
    answer("api repos/me/app/issues/41/sub_issues?per_page=100", out="[]\n"),
    answer("issue view 41 --json body --jq .body", out="No children here.\n"),
    answer("api repos/me/app/issues/10 --jq .id", out="1010\n"),
    answer("api repos/me/app/issues/11 --jq .id", out="1011\n"),
    answer("api repos/me/app/issues/12 --jq .id", out="1012\n"),
  ])
}

///|
/// A tickets list: `t2` is blocked by `t1` though listed first.
let tracker_tickets : String =
  #|{"kind": "mattpocock-cli.tickets", "version": 1, "tickets": [
  #|  {"id": "t2", "title": "Pay", "what": "A shopper pays.", "acceptance": ["Paid"], "blocked_by": ["t1"]},
  #|  {"id": "t1", "title": "Cart", "what": "A shopper fills a cart.", "acceptance": ["Filled"]}
  #|]}

///|
/// A repository configured for `tracker`, with `docs/agents/issue-tracker.md`.
async fn tracker_repo(tracker : String) -> String {
  configured(tracker, labels="wontfix=rejected")
}

///|
/// A local tracker's repository holding the effort `eff` with tickets 01
/// (open) and 02 (open, a grilling question).
async fn tracker_local() -> String {
  let dir = tracker_repo("local")
  put(dir, ".scratch/eff/issues/01-cart.md", "# 01: Cart\n\nThe cart.\n")
  put(
    dir, ".scratch/eff/issues/02-pay.md", "# 02: Pay\n\nType: grilling\n\nThe question.\n",
  )
  dir
}

///|
async test "tracker read answers a GitHub PR with its diff, an issue with its blockers, and a local ticket" {
  @scratch.hold()
  defer @scratch.release()
  let dir = tracker_repo("github")
  let env = path_with([tracker_gh()])
  let (code, out, err) = run(
    ["tracker", "read", "--dir", dir, "--id", "#42"],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "kind"), "pr")
  assert_eq(field(out, "title"), "Fix the cart")
  assert_eq(field(out, "author"), "bob")
  assert_eq(field(out, "labels"), ["bug"])
  assert_eq(field(out, "part_of"), "#40")
  assert_eq(field(out, "diff"), "diff --git a/cart b/cart")
  assert_eq(field(out, "comments"), [
    { "author": "ann", "body": "lgtm", "created": "2026-01-02" },
  ])
  // Not a PR: read as the issue, its blockers from its `Blocked by:` line.
  let (code, out, _) = run(["tracker", "read", "--dir", dir, "--id", "7"], env~)
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "kind"), "issue")
  assert_eq(field(out, "type"), "grilling")
  assert_eq(field(out, "blockers"), [
    { "id": "#3", "state": null },
    { "id": "#4", "state": null },
  ])
  assert_eq(field(out, "diff"), null)
  // GitLab: the issue, its notes (system notes left out), its blocking links.
  let glab = standin("glab", answers=[
    answer(
      "issue view 5 -F json",
      out="{\"iid\":5,\"title\":\"Y\",\"description\":\"Part of #2\",\"state\":\"opened\",\"labels\":[\"wayfinder:task\"],\"author\":{\"username\":\"cy\"},\"created_at\":\"c\",\"updated_at\":\"u\",\"assignees\":[],\"web_url\":\"w\"}\n",
    ),
    answer(
      "api projects/:id/issues/5/notes*",
      out="[{\"body\":\"added label\",\"system\":true,\"author\":{\"username\":\"cy\"}},{\"body\":\"Why?\",\"system\":false,\"author\":{\"username\":\"di\"},\"created_at\":\"d\"}]\n",
    ),
    answer(
      "api projects/:id/issues/5/links",
      out="[{\"iid\":4,\"state\":\"opened\",\"link_type\":\"is_blocked_by\"},{\"iid\":2,\"state\":\"opened\",\"link_type\":\"relates_to\"}]\n",
    ),
  ])
  let (code, out, _) = run(
    ["tracker", "read", "--dir", tracker_repo("gitlab"), "--id", "5"],
    env=path_with([glab]),
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "type"), "task")
  assert_eq(field(out, "author"), "cy")
  assert_eq(field(out, "part_of"), "#2")
  assert_eq(field(out, "comments"), [
    { "author": "di", "body": "Why?", "created": "d" },
  ])
  assert_eq(field(out, "blockers"), [{ "id": "#4", "state": "opened" }])
  // A local ticket, by its number under the feature.
  let dir = tracker_local()
  let (code, out, _) = run([
    "tracker", "read", "--dir", dir, "--feature", "eff", "--id", "2",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "title"), "Pay")
  assert_eq(field(out, "type"), "grilling")
}

///|
async test "tracker read refuses no tracker, gh missing, a placeholder and a number neither PR nor issue" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(["tracker", "read", "--dir", scratch(), "--id", "1"])
  assert_eq(code, 5)
  assert_eq(codes(out), ["not_configured"])
  let dir = tracker_repo("github")
  let (code, out, _) = run(
    ["tracker", "read", "--dir", dir, "--id", "42"],
    env=path_with([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
  let env = path_with([tracker_gh()])
  let (code, out, _) = run(
    ["tracker", "read", "--dir", dir, "--id", "#<n>"],
    env~,
  )
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  let (code, out, _) = run(
    ["tracker", "read", "--dir", dir, "--id", "404"],
    env~,
  )
  assert_eq(code, 5)
  assert_eq(codes(out), ["no_such_id"])
}

///|
async test "tracker publish answers the gh lines of a batch, blockers first, under its parent, and writes a local file" {
  @scratch.hold()
  defer @scratch.release()
  let dir = tracker_repo("github")
  let env = path_with([tracker_gh()])
  let (code, out, err) = run(
    [
      "tracker",
      "publish",
      "--dir",
      dir,
      "--from",
      file_of(tracker_tickets),
      "--parent",
      "40",
      "--label",
      "ready-for-agent",
    ],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "repo"), "me/app")
  let issues = items(field(out, "issues"))
  assert_eq(issues.map(i => at(i, "id")), ["t1", "t2"])
  let first = str(at(issues[0], "command"))
  assert_true(
    first.has_prefix("gh issue create --repo me/app --title Cart --body "),
    msg=first,
  )
  assert_true(first.contains("## Parent\n\nThe spec #40\n\n"), msg=first)
  assert_true(
    first.contains("## Acceptance criteria\n\n- [ ] Filled"),
    msg=first,
  )
  assert_true(
    first.has_suffix("--label ready-for-agent --parent 40"),
    msg=first,
  )
  // GitLab needs no read to publish: no glab on PATH.
  let (code, out, _) = run(
    [
      "tracker",
      "publish",
      "--dir",
      tracker_repo("gitlab"),
      "--title",
      "Map",
      "--body",
      file_of("Notes"),
      "--label",
      "wayfinder:map",
    ],
    env=path_with([]),
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "commands"), [
    "glab issue create --title Map --description Notes --label wayfinder:map",
  ])
  // Local: the next numbered file, previewed, then written.
  let dir = tracker_local()
  let args = [
    "tracker",
    "publish",
    "--dir",
    dir,
    "--feature",
    "eff",
    "--title",
    "Ship it",
    "--body",
    file_of("How?"),
    "--label",
    "wayfinder:task",
  ]
  let (code, out, _) = run(args)
  assert_eq(code, 0, msg=out)
  assert_eq(text_of(dir, ".scratch/eff/issues/03-ship-it.md"), "")
  let (code, out, _) = run(args + ["--write"])
  assert_eq(code, 0, msg=out)
  assert_eq(
    text_of(dir, ".scratch/eff/issues/03-ship-it.md"),
    "# 03: Ship it\n\nType: task\n\nHow?\n",
  )
}

///|
async test "tracker publish refuses an unconfirmed repo, mattpocock/skills, gh missing and a batch on a local tracker" {
  @scratch.hold()
  defer @scratch.release()
  let dir = tracker_repo("github")
  let other = standin("gh", answers=[
    answer("repo view*", out="acme/app\n"),
    answer("api user*", out="me\n"),
    answer("*"),
  ])
  let args = [
    "tracker",
    "publish",
    "--dir",
    dir,
    "--title",
    "T",
    "--body",
    file_of("B"),
  ]
  let (code, out, _) = run(args, env=path_with([other]))
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  assert_true(out.contains("--confirm-repo acme/app"), msg=out)
  let (code, out, _) = run(
    args + ["--confirm-repo", "acme/app"],
    env=path_with([other]),
  )
  assert_eq(code, 0, msg=out)
  let skills = standin("gh", answers=[
    answer("repo view*", out="mattpocock/skills\n"),
    answer("api user*", out="me\n"),
    answer("*"),
  ])
  let (code, out, _) = run(
    args + ["--confirm-repo", "mattpocock/skills"],
    env=path_with([skills]),
  )
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  let (code, out, _) = run(args, env=path_with([]))
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
  let (code, out, _) = run([
    "tracker",
    "publish",
    "--dir",
    tracker_local(),
    "--feature",
    "eff",
    "--from",
    file_of(tracker_tickets),
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
}

///|
async test "tracker link answers native edges and sub-issues, the REST calls on an older gh, and writes local Blocked by lines" {
  @scratch.hold()
  defer @scratch.release()
  let dir = tracker_repo("github")
  let env = path_with([tracker_gh()])
  let (code, out, err) = run(
    [
      "tracker",
      "link",
      "--dir",
      dir,
      "--from",
      file_of(tracker_tickets),
      "--ids",
      "t1=10,t2=12",
      "--parent",
      "40",
    ],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "method"), "native")
  assert_eq(field(out, "commands"), [
    "gh issue edit 12 --add-blocked-by 10", "gh issue edit 40 --add-sub-issue 10",
    "gh issue edit 40 --add-sub-issue 12",
  ])
  let (code, out, _) = run(
    ["tracker", "link", "--dir", dir, "--edge", "12=10,11", "--method", "api"],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "commands"), [
    "gh api --method POST repos/me/app/issues/12/dependencies/blocked_by -F issue_id=1010",
    "gh api --method POST repos/me/app/issues/12/dependencies/blocked_by -F issue_id=1011",
  ])
  let (code, out, _) = run(
    ["tracker", "link", "--dir", dir, "--edge", "12=10", "--method", "text"],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "commands"), [
    "gh issue edit 12 --body 'Blocked by: #10\n\nThe question.'",
  ])
  // GitLab's native link is a quick-action note: no glab read needed.
  let (code, out, _) = run(
    ["tracker", "link", "--dir", tracker_repo("gitlab"), "--edge", "5=3,4"],
    env=path_with([]),
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "commands"), [
    "glab issue note 5 --message '/blocked_by #3 #4'",
  ])
  let dir = tracker_local()
  let (code, out, _) = run([
    "tracker", "link", "--dir", dir, "--feature", "eff", "--edge", "2=1", "--write",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(
    text_of(dir, ".scratch/eff/issues/02-pay.md"),
    "# 02: Pay\n\nType: grilling\nBlocked by: 01\n\nThe question.\n",
  )
}

///|
async test "tracker link refuses a placeholder, the parent as a child, nothing to link and gh missing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = tracker_repo("github")
  let env = path_with([tracker_gh()])
  let (code, out, _) = run(
    ["tracker", "link", "--dir", dir, "--edge", "12=#<n>"],
    env~,
  )
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  assert_true(out.contains("placeholder"), msg=out)
  let (code, out, _) = run(
    ["tracker", "link", "--dir", dir, "--parent", "40", "--edge", "40=12"],
    env~,
  )
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  let (code, out, _) = run(["tracker", "link", "--dir", dir], env~)
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
  let (code, out, _) = run(
    ["tracker", "link", "--dir", dir, "--edge", "12=10"],
    env=path_with([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
}

///|
async test "tracker comment answers the triage disclaimer first, without gh, and appends to a local ticket" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, err) = run(
    [
      "tracker",
      "comment",
      "--dir",
      tracker_repo("github"),
      "--id",
      "42",
      "--body",
      file_of("Needs a repro."),
      "--triage",
    ],
    env=path_with([]),
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "commands"), [
    "gh issue comment 42 --body '> *This was generated by AI during triage.*\n\nNeeds a repro.'",
  ])
  let dir = tracker_local()
  let (code, out, _) = run([
    "tracker",
    "comment",
    "--dir",
    dir,
    "--feature",
    "eff",
    "--id",
    "01",
    "--body",
    file_of("Seen."),
    "--write",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(
    text_of(dir, ".scratch/eff/issues/01-cart.md"),
    "# 01: Cart\n\nThe cart.\n\n## Comments\n\nSeen.\n",
  )
}

///|
async test "tracker comment refuses an empty body, a disclaimer not first, and a missing local ticket" {
  @scratch.hold()
  defer @scratch.release()
  let dir = tracker_repo("github")
  let (code, out, _) = run([
    "tracker",
    "comment",
    "--dir",
    dir,
    "--id",
    "42",
    "--body",
    file_of("\n"),
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), ["bad_input"])
  let (code, out, _) = run([
    "tracker",
    "comment",
    "--dir",
    dir,
    "--id",
    "42",
    "--triage",
    "--body",
    file_of("Hi.\n\n> *This was generated by AI during triage.*"),
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  let (code, out, _) = run([
    "tracker",
    "comment",
    "--dir",
    tracker_local(),
    "--feature",
    "eff",
    "--id",
    "9",
    "--body",
    file_of("x"),
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["no_such_id"])
}

///|
async test "tracker close answers the comment, the role's label, then the close, none on a closed issue, and resolves a local ticket" {
  @scratch.hold()
  defer @scratch.release()
  let dir = tracker_repo("github")
  let env = path_with([tracker_gh()])
  let body = file_of("Out of scope.")
  let (code, out, err) = run(
    [
      "tracker", "close", "--dir", dir, "--id", "42", "--body", body, "--role", "wontfix",
    ],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "commands"), [
    "gh issue comment 42 --body 'Out of scope.'", "gh issue edit 42 --add-label rejected",
    "gh issue close 42",
  ])
  let (code, out, _) = run(
    ["tracker", "close", "--dir", dir, "--id", "16", "--body", body],
    env~,
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "already_closed"), true)
  assert_eq(field(out, "commands"), [
    "gh issue comment 16 --body 'Out of scope.'",
  ])
  let dir = tracker_local()
  let (code, out, _) = run([
    "tracker",
    "close",
    "--dir",
    dir,
    "--feature",
    "eff",
    "--id",
    "1",
    "--body",
    file_of("Done."),
    "--write",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(
    text_of(dir, ".scratch/eff/issues/01-cart.md"),
    "# 01: Cart\n\nStatus: resolved\n\nThe cart.\n\n## Comments\n\nDone.\n",
  )
}

///|
async test "tracker close refuses gh missing, an unknown role and no body" {
  @scratch.hold()
  defer @scratch.release()
  let dir = tracker_repo("github")
  let body = file_of("Bye.")
  let (code, out, _) = run(
    ["tracker", "close", "--dir", dir, "--id", "42", "--body", body],
    env=path_with([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
  let (code, out, _) = run(
    [
      "tracker", "close", "--dir", dir, "--id", "42", "--body", body, "--role", "nope",
    ],
    env=path_with([tracker_gh()]),
  )
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
  let (code, out, _) = run(["tracker", "close", "--dir", dir, "--id", "42"])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
async test "tracker claim answers the assign line and records the claim, research claims beside it" {
  @scratch.hold()
  defer @scratch.release()
  let dir = tracker_repo("github")
  let env = path_with([tracker_gh()])
  let claim = fn(n : String) {
    ["tracker", "claim", "--dir", dir, "--id", n, "--session", "s1", "--write"]
  }
  let (code, out, err) = run(claim("12"), env~)
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "commands"), ["gh issue edit 12 --add-assignee @me"])
  assert_eq(field(out, "type"), "grilling")
  let record = env["HOME"] + "/.local/state/mattpocock-cli/claims/s1.json"
  assert_eq(field(out, "record"), Json::string(record))
  // A research ticket may be claimed beside it; the same claim again is a no-op.
  let (code, out, _) = run(claim("13"), env~)
  assert_eq(code, 0, msg=out)
  let (code, out, _) = run(claim("12"), env~)
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "changes"), [])
  let saved = @json.parse(@fs.read_text(record))
  assert_eq(at(saved, "claims"), [
    { "id": "#12", "type": "grilling" },
    { "id": "#13", "type": "research" },
  ])
  // Locally the claim is the file's Status line.
  let dir = tracker_local()
  let (code, out, _) = run(
    [
      "tracker", "claim", "--dir", dir, "--feature", "eff", "--id", "02", "--session",
      "s2", "--write",
    ],
    env=path_with([]),
  )
  assert_eq(code, 0, msg=out)
  assert_eq(
    text_of(dir, ".scratch/eff/issues/02-pay.md"),
    "# 02: Pay\n\nType: grilling\nStatus: claimed\n\nThe question.\n",
  )
}

///|
async test "tracker claim refuses an assigned ticket, a second claim in a session, and gh missing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = tracker_repo("github")
  let env = path_with([tracker_gh()])
  let claim = fn(n : String) {
    ["tracker", "claim", "--dir", dir, "--id", n, "--session", "s1", "--write"]
  }
  let (code, out, _) = run(claim("15"), env~)
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  assert_true(out.contains("already assigned to ann"), msg=out)
  let (code, out, _) = run(claim("12"), env~)
  assert_eq(code, 0, msg=out)
  let (code, out, _) = run(claim("14"), env~)
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  assert_true(out.contains("already claimed `#12`"), msg=out)
  let (code, out, _) = run(claim("12"), env=path_with([]))
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
}

///|
async test "tracker export answers GitHub sub-issues with their blockers and local tickets, as tickets ready reads them" {
  @scratch.hold()
  defer @scratch.release()
  let dir = tracker_repo("github")
  let env = path_with([tracker_gh()])
  let (code, out, err) = run(
    ["tracker", "export", "--dir", dir, "--id", "40", "--write"],
    env~,
  )
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "tickets"), [
    { "id": "#11", "title": "A", "status": "done" },
    { "id": "#12", "title": "B", "status": "claimed", "blocked_by": ["#11"] },
    { "id": "#13", "title": "C", "status": "open", "blocked_by": ["#99"] },
    { "id": "#99", "title": "Outside", "status": "open" },
  ])
  let path = str(field(out, "path"))
  assert_true(path.has_suffix("/.scratch/issue-40/tickets.json"), msg=path)
  let (code, out, _) = run(["tickets", "ready", path])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "ready"), [{ "id": "#99", "title": "Outside" }])
  // GitLab: the map's relates_to links, their is_blocked_by links.
  let glab = standin("glab", answers=[
    answer(
      "api projects/:id/issues/5/links",
      out="[{\"iid\":6,\"title\":\"X\",\"state\":\"opened\",\"assignees\":[],\"link_type\":\"relates_to\"},{\"iid\":7,\"title\":\"Y\",\"state\":\"opened\",\"assignees\":[],\"link_type\":\"relates_to\"}]\n",
    ),
    answer(
      "api projects/:id/issues/7/links",
      out="[{\"iid\":6,\"title\":\"X\",\"state\":\"opened\",\"link_type\":\"is_blocked_by\"}]\n",
    ),
    answer("*", out="[]\n"),
  ])
  let (code, out, _) = run(
    ["tracker", "export", "--dir", tracker_repo("gitlab"), "--id", "5"],
    env=path_with([glab]),
  )
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "tickets"), [
    { "id": "#6", "title": "X", "status": "open" },
    { "id": "#7", "title": "Y", "status": "open", "blocked_by": ["#6"] },
  ])
  // Local: the effort's files, the Blocked by and Status lines.
  let dir = tracker_local()
  put(
    dir, ".scratch/eff/issues/02-pay.md", "# 02: Pay\n\n**Blocked by:** 01: Cart\n\n**Status:** claimed\n",
  )
  let (code, out, _) = run([
    "tracker", "export", "--dir", dir, "--feature", "eff",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(field(out, "tickets"), [
    { "id": "01", "title": "Cart", "status": "open" },
    { "id": "02", "title": "Pay", "status": "claimed", "blocked_by": ["01"] },
  ])
}

///|
async test "tracker export refuses a map with no children, glab missing, and an effort with no tickets" {
  @scratch.hold()
  defer @scratch.release()
  let (code, out, _) = run(
    ["tracker", "export", "--dir", tracker_repo("github"), "--id", "41"],
    env=path_with([tracker_gh()]),
  )
  assert_eq(code, 5)
  assert_eq(codes(out), ["no_such_id"])
  let (code, out, _) = run(
    ["tracker", "export", "--dir", tracker_repo("gitlab"), "--id", "5"],
    env=path_with([]),
  )
  assert_eq(code, 7)
  assert_eq(codes(out), ["no_program"])
  let (code, out, _) = run([
    "tracker",
    "export",
    "--dir",
    tracker_repo("local"),
    "--feature",
    "none",
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["no_such_id"])
}
