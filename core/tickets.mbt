///|
/// The kind of the ticket list `tickets` reads.
pub let tickets_kind : String = "mattpocock-cli.tickets"

///|
/// Where a ticket stands: unlike a decision, which is open or settled, a
/// ticket is worked, so it can be claimed between.
#derive(Eq, Debug)
pub(all) enum Status {
  Open
  Claimed
  Done
}

///|
pub fn Status::name(self : Status) -> String {
  match self {
    Open => "open"
    Claimed => "claimed"
    Done => "done"
  }
}

///|
/// One ticket, as the agent writes it.
#derive(Eq, Debug)
pub(all) struct Ticket {
  id : String
  title : String
  /// The end-to-end behaviour it makes work, from the user's side.
  what : String?
  acceptance : FixedArray[String]
  /// The tickets that must be done before it can start.
  blocked_by : FixedArray[String]
  status : Status
}

///|
/// A ticket list, in the order the agent wrote it.
#derive(Eq, Debug)
pub(all) struct Tickets {
  tickets : FixedArray[Ticket]
}

///|
/// The tickets `json` holds, or every fault in it at once.
pub fn Tickets::read(json : Json) -> Result[Tickets, FixedArray[Fault]] {
  let reader = Reader::new()
  let tickets = []
  for i, item in reader.head(json, tickets_kind, "tickets") {
    let at = "tickets[\{i}]"
    guard reader.object(item, at, [
        "id", "title", "what", "acceptance", "blocked_by", "status",
      ])
      is Some(object) else {
      continue
    }
    let status = match object.get("status") {
      None | Some(String("open")) => Open
      Some(String("claimed")) => Claimed
      Some(String("done")) => Done
      Some(other) => {
        reader.fault(
          BadInput,
          "\{at}.status is \{other.stringify()}",
          "write \{at}.status as `open`, `claimed` or `done`",
        )
        Open
      }
    }
    tickets.push({
      id: reader.text(object, "id", at),
      title: reader.text(object, "title", at),
      what: reader.maybe_text(object, "what", at),
      acceptance: reader.texts(object, "acceptance", at),
      blocked_by: reader.texts(object, "blocked_by", at),
      status,
    })
  }
  if reader.faults.is_empty() {
    let list = { tickets: FixedArray::from_array(tickets), }
    match list.graph() {
      Ok(_) => Ok(list)
      Err(faults) => Err(FixedArray::from_array(faults))
    }
  } else {
    Err(FixedArray::from_array(reader.faults))
  }
}

///|
fn Tickets::graph(self : Tickets) -> Result[@graph.Graph, Array[Fault]] {
  let items = []
  for t in self.tickets {
    items.push(@graph.Item::{
      id: t.id,
      waits_on: t.blocked_by,
      closed: t.status == Done,
      held: t.status == Claimed,
    })
  }
  match @graph.Graph::check(items) {
    Ok(graph) => Ok(graph)
    Err(faults) => Err(graph_faults(faults, "ticket"))
  }
}

///|
/// A ticket named by its id and title.
#derive(Eq, Debug, ToJson)
pub(all) struct Named {
  id : String
  title : String
}

///|
/// What `tickets ready` answers.
#derive(Eq, Debug, ToJson)
pub(all) struct Board {
  /// Open, unclaimed, every blocker done: free to start, in list order.
  ready : FixedArray[Named]
  claimed : FixedArray[Named]
  /// Open tickets with the blockers each still waits on.
  waiting : FixedArray[Waiting]
  done : Int32
  open : Int32
  all_done : Bool
}

///|
/// Where the tickets stand.
pub fn Tickets::board(self : Tickets) -> Board {
  let ready = []
  let claimed = []
  let waiting = []
  let mut done = 0
  match self.graph() {
    Ok(graph) =>
      for i, pair in graph.standings() {
        let t = self.tickets[i]
        match pair.1 {
          Closed => done = done + 1
          Held => claimed.push({ id: t.id, title: t.title, })
          Ready => ready.push({ id: t.id, title: t.title, })
          Waiting(on~) =>
            waiting.push({ id: t.id, title: t.title, waits_on: on, })
        }
      }
    // `Tickets::read` made it, so its graph holds.
    Err(_) => ()
  }
  let open = @graph.open_count(self.tickets.length(), done)
  {
    ready: FixedArray::from_array(ready),
    claimed: FixedArray::from_array(claimed),
    waiting: FixedArray::from_array(waiting),
    done,
    open,
    all_done: open == 0,
  }
}

///|
/// Whether `feature` is a slug: lowercase letters and digits, single `-`
/// between them.
pub fn is_slug(feature : String) -> Bool {
  if feature == "" ||
    feature.length() > 80 ||
    feature.has_prefix("-") ||
    feature.has_suffix("-") ||
    feature.contains("--") {
    return false
  }
  for c in feature {
    if !((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-') {
      return false
    }
  }
  true
}

///|
/// `title` as a file name's slug: lowercase ASCII letters and digits, a `-`
/// for each run of anything else, at most 60 characters.
pub fn slug(title : String) -> String {
  let out = StringBuilder()
  let mut dash = false
  let mut n = 0
  for c in title.to_lower() {
    if n >= 60 {
      break
    }
    if (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') {
      if dash && n > 0 {
        out.write_char('-')
        n = n + 1
      }
      out.write_char(c)
      n = n + 1
      dash = false
    } else {
      dash = true
    }
  }
  let s = out.to_string()
  if s == "" {
    "ticket"
  } else {
    s
  }
}

///|
/// One file a plan writes.
#derive(Eq, Debug)
pub(all) struct Planned {
  /// Its path under the project: `.scratch/<feature>/issues/<NN>-<slug>.md`.
  path : String
  number : String
  id : String
  title : String
  text : String
}

///|
/// The local ticket files for `feature`, numbered from `01` in an order
/// that puts each ticket after its blockers (otherwise the list's), each as
/// the to-tickets skill's template has it, its status `label`. Refused when
/// a ticket lacks what its file needs.
pub fn Tickets::plan(
  self : Tickets,
  feature : String,
  label : String,
) -> Result[FixedArray[Planned], FixedArray[Fault]] {
  let faults = []
  if !is_slug(feature) {
    faults.push(Fault::{
      code: BadFeature,
      message: "`\{feature}` is not a slug",
      fix: "name the feature in lowercase letters, digits and `-`, such as `checkout-flow`",
    })
  }
  for t in self.tickets {
    let lacks = []
    if t.what is None {
      lacks.push("`what`")
    }
    if t.acceptance.length() == 0 {
      lacks.push("`acceptance`")
    }
    if !lacks.is_empty() {
      faults.push({
        code: Unwritten,
        message: "ticket `\{t.id}` has no \{lacks.join(" and no ")}",
        fix: "write its \{lacks.join(" and ")}: the end-to-end behaviour and the criteria that show it done",
      })
    }
  }
  guard faults.is_empty() else { return Err(FixedArray::from_array(faults)) }
  let graph = match self.graph() {
    Ok(graph) => graph
    Err(faults) => return Err(FixedArray::from_array(faults))
  }
  let order = graph.order()
  let width = @graph.number_width(order.length())
  let numbers : Map[String, String] = Map([])
  for i, item in order {
    numbers[item.id] = (i + 1).to_string().pad_start(width, '0')
  }
  let by_id : Map[String, Ticket] = Map([])
  for t in self.tickets {
    by_id[t.id] = t
  }
  let out = []
  for item in order {
    let t = by_id[item.id]
    let number = numbers[t.id]
    let blocked = if t.blocked_by.length() == 0 {
      "None (can start immediately)"
    } else {
      let names = []
      for b in t.blocked_by {
        let line = "\{numbers[b]}: \{by_id[b].title}"
        if !names.contains(line) {
          names.push(line)
        }
      }
      names.join(", ")
    }
    let text = StringBuilder()
    text.write_string(
      "# \{number}: \{t.title}\n\n**What to build:** \{t.what.unwrap_or("")}\n\n**Blocked by:** \{blocked}\n\n**Status:** \{label}\n\n",
    )
    for criterion in t.acceptance {
      text.write_string("- [ ] \{criterion}\n")
    }
    out.push({
      path: ".scratch/\{feature}/issues/\{number}-\{slug(t.title)}.md",
      number,
      id: t.id,
      title: t.title,
      text: text.to_string(),
    })
  }
  Ok(FixedArray::from_array(out))
}
