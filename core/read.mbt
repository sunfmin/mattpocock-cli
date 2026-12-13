///|
/// What the readers of an input found wrong, every fault at once.
priv struct Reader {
  faults : Array[Fault]
}

///|
fn Reader::new() -> Reader {
  { faults: [], }
}

///|
fn Reader::fault(
  self : Reader,
  code : Refusal,
  message : String,
  fix : String,
) -> Unit {
  self.faults.push({ code, message, fix, })
}

///|
/// `json` as an object at `at`, each of its keys among `fields`; an unknown
/// key is a fault, never ignored.
fn Reader::object(
  self : Reader,
  json : Json,
  at : String,
  fields : Array[String],
) -> Map[String, Json]? {
  guard json is Object(object) else {
    self.fault(
      BadInput,
      "\{at} is not an object",
      "write \{at} as a JSON object",
    )
    return None
  }
  for key, _ in object {
    if !fields.contains(key) {
      self.fault(
        UnknownField,
        "\{at} has the field `\{key}`, which it does not take",
        "drop `\{key}`; \{at} takes \{fields.map(f => "`" + f + "`").join(", ")}",
      )
    }
  }
  Some(object)
}

///|
/// The string at `key` of `object`; empty, with a fault, when it is missing
/// or not a string.
fn Reader::text(
  self : Reader,
  object : Map[String, Json],
  key : String,
  at : String,
) -> String {
  match object.get(key) {
    Some(String(text)) => text
    Some(_) => {
      self.fault(
        BadInput,
        "\{at}.\{key} is not a string",
        "write \{at}.\{key} as a string",
      )
      ""
    }
    None => {
      self.fault(
        BadInput,
        "\{at} has no `\{key}`",
        "give \{at} a `\{key}` string",
      )
      ""
    }
  }
}

///|
/// The string at `key`, or `None` when it is missing or `null`.
fn Reader::maybe_text(
  self : Reader,
  object : Map[String, Json],
  key : String,
  at : String,
) -> String? {
  match object.get(key) {
    None | Some(Null) => None
    Some(String(text)) => Some(text)
    Some(_) => {
      self.fault(
        BadInput,
        "\{at}.\{key} is not a string or null",
        "write \{at}.\{key} as a string, or null",
      )
      None
    }
  }
}

///|
/// The strings at `key`, none when it is missing.
fn Reader::texts(
  self : Reader,
  object : Map[String, Json],
  key : String,
  at : String,
) -> FixedArray[String] {
  match object.get(key) {
    None | Some(Null) => []
    Some(Array(items)) => {
      let out = []
      for i, item in items {
        match item {
          String(text) => out.push(text)
          _ =>
            self.fault(
              BadInput,
              "\{at}.\{key}[\{i}] is not a string",
              "write each of \{at}.\{key} as a string",
            )
        }
      }
      FixedArray::from_array(out)
    }
    Some(_) => {
      self.fault(
        BadInput,
        "\{at}.\{key} is not a list",
        "write \{at}.\{key} as a list of strings",
      )
      []
    }
  }
}

///|
/// Reads the head every input shares: `kind`, `version` and the list under
/// `list`, each element an object; the elements, or `None` with the faults.
fn Reader::head(
  self : Reader,
  json : Json,
  kind : String,
  list : String,
) -> Array[Json] {
  guard self.object(json, "the input", ["kind", "version", list])
    is Some(object) else {
    return []
  }
  match object.get("kind") {
    Some(String(k)) if k == kind => ()
    Some(String(k)) =>
      self.fault(
        UnknownKind,
        "the input is a `\{k}`, not a `\{kind}`",
        "give this command a `\{kind}`, as its `--help` shows",
      )
    _ =>
      self.fault(
        UnknownKind,
        "the input names no `kind`",
        "start it `{\"kind\": \"\{kind}\", \"version\": 1, …}`",
      )
  }
  match object.get("version") {
    Some(Number(v, ..)) if v == 1.0 => ()
    Some(v) =>
      self.fault(
        UnknownVersion,
        "version \{v.stringify()} of `\{kind}` is not one this build reads",
        "write version 1, as the command's `--help` shows",
      )
    None =>
      self.fault(
        UnknownVersion,
        "the input names no `version`",
        "add `\"version\": 1`",
      )
  }
  match object.get(list) {
    Some(Array(items)) => items
    _ => {
      self.fault(
        BadInput,
        "the input has no `\{list}` list",
        "give it `\"\{list}\": [ … ]`",
      )
      []
    }
  }
}

///|
/// The faults of a graph that failed its check, as refusals.
fn graph_faults(faults : Array[@graph.Fault], what : String) -> Array[Fault] {
  faults.map(fault => {
    match fault {
      NoId(at~) =>
        Fault::{
          code: NoId,
          message: "\{what} \{at} has no id",
          fix: "give it an id of its own",
        }
      Duplicate(id~) =>
        {
          code: DuplicateId,
          message: "two items have the id `\{id}`",
          fix: "give each its own id",
        }
      Missing(id~, waits_on~) =>
        {
          code: MissingDependency,
          message: "`\{id}` waits on `\{waits_on}`, which no item is",
          fix: "add `\{waits_on}`, or drop it from `\{id}`'s dependencies",
        }
      OnItself(id~) =>
        {
          code: SelfDependency,
          message: "`\{id}` waits on itself",
          fix: "drop `\{id}` from its own dependencies",
        }
      Cycle(ids~) => {
        let ring = ids.iter().map(id => "`" + id + "`").collect().join(" → ")
        {
          code: Cycle,
          message: "\{ring} → `\{ids[0]}` wait on each other",
          fix: "drop one dependency of the ring",
        }
      }
    }
  })
}
