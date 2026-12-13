///|
/// The names a pure logic module must not reference: the page's, so the
/// module stays liftable (LOGIC.md: "Don't blur the logic and the page").
pub let prototype_dom_names : FixedArray[String] = [
  "document", "window", "addEventListener", "querySelector", "querySelectorAll",
  "getElementById", "innerHTML", "onclick", "HTMLElement",
]

///|
/// Whether `c` can be part of a JavaScript name.
fn prototype_name_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') ||
  (c >= 'A' && c <= 'Z') ||
  (c >= '0' && c <= '9') ||
  c == '_' ||
  c == '$'
}

///|
/// The page names `module` references, each once, in the order of
/// `prototype_dom_names`.
pub fn prototype_dom_refs(logic : String) -> Array[String] {
  let chars = logic.to_array()
  let out = []
  for name in prototype_dom_names {
    let word = name.to_array()
    let mut i = 0
    while i + word.length() <= chars.length() {
      let mut same = true
      for k in 0..<word.length() {
        if chars[i + k] != word[k] {
          same = false
          break
        }
      }
      if same &&
        (i == 0 || !prototype_name_char(chars[i - 1])) &&
        (
          i + word.length() == chars.length() ||
          !prototype_name_char(chars[i + word.length()])
        ) {
        out.push(name)
        break
      }
      i = i + 1
    }
  }
  out
}

///|
/// `json` as a JavaScript literal safe inside a `<script>` element.
fn prototype_js(json : Json) -> String {
  json.stringify().replace_all(old="</", new="<\\/")
}

///|
/// The single self-contained HTML shell of LOGIC.md step 3 around the pure
/// `module`, from `input`: `{"title", "question", "initial", "actions":
/// [{"label", "dispatch"}], "fields": [{"label", "key"}], "scenarios":
/// [{"name", "description", "steps": [<action label>]}]}`. `dispatch` is a
/// JavaScript expression of `state`, the next state: `reduce(state, {type:
/// "pay"})`. Refused `invalid` for a module that references the page, a
/// missing input and a step naming no action, every fault at once.
pub fn prototype_shell(input : String, logic : String) -> String raise Refuse {
  let object = author_object(input, "the shell's inputs")
  let faults : Array[Fault] = []
  let fault = fn(message : String, fix : String) {
    faults.push({ code: Invalid, message, fix, })
  }
  let refs = prototype_dom_refs(logic)
  if !refs.is_empty() {
    fault(
      "the module references the page: \{refs.map(r => "`" + r + "`").join(", ")}. Don't blur the logic and the page",
      "keep the module pure: state in, state out; the shell renders and handles the buttons",
    )
  }
  if logic.to_lower().contains("</script") {
    fault(
      "the module holds `</script`, which ends the shell's script", "write it as `<\\/script` inside a string",
    )
  }
  if logic.trim(chars=" \n\t") == "" {
    fault("the module is empty", "give the pure module the shell drives")
  }
  let title = author_text(object, "title")
  let question = author_text(object, "question")
  if title == "" {
    fault("`title` is missing", "give the demo's title")
  }
  if question == "" {
    fault(
      "`question` is missing", "give the state model and the question, in one paragraph",
    )
  }
  let initial = match object.get("initial") {
    Some(json) => json
    None => {
      fault("`initial` is missing", "give the initial state, as JSON")
      Json::null()
    }
  }
  let actions : Array[(String, String)] = []
  match object.get("actions") {
    Some(Array(items)) if !items.is_empty() =>
      for item in items {
        let a = match item {
          Object(a) => a
          _ => Map([])
        }
        let label = author_text(a, "label")
        let dispatch = author_text(a, "dispatch")
        if label == "" || dispatch == "" {
          fault(
            "an action has no `label` or no `dispatch`", "give each action `{\"label\": \"Pay the invoice\", \"dispatch\": \"reduce(state, {type: 'pay'})\"}`",
          )
        } else if actions.iter().any(p => p.0 == label) {
          fault("two actions are labelled `\{label}`", "label each action once")
        } else {
          actions.push((label, dispatch))
        }
      }
    _ =>
      fault(
        "`actions` is missing: the free-play buttons need at least one", "give `\"actions\": [{\"label\", \"dispatch\"}]`",
      )
  }
  let fields : Array[(String, String)] = []
  match object.get("fields") {
    Some(Array(items)) if !items.is_empty() =>
      for item in items {
        let f = match item {
          Object(f) => f
          _ => Map([])
        }
        let label = author_text(f, "label")
        let key = author_text(f, "key")
        if label == "" || key == "" {
          fault(
            "a field has no `label` or no `key`", "give each field `{\"label\": \"Balance owed\", \"key\": \"invoice.balance\"}`",
          )
        } else {
          fields.push((label, key))
        }
      }
    _ =>
      fault(
        "`fields` is missing: the state panel renders labelled fields", "give `\"fields\": [{\"label\", \"key\"}]`",
      )
  }
  let scenarios : Array[(String, String, Array[String])] = []
  match object.get("scenarios") {
    Some(Array(items)) =>
      for item in items {
        let s = match item {
          Object(s) => s
          _ => Map([])
        }
        let name = author_text(s, "name")
        let description = author_text(s, "description")
        let steps = author_texts(s, "steps").unwrap_or([])
        if name == "" || description == "" || steps.is_empty() {
          fault(
            "a scenario has no `name`, `description` or `steps`", "give each scenario its tab name, what to watch for, and the action labels to press in order",
          )
        }
        for step in steps {
          if !actions.iter().any(p => p.0 == step) {
            fault(
              "the scenario `\{name}` presses `\{step}`, no action's label",
              "name the steps by the actions' labels",
            )
          }
        }
        scenarios.push((name, description, steps))
      }
    _ => ()
  }
  if !faults.is_empty() {
    raise Refuse(FixedArray::from_array(faults))
  }
  let actions_js = actions
    .map(a => {
      "  { label: \{prototype_js(Json::string(a.0))}, run: (state) => (\{a.1}) },"
    })
    .join("\n")
  let fields_js = prototype_js(
    Json::array(
      fields.map(f => { "label": Json::string(f.0), "key": Json::string(f.1) }),
    ),
  )
  let scenarios_js = prototype_js(
    Json::array(
      scenarios.map(s => {
        "name": Json::string(s.0),
        "description": Json::string(s.1),
        "steps": json_texts(s.2),
      }),
    ),
  )
  let html =
    $|<!doctype html>
    $|<html lang="en">
    $|<head>
    $|<meta charset="utf-8">
    $|<title>\{author_html(title)}</title>
    $|<style>
    $|  body { font-family: system-ui, sans-serif; color: #1f2937; background: #fafaf9; margin: 0; }
    $|  main { max-width: 52rem; margin: 0 auto; padding: 3rem 1.5rem; }
    $|  h1 { font-size: 1.75rem; margin: 0 0 .5rem; }
    $|  h2 { font-size: .8rem; text-transform: uppercase; letter-spacing: .08em; color: #6b7280; margin: 2.5rem 0 .75rem; }
    $|  .intro { font-size: 1.05rem; line-height: 1.6; }
    $|  .panel { background: #fff; border: 1px solid #e5e7eb; border-radius: .75rem; padding: 1rem 1.25rem; }
    $|  dl { display: grid; grid-template-columns: max-content 1fr; gap: .5rem 1.5rem; margin: 0; }
    $|  dt { color: #6b7280; }
    $|  dd { margin: 0; font-variant-numeric: tabular-nums; }
    $|  .changed { color: #4f46e5; font-weight: 600; }
    $|  .changed::after { content: "  changed"; font-size: .7rem; text-transform: uppercase; letter-spacing: .06em; }
    $|  .note { margin-top: .75rem; color: #6b7280; min-height: 1.2em; }
    $|  .note.refused { color: #b91c1c; }
    $|  button { font: inherit; border: 1px solid #c7d2fe; background: #eef2ff; color: #3730a3; border-radius: .5rem; padding: .45rem .9rem; margin: 0 .4rem .4rem 0; cursor: pointer; }
    $|  button:disabled { opacity: .4; cursor: default; }
    $|  .tabs button[aria-selected="true"] { background: #4f46e5; color: #fff; border-color: #4f46e5; }
    $|  ol { padding-left: 1.25rem; }
    $|  li.done button { background: #f3f4f6; color: #6b7280; border-color: #e5e7eb; }
    $|</style>
    $|</head>
    $|<body>
    $|<main>
    $|  <h1>\{author_html(title)}</h1>
    $|  <p class="intro">\{author_html(question)}</p>
    $|  <h2>Current state</h2>
    $|  <div class="panel"><dl id="state"></dl><p class="note" id="note"></p></div>
    $|  <h2>Try anything</h2>
    $|  <div id="actions"></div>
    $|  <h2>Walkthroughs</h2>
    $|  <div class="tabs" id="tabs"></div>
    $|  <div id="scenario"></div>
    $|</main>
    $|<script>
    $|// The logic under test: a pure module, liftable as it is.
    $|\{logic.trim_end(chars="\n")}
    $|</script>
    $|<script>
    $|// The page: a thin shell over the logic. Nothing flows back into it.
    $|const INITIAL = \{prototype_js(initial)};
    $|const ACTIONS = [
    $|\{actions_js}
    $|];
    $|const FIELDS = \{fields_js};
    $|const SCENARIOS = \{scenarios_js};
    $|let state = structuredClone(INITIAL);
    $|let walk = null;
    $|const read = (s, key) => key.split(".").reduce((v, k) => (v == null ? v : v[k]), s);
    $|const show = (v) => (v === undefined ? "—" : typeof v === "object" && v !== null ? JSON.stringify(v) : String(v));
    $|function render(before, note, refused) {
    $|  const dl = document.getElementById("state");
    $|  dl.replaceChildren();
    $|  for (const f of FIELDS) {
    $|    const dt = document.createElement("dt");
    $|    dt.textContent = f.label;
    $|    const dd = document.createElement("dd");
    $|    dd.textContent = show(read(state, f.key));
    $|    if (before && show(read(before, f.key)) !== dd.textContent) dd.className = "changed";
    $|    dl.append(dt, dd);
    $|  }
    $|  const p = document.getElementById("note");
    $|  p.textContent = note || "";
    $|  p.className = refused ? "note refused" : "note";
    $|}
    $|function dispatch(i) {
    $|  const before = state;
    $|  try {
    $|    state = ACTIONS[i].run(structuredClone(state));
    $|    render(before, "Did: " + ACTIONS[i].label, false);
    $|  } catch (e) {
    $|    state = before;
    $|    render(before, "Not allowed: " + ACTIONS[i].label + (e && e.message ? " (" + e.message + ")" : ""), true);
    $|  }
    $|}
    $|function freePlay() {
    $|  const box = document.getElementById("actions");
    $|  ACTIONS.forEach((a, i) => {
    $|    const b = document.createElement("button");
    $|    b.textContent = a.label;
    $|    b.onclick = () => dispatch(i);
    $|    box.append(b);
    $|  });
    $|}
    $|function startWalk(n) {
    $|  state = structuredClone(INITIAL);
    $|  walk = { n, next: 0 };
    $|  render(null, "Started from the initial state: " + SCENARIOS[n].name, false);
    $|  drawWalk();
    $|}
    $|function drawWalk() {
    $|  const tabs = document.getElementById("tabs");
    $|  tabs.replaceChildren();
    $|  SCENARIOS.forEach((s, n) => {
    $|    const b = document.createElement("button");
    $|    b.textContent = s.name;
    $|    b.setAttribute("aria-selected", String(walk !== null && walk.n === n));
    $|    b.onclick = () => startWalk(n);
    $|    tabs.append(b);
    $|  });
    $|  const box = document.getElementById("scenario");
    $|  box.replaceChildren();
    $|  if (walk === null) return;
    $|  const s = SCENARIOS[walk.n];
    $|  const p = document.createElement("p");
    $|  p.textContent = s.description;
    $|  const ol = document.createElement("ol");
    $|  s.steps.forEach((label, k) => {
    $|    const li = document.createElement("li");
    $|    if (k < walk.next) li.className = "done";
    $|    const b = document.createElement("button");
    $|    b.textContent = label;
    $|    b.disabled = k !== walk.next;
    $|    b.onclick = () => {
    $|      dispatch(ACTIONS.findIndex((a) => a.label === label));
    $|      walk.next = k + 1;
    $|      drawWalk();
    $|    };
    $|    li.append(b);
    $|    ol.append(li);
    $|  });
    $|  box.append(p, ol);
    $|}
    $|freePlay();
    $|drawWalk();
    $|render(null, "", false);
    $|</script>
    $|</body>
    $|</html>
    $|
  html
}

///|
/// The throwaway branch kinds a capture takes: `prototype/<name>` (the
/// skill `prototype`) and `research/<name>` (wayfinder's research tickets).
pub let branch_kinds : FixedArray[String] = ["prototype", "research"]

///|
/// `branch` checked as a throwaway branch: `prototype/<name>` or
/// `research/<name>`, `<name>` in dash-case. Refused `invalid` for `main`
/// or any other name: a capture never commits onto main.
pub fn branch_check(branch : String) -> Unit raise Refuse {
  let ok = match branch.find("/") {
    Some(i) =>
      branch_kinds.contains(branch[:i].to_owned()) &&
      is_kebab(branch[i + 1:].to_owned())
    None => false
  }
  if !ok {
    refuse(
      Invalid,
      "`\{branch}` is no throwaway branch: a capture commits only onto `prototype/<name>` or `research/<name>`, never onto main",
      "give `--branch prototype/<name>` or `--branch research/<name>`, the name in dash-case",
    )
  }
}

///|
/// The web address of the repository at remote `url`, `https://host/owner/repo`;
/// `None` when it is neither GitHub nor GitLab.
pub fn branch_web(url : String) -> String? {
  if host_kind(url) == "other" {
    return None
  }
  let url = url.trim(chars=" \n").to_owned()
  let url = if url.has_suffix(".git") {
    url[:url.length() - 4].to_owned()
  } else {
    url
  }
  if url.has_prefix("https://") {
    Some(url)
  } else if url.has_prefix("http://") {
    Some("https://" + url[7:].to_owned())
  } else if url.has_prefix("ssh://") {
    let rest = url[6:].to_owned()
    let rest = match rest.find("@") {
      Some(i) => rest[i + 1:].to_owned()
      None => rest
    }
    // ssh://git@host:port/owner/repo: the port is not the web's.
    let (host, path) = match rest.find("/") {
      Some(i) => (rest[:i].to_owned(), rest[i:].to_owned())
      None => (rest, "")
    }
    let host = match host.find(":") {
      Some(i) => host[:i].to_owned()
      None => host
    }
    Some("https://" + host + path)
  } else {
    // git@host:owner/repo
    let rest = match url.find("@") {
      Some(i) => url[i + 1:].to_owned()
      None => url
    }
    match rest.find(":") {
      Some(i) =>
        Some("https://" + rest[:i].to_owned() + "/" + rest[i + 1:].to_owned())
      None => None
    }
  }
}

///|
/// The context pointer a capture leaves on the issue: the branch, the
/// commit, and their links when the remote has a web address.
pub fn branch_pointer(
  branch : String,
  commit : String,
  web : String?,
) -> String {
  let what = if branch.has_prefix("research/") {
    "Research findings"
  } else {
    "The prototype"
  }
  match web {
    Some(web) => {
      let sep = if host_kind(web) == "gitlab" { "/-/" } else { "/" }
      "\{what} captured on the throwaway branch [`\{branch}`](\{web}\{sep}tree/\{branch}) (never merged), commit [\{commit}](\{web}\{sep}commit/\{commit})."
    }
    None =>
      "\{what} captured on the throwaway branch `\{branch}` (never merged), commit \{commit}."
  }
}

///|
/// The line that leaves `text` as a comment on `issue` on `tracker`
/// (`github`, `gitlab`); `None` for any other tracker, where the person
/// adds it to the ticket.
pub fn branch_comment(
  tracker : String,
  issue : String,
  text : String,
) -> String? {
  let issue = issue.trim_start(chars="#").to_owned()
  match tracker {
    "github" =>
      Some("gh issue comment \{shell_word(issue)} --body \{shell_word(text)}")
    "gitlab" =>
      Some("glab issue note \{shell_word(issue)} --message \{shell_word(text)}")
    _ => None
  }
}

///|
/// The program that opens a file on `platform`, and its arguments before
/// the path: `open` on macOS, `xdg-open` on Linux, `wslview` under WSL,
/// `start` (through `cmd`) on Windows.
pub fn file_opener(platform : String) -> (String, Array[String]) {
  match platform {
    "macos" => ("open", [])
    "wsl" => ("wslview", [])
    "windows" => ("cmd", ["/c", "start", ""])
    _ => ("xdg-open", [])
  }
}
