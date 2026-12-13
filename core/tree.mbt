///|
/// The kind of the design tree `grill` reads.
pub let tree_kind : String = "mattpocock-cli.tree"

///|
/// One decision of a design tree, as the agent writes it.
#derive(Eq, Debug)
pub(all) struct Decision {
  id : String
  title : String
  /// The question as the round asks it, written by the agent.
  question : String?
  /// The answer the agent recommends.
  recommendation : String?
  /// The decisions that must be settled before this one can be asked.
  depends_on : FixedArray[String]
  /// The person's answer: settled when there is one, open when not.
  answer : String?
}

///|
/// A design tree: its decisions, in the order the agent wrote them.
#derive(Eq, Debug)
pub(all) struct Tree {
  decisions : FixedArray[Decision]
}

///|
/// The tree `json` holds, or every fault in it at once; the faults of its
/// graph (missing, duplicate ids, cycles) among them.
pub fn Tree::read(json : Json) -> Result[Tree, FixedArray[Fault]] {
  let reader = Reader::new()
  let decisions = []
  for i, item in reader.head(json, tree_kind, "decisions") {
    let at = "decisions[\{i}]"
    guard reader.object(item, at, [
        "id", "title", "question", "recommendation", "depends_on", "answer",
      ])
      is Some(object) else {
      continue
    }
    decisions.push({
      id: reader.text(object, "id", at),
      title: reader.text(object, "title", at),
      question: reader.maybe_text(object, "question", at),
      recommendation: reader.maybe_text(object, "recommendation", at),
      depends_on: reader.texts(object, "depends_on", at),
      answer: reader.maybe_text(object, "answer", at),
    })
  }
  if reader.faults.is_empty() {
    let tree = { decisions: FixedArray::from_array(decisions), }
    match tree.graph() {
      Ok(_) => Ok(tree)
      Err(faults) => Err(FixedArray::from_array(faults))
    }
  } else {
    Err(FixedArray::from_array(reader.faults))
  }
}

///|
fn Tree::graph(self : Tree) -> Result[@graph.Graph, Array[Fault]] {
  let items = []
  for d in self.decisions {
    items.push(@graph.Item::{
      id: d.id,
      waits_on: d.depends_on,
      closed: d.answer is Some(_),
      held: false,
    })
  }
  match @graph.Graph::check(items) {
    Ok(graph) => Ok(graph)
    Err(faults) => Err(graph_faults(faults, "decision"))
  }
}

///|
pub impl ToJson for Decision with fn to_json(self) {
  {
    "id": ToJson::to_json(self.id),
    "title": ToJson::to_json(self.title),
    "question": optional_json(self.question),
    "recommendation": optional_json(self.recommendation),
    "depends_on": ToJson::to_json(self.depends_on),
    "answer": optional_json(self.answer),
  }
}

///|
/// The tree as its file holds it, `kind` and `version` first.
pub impl ToJson for Tree with fn to_json(self) {
  {
    "kind": ToJson::to_json(tree_kind),
    "version": ToJson::to_json(1),
    "decisions": ToJson::to_json(self.decisions),
  }
}

///|
/// A question of the frontier, numbered as its round asks it.
#derive(Eq, Debug)
pub(all) struct Asked {
  number : Int32
  id : String
  title : String
}

///|
/// An open item waiting on others still open.
#derive(Eq, Debug)
pub(all) struct Waiting {
  id : String
  title : String
  waits_on : FixedArray[String]
}

///|
/// What `grill next` answers: where the tree stands, and the round to ask.
#derive(Eq, Debug)
pub(all) struct Frontier {
  /// No decision is open: the session may end, once the person confirms.
  done : Bool
  /// Every open decision whose prerequisites are settled, in the tree's
  /// order, numbered `Q1`, `Q2`, …
  frontier : FixedArray[Asked]
  /// The ids of frontier decisions with no `question` or `recommendation`
  /// yet: the agent words them before the round can be asked.
  unworded : FixedArray[String]
  /// Open decisions not on the frontier, with the open ones each waits on.
  waiting : FixedArray[Waiting]
  settled : Int32
  open : Int32
  /// The round, in the grilling skill's format, when every frontier
  /// question is worded.
  round : String?
  /// What to do next.
  next : String
}

///|
/// Where the tree stands, and the round to ask next.
pub fn Tree::frontier(self : Tree) -> Frontier {
  let graph = match self.graph() {
    Ok(graph) => graph
    // `Tree::read` made it, so its graph holds.
    Err(_) =>
      return Frontier::{
        done: false,
        frontier: [],
        unworded: [],
        waiting: [],
        settled: 0,
        open: 0,
        round: None,
        next: "",
      }
  }
  let asked = []
  let unworded = []
  let waiting = []
  let mut settled = 0
  let round = StringBuilder()
  for i, pair in graph.standings() {
    let decision = self.decisions[i]
    match pair.1 {
      Closed => settled = settled + 1
      Held => ()
      Ready => {
        let number = asked.length() + 1
        asked.push({ number, id: decision.id, title: decision.title, })
        match (decision.question, decision.recommendation) {
          (Some(question), Some(recommendation)) => {
            if number > 1 {
              round.write_string("\n\n---\n\n")
            }
            round.write_string(
              "❓ **Q\{number}** - **\{decision.title}**: \{question}\n\n➡️ \{recommendation}",
            )
          }
          _ => unworded.push(decision.id)
        }
      }
      Waiting(on~) =>
        waiting.push({ id: decision.id, title: decision.title, waits_on: on, })
    }
  }
  let open = @graph.open_count(self.decisions.length(), settled)
  let done = open == 0
  let next = if done {
    "Every decision is settled. Ask the person to confirm you have reached a shared understanding before acting on it."
  } else if !unworded.is_empty() {
    "Word each decision in `unworded`: give it a `question` (so that \"yes\" accepts your recommendation) and a `recommendation`, then run `grill next` again."
  } else {
    "Ask the round, then wait for the person's answers. Record each with `grill settle`; then run `grill next` again."
  }
  {
    done,
    frontier: FixedArray::from_array(asked),
    unworded: FixedArray::from_array(unworded),
    waiting: FixedArray::from_array(waiting),
    settled,
    open,
    round: if asked.is_empty() || !unworded.is_empty() {
      None
    } else {
      Some(round.to_string())
    },
    next,
  }
}

///|
/// The tree with `id` settled by `answer`, or reopened when `answer` is
/// `None`; and the answer it had before. A decision is settled only from the
/// frontier, and reopened only while no settled decision rests on it.
pub fn Tree::answer(
  self : Tree,
  id : String,
  answer : String?,
) -> Result[(Tree, String?), Fault] {
  let mut at = -1
  for i, d in self.decisions {
    if d.id == id {
      at = i
    }
  }
  guard at >= 0 else {
    return Err({
      code: NoSuchId,
      message: "no decision has the id `\{id}`",
      fix: "use an id `grill next` names",
    })
  }
  let decision = self.decisions[at]
  match answer {
    Some(_) => {
      let open = []
      for dep in decision.depends_on {
        for d in self.decisions {
          if d.id == dep && d.answer is None && !open.contains(dep) {
            open.push(dep)
          }
        }
      }
      if !open.is_empty() {
        return Err({
          code: NotReady,
          message: "`\{id}` waits on \{open.map(o => "`" + o + "`").join(", ")}, still open",
          fix: "settle those first: ask only what `grill next` puts on the frontier",
        })
      }
    }
    None => {
      let resting = []
      for d in self.decisions {
        if d.answer is Some(_) && d.depends_on.contains(id) {
          resting.push(d.id)
        }
      }
      if !resting.is_empty() {
        return Err({
          code: SettledDependants,
          message: "\{resting.map(o => "`" + o + "`").join(", ")} rest on `\{id}` and are settled",
          fix: "reopen those first, with `grill reopen`",
        })
      }
    }
  }
  let decisions = FixedArray::from_array(self.decisions.iter().collect())
  decisions[at] = { ..decision, answer, }
  Ok(({ decisions, }, decision.answer))
}
