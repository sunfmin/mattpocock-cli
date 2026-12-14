///|
/// A file holding `text`, for a command reading its input from one.
async fn file_of(text : String) -> String {
  let dir = scratch()
  put(dir, "in.txt", text)
  dir + "/in.txt"
}

///|
let shop : String =
  #|# Ordering
  #|
  #|Receives and tracks orders.
  #|
  #|## Language
  #|
  #|**Order**:
  #|A purchase a **Customer** makes.
  #|_Avoid_: Purchase, transaction
  #|
  #|**Customer**:
  #|A person who places an **Order**.
  #|_Avoid_: client, buyer

///|
async test "context find answers a map's contexts and the ADRs with their titles, ranked by area" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(
    dir, "GLOSSARY-MAP.md", "# Glossary Map\n\n## Contexts\n\n- [Ordering](./src/ordering/GLOSSARY.md): takes orders\n- [Billing](./src/billing/GLOSSARY.md): invoices\n",
  )
  put(dir, "src/ordering/GLOSSARY.md", shop)
  put(dir, "docs/adr/0001-event-sourced.md", "# Event-sourced orders\n\nWhy.\n")
  put(dir, "src/billing/docs/adr/0001-stripe.md", "# Pay through Stripe\n")
  let (code, out, err) = run([
    "context", "find", "--dir", dir, "--area", "src/billing/invoice.ts",
  ])
  assert_eq((code, err), (0, ""))
  assert_eq(field(out, "layout"), "multi")
  assert_eq(field(out, "contexts"), [
    {
      "name": "Ordering",
      "glossary": "src/ordering/GLOSSARY.md",
      "what": "takes orders",
      "exists": true,
    },
    {
      "name": "Billing",
      "glossary": "src/billing/GLOSSARY.md",
      "what": "invoices",
      "exists": false,
    },
  ])
  assert_eq(field(out, "adrs"), [
    {
      "path": "docs/adr/0001-event-sourced.md",
      "title": "Event-sourced orders",
    },
    {
      "path": "src/billing/docs/adr/0001-stripe.md",
      "title": "Pay through Stripe",
    },
  ])
  assert_eq(field(out, "relevant"), [
    "src/billing/GLOSSARY.md", "src/billing/docs/adr", "src/ordering/GLOSSARY.md",
    "docs/adr",
  ])
  // Nothing there: nothing about it, and a lazy start.
  let (_, out, _) = run(["context", "find", "--dir", scratch()])
  assert_eq(field(out, "layout"), "none")
  assert_eq(field(out, "adrs"), [])
}

///|
async test "context find refuses a verb it does not have: usage, exit 2" {
  let (code, out, _) = run(["context", "list"])
  assert_eq(code, 2)
  assert_eq(codes(out), ["usage"])
}

///|
async test "vocab check answers a text in the canonical terms with no hit" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "GLOSSARY.md", shop)
  let (code, out, err) = run([
    "vocab", "check", "--dir", dir, "--text", "A deep module puts a Customer's Order behind a small interface.",
  ])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "hits"), [])
}

///|
async test "vocab check refuses the avoided words and a miscased term, every hit at once: found, exit 8" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "GLOSSARY.md", shop)
  let text = file_of(
    "The service layer calls the API.\n```\nservice ignored in code\n```\nThe client sent an oRDER.\nOne dispatcher per factory.\n",
  )
  let (code, out, _) = run([
    "vocab", "check", text, "--dir", dir, "--terms", "software-factory",
  ])
  assert_eq(code, 8)
  assert_eq(codes(out), ["found"])
  let hits = items(field(out, "hits")).map(h => {
    (str(at(h, "word")), str(at(h, "canonical")), str(at(h, "kind")))
  })
  assert_eq(hits, [
    ("service", "Module", "synonym"),
    ("API", "Interface", "synonym"),
    ("layer", "module", "synonym"),
    ("client", "Customer", "synonym"),
    ("oRDER", "Order", "casing"),
    ("dispatcher", "Orchestrator", "synonym"),
  ])
}

///|
async test "glossary add answers a term created lazily, bolds other terms, replaces in place" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  let (code, out, _) = run([
    "glossary", "add", "--dir", dir, "--term", "Order", "--definition", "A purchase.",
    "--title", "Shop", "--description", "Selling things.",
  ])
  assert_eq(code, 0, msg=out)
  assert_false(@fs.exists(dir + "/GLOSSARY.md"))
  let (code, _, _) = run([
    "glossary", "add", "--dir", dir, "--term", "Order", "--definition", "A purchase.",
    "--title", "Shop", "--description", "Selling things.", "--write",
  ])
  assert_eq(code, 0)
  let (code, _, _) = run([
    "glossary", "add", "--dir", dir, "--term", "Customer", "--definition", "A person who places an Order.",
    "--avoid", "client, buyer", "--write",
  ])
  assert_eq(code, 0)
  let (code, _, _) = run([
    "glossary", "add", "--dir", dir, "--term", "Order", "--definition", "A Customer's purchase.",
    "--write",
  ])
  assert_eq(code, 0)
  assert_eq(
    text_of(dir, "GLOSSARY.md"),
    "# Shop\n\nSelling things.\n\n## Language\n\n**Order**:\nA **Customer**'s purchase.\n\n**Customer**:\nA person who places an **Order**.\n_Avoid_: client, buyer\n",
  )
}

///|
async test "glossary add refuses a definition past two sentences and another spelling, writing nothing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "GLOSSARY.md", shop)
  let (code, out, _) = run([
    "glossary", "add", "--dir", dir, "--term", "Cart", "--definition", "One. Two. Three.",
    "--write",
  ])
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
  let (code, out, _) = run([
    "glossary", "add", "--dir", dir, "--term", "order", "--definition", "x.", "--write",
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  let (code, out, _) = run([
    "glossary", "add", "--dir", dir, "--term", "Client", "--definition", "x.", "--write",
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  assert_eq(text_of(dir, "GLOSSARY.md"), shop)
}

///|
async test "glossary check answers a glossary as the format writes it" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "GLOSSARY.md", shop)
  let (code, out, err) = run(["glossary", "check", "--dir", dir])
  assert_eq((code, err), (0, ""), msg=out)
  assert_eq(field(out, "checked"), [dir + "/GLOSSARY.md"])
}

///|
async test "glossary check refuses each fault of the format: found, exit 8" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(
    dir, "GLOSSARY.md", "# A\n# B\n\n**Order**:\nOne. Two. Three.\n_Avoid_ purchase\n\n**order**:\nA **Ghost**.\n",
  )
  put(
    dir, "GLOSSARY-MAP.md", "# Map\n\n- [Gone](./src/gone/GLOSSARY.md): none\n",
  )
  let (code, out, _) = run([
    "glossary",
    "check",
    "--dir",
    dir,
    "--file",
    dir + "/GLOSSARY.md",
  ])
  assert_eq(code, 8)
  let messages = items(field(out, "faults")).map(f => str(at(f, "message")))
  assert_eq(messages.length(), 7, msg=messages.join("\n"))
  assert_true(messages.iter().any(m => m.contains("2 H1 headings")))
  assert_true(messages.iter().any(m => m.contains("no `## Language`")))
  assert_true(messages.iter().any(m => m.contains("3 sentences")))
  assert_true(messages.iter().any(m => m.contains("defined twice")))
  assert_true(messages.iter().any(m => m.contains("`Ghost`")))
  assert_true(messages.iter().any(m => m.contains("`_Avoid_: word, word`")))
  assert_true(messages.iter().any(m => m.contains("resolves to no file")))
}

///|
async test "record new answers the next number, an ADR's title and a lesson's html" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "docs/adr/0007-old.md", "# Old\n")
  let body = file_of("We chose Postgres.\n")
  let args = [
    "record", "new", "--dir", dir, "--kind", "adr", "--slug", "use-postgres", "--title",
    "Use Postgres", "--body", body,
  ]
  let (code, out, _) = run(args)
  assert_eq(code, 0)
  assert_eq(field(out, "number"), "0008")
  let (code, _, _) = run(args + ["--write"])
  assert_eq(code, 0)
  assert_eq(
    text_of(dir, "docs/adr/0008-use-postgres.md"),
    "# Use Postgres\n\nWe chose Postgres.\n",
  )
  let (code, out, _) = run(
    [
      "record", "new", "--dir", dir, "--kind", "lesson", "--slug", "closures", "--write",
    ],
    stdin=file_of("<h1>Closures</h1>\n"),
  )
  assert_eq(code, 0, msg=out)
  assert_eq(text_of(dir, "lessons/0001-closures.html"), "<h1>Closures</h1>\n")
}

///|
async test "record new refuses a slug already used and one not in dash-case" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "learning-records/0001-closures.md", "# Closures\n")
  let (code, out, _) = run(
    [
      "record", "new", "--dir", dir, "--kind", "learning", "--slug", "closures",
      "--title", "x",
    ],
    stdin=file_of(""),
  )
  assert_eq(code, 5)
  assert_eq(codes(out), ["conflict"])
  let (code, out, _) = run(
    [
      "record", "new", "--dir", dir, "--kind", "learning", "--slug", "Big_Name",
      "--title", "x",
    ],
    stdin=file_of(""),
  )
  assert_eq(code, 3)
  assert_eq(codes(out), ["invalid"])
}

///|
async test "record supersede answers the old record's status set, deleting nothing" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "learning-records/0001-closures.md", "# Closures\n\nOld view.\n")
  put(dir, "learning-records/0002-closures-again.md", "# Closures, again\n")
  let (code, out, _) = run([
    "record", "supersede", "--dir", dir, "--old", "1", "--by", "2", "--write",
  ])
  assert_eq(code, 0, msg=out)
  assert_eq(
    text_of(dir, "learning-records/0001-closures.md"),
    "---\nStatus: superseded by LR-0002\n---\n\n# Closures\n\nOld view.\n",
  )
  // Again, with frontmatter: the status replaced, nothing else.
  let (code, out, _) = run([
    "record", "supersede", "--dir", dir, "--old", "0001", "--by", "0002",
  ])
  assert_eq(code, 0)
  assert_eq(field(out, "changes"), [])
}

///|
async test "record supersede refuses a new record that does not exist: no_such_id, exit 5" {
  @scratch.hold()
  defer @scratch.release()
  let dir = scratch()
  put(dir, "learning-records/0001-closures.md", "# Closures\n")
  let (code, out, _) = run([
    "record", "supersede", "--dir", dir, "--old", "1", "--by", "2", "--write",
  ])
  assert_eq(code, 5)
  assert_eq(codes(out), ["no_such_id"])
  assert_eq(text_of(dir, "learning-records/0001-closures.md"), "# Closures\n")
}
