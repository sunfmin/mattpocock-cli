///|
/// One item of a graph as its document gives it: its id, the ids it waits
/// on, and whether it is closed (a decision settled, a ticket done) or held
/// (a ticket claimed). What closes or holds an item is its document's.
#derive(Eq, Debug)
pub(all) struct Item {
  id : String
  waits_on : FixedArray[String]
  closed : Bool
  held : Bool
}

///|
/// Why a graph cannot be worked: every fault is named at once.
#derive(Eq, Debug)
pub(all) enum Fault {
  /// An item has no id.
  NoId(at~ : Int32)
  /// Two items share an id.
  Duplicate(id~ : String)
  /// An item waits on an id no item has.
  Missing(id~ : String, waits_on~ : String)
  /// An item waits on itself.
  OnItself(id~ : String)
  /// Items wait on each other in a ring: no order lets any of them start.
  Cycle(ids~ : FixedArray[String])
}

///|
/// A graph checked whole: unique ids, every dependency an item of it, no
/// cycle. Its only constructor is `Graph::check`.
pub struct Graph {
  priv items : FixedArray[Item]
  /// For each item, the indexes of the items it waits on, deduplicated.
  priv edges : FixedArray[FixedArray[Int32]]
}

///|
/// Where an open item stands.
#derive(Eq, Debug)
pub(all) enum Standing {
  /// Closed already.
  Closed
  /// Held (claimed): open, but someone works it.
  Held
  /// Open, and everything it waits on is closed: on the frontier.
  Ready
  /// Open, waiting on these open items, by id.
  Waiting(on~ : FixedArray[String])
}

///|
/// `items` checked whole, or every fault found.
pub fn Graph::check(items : Array[Item]) -> Result[Graph, Array[Fault]] {
  let faults : Array[Fault] = []
  let index : Map[String, Int32] = Map([])
  for at, item in items {
    if item.id == "" {
      faults.push(NoId(at~))
    } else if index.contains(item.id) {
      if !faults.contains(Duplicate(id=item.id)) {
        faults.push(Duplicate(id=item.id))
      }
    } else {
      index[item.id] = at
    }
  }
  let edges : Array[FixedArray[Int32]] = []
  for item in items {
    let out : Array[Int32] = []
    for dep in item.waits_on {
      if dep == item.id {
        faults.push(OnItself(id=item.id))
      } else {
        match index.get(dep) {
          Some(j) => if !out.contains(j) { out.push(j) }
          None => faults.push(Missing(id=item.id, waits_on=dep))
        }
      }
    }
    edges.push(FixedArray::from_array(out))
  }
  if faults.is_empty() {
    for ring in cycles(items, edges) {
      faults.push(Cycle(ids=ring))
    }
  }
  if faults.is_empty() {
    Ok({
      items: FixedArray::from_array(items),
      edges: FixedArray::from_array(edges),
    })
  } else {
    Err(faults)
  }
}

///|
/// Each ring of items waiting on each other, once, each named from its
/// earliest item in input order.
fn cycles(
  items : Array[Item],
  edges : Array[FixedArray[Int32]],
) -> Array[FixedArray[String]] {
  // 0 unvisited, 1 on the path, 2 finished.
  let state = FixedArray::make(items.length(), 0)
  let rings : Array[FixedArray[String]] = []
  let path : Array[Int32] = []
  fn visit(i : Int32) -> Unit {
    state[i] = 1
    path.push(i)
    for j in edges[i] {
      if state[j] == 1 {
        let start = path.search(j).unwrap()
        let ring = path[start:].to_owned()
        // Start the ring at its earliest item, so one ring reads one way.
        let mut first = 0
        for k, x in ring {
          if x < ring[first] {
            first = k
          }
        }
        let ids = []
        for k in 0..<ring.length() {
          ids.push(items[ring[(first + k) % ring.length()]].id)
        }
        rings.push(FixedArray::from_array(ids))
      } else if state[j] == 0 {
        visit(j)
      }
    }
    path.pop() |> ignore
    state[i] = 2
  }
  for i in 0..<items.length() {
    if state[i] == 0 {
      visit(i)
    }
  }
  rings
}

///|
/// Every item, in input order, with where it stands.
pub fn Graph::standings(self : Graph) -> Array[(Item, Standing)] {
  let out = []
  for i, item in self.items {
    let standing = if item.closed {
      Closed
    } else if item.held {
      Held
    } else {
      let open = []
      for j in self.edges[i] {
        if !self.items[j].closed {
          open.push(self.items[j].id)
        }
      }
      if open.is_empty() {
        Ready
      } else {
        Waiting(on=FixedArray::from_array(open))
      }
    }
    out.push((item, standing))
  }
  out
}

///|
/// Every item in an order that puts each after all it waits on: of those
/// free to go next, the earliest in input order first, so the same graph
/// always reads the same way.
pub fn Graph::order(self : Graph) -> Array[Item] {
  let n = self.items.length()
  let left = FixedArray::make(n, 0)
  for i in 0..<n {
    left[i] = self.edges[i].length()
  }
  let placed = FixedArray::make(n, false)
  let out = []
  while out.length() < n {
    let mut next = -1
    for i in 0..<n {
      if next < 0 && !placed[i] && left[i] == 0 {
        next = i
      }
    }
    // A checked graph has no cycle, so one is always free.
    guard next >= 0 else { break }
    placed[next] = true
    out.push(self.items[next])
    for i in 0..<n {
      if self.edges[i].contains(next) {
        left[i] = left[i] - 1
      }
    }
  }
  out
}

///|
/// How many of `total` items are still open when `closed` are closed: never
/// negative, never more than there are.
pub fn open_count(
  total : Int32,
  closed : Int32,
) -> Int32 where {
  proof_require: 0 <= closed && closed <= total,
  proof_ensure: result => 0 <= result && result <= total,
} {
  total - closed
}

///|
/// The digits of a ticket's number in a plan of `count` tickets: two, as
/// `01`, until a hundred, then three.
pub fn number_width(
  count : Int32,
) -> Int32 where {
  proof_require: 0 <= count,
  proof_ensure: result => 2 <= result && result <= 3,
} {
  if count > 99 {
    3
  } else {
    2
  }
}
