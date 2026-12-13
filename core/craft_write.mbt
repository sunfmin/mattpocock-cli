///|
/// The text of a document once `block` is appended: `before` (`None`: no
/// file) kept byte for byte as its start. A new file starts with `# title`
/// when `title` is given, and nothing else before the block. With a
/// `separator`, it stands on its own line between blocks, not after the
/// title alone.
pub fn doc_appended(
  before : String?,
  block : String,
  title : String,
  separator : String,
) -> String raise Refuse {
  let block = block.trim_start(chars="\n").trim_end(chars="\n ").to_owned()
  match before {
    None => {
      if block == "" && title == "" {
        refuse(
          Usage,
          "nothing to append and no `--title` for a new file",
          "give the block (`--text`, or `--block <file>|-`), or `--title` to start the file",
        )
      }
      let head = if title == "" { "" } else { "# \{title}\n" }
      if block == "" {
        head
      } else if head == "" {
        block + "\n"
      } else {
        head + "\n" + block + "\n"
      }
    }
    Some(text) => {
      if block == "" {
        refuse(
          Usage,
          "nothing to append",
          "give the block (`--text`, or `--block <file>|-`)",
        )
      }
      let mut out = text
      if out != "" && !out.has_suffix("\n") {
        out = out + "\n"
      }
      if out != "" && !out.has_suffix("\n\n") {
        out = out + "\n"
      }
      let mut body = false
      let mut first = true
      for line in text_lines(text) {
        let t = line.trim(chars=" \t").to_owned()
        if t == "" {
          continue
        }
        if first && t.has_prefix("# ") {
          first = false
          continue
        }
        first = false
        body = true
      }
      if separator != "" && body {
        out = out + separator + "\n\n"
      }
      out + block + "\n"
    }
  }
}

///|
/// One block of an article for grounding: its name, the concepts it leans
/// on and the ones it introduces.
#derive(Eq, Debug)
pub(all) struct GroundBlock {
  name : String
  requires : Array[String]
  grounds : Array[String]
}

///|
/// What `grounded.json` keeps: the concepts the audience walks in with,
/// and each landed block.
#derive(Eq, Debug)
pub(all) struct GroundState {
  prerequisites : Array[String]
  landed : Array[GroundBlock]
}

///|
fn ground_bad(what : String) -> Refuse {
  Refuse([
    {
      code: BadInput,
      message: what,
      fix: "write it as `--help` shows; nothing was written",
    },
  ])
}

///|
fn ground_texts(json : Json?, what : String) -> Array[String] raise Refuse {
  match json {
    None => []
    Some(Array(items)) =>
      items.map(i => {
        match i {
          String(s) => s
          _ => raise ground_bad("\{what} is a list of strings")
        }
      })
    Some(_) => raise ground_bad("\{what} is a list of strings")
  }
}

///|
fn ground_block(json : Json, what : String) -> GroundBlock raise Refuse {
  guard json is Object(o) && o.get("name") is Some(String(name)) && name != "" else {
    raise ground_bad("\{what} is `{\"name\", \"requires\", \"grounds\"}`")
  }
  {
    name,
    requires: ground_texts(o.get("requires"), "`requires` of `\{name}`"),
    grounds: ground_texts(o.get("grounds"), "`grounds` of `\{name}`"),
  }
}

///|
/// The blocks a candidates file lists: `[{"name", "requires", "grounds"}]`.
pub fn ground_blocks(json : Json) -> Array[GroundBlock] raise Refuse {
  guard json is Array(items) else {
    raise ground_bad("the candidates are a list of blocks")
  }
  items.map(i => ground_block(i, "a candidate"))
}

///|
/// The state a `grounded.json` holds.
pub fn ground_state(json : Json) -> GroundState raise Refuse {
  guard json is Object(o) &&
    o.get("kind") is Some(String("mattpocock-cli.grounded")) else {
    raise ground_bad(
      "the state is not `{\"kind\": \"mattpocock-cli.grounded\", …}`",
    )
  }
  let landed = match o.get("landed") {
    None => []
    Some(Array(items)) => items.map(i => ground_block(i, "a landed block"))
    Some(_) => raise ground_bad("`landed` is a list of blocks")
  }
  {
    prerequisites: ground_texts(o.get("prerequisites"), "`prerequisites`"),
    landed,
  }
}

///|
pub impl ToJson for GroundBlock with fn to_json(self) {
  {
    "name": Json::string(self.name),
    "requires": json_texts(self.requires),
    "grounds": json_texts(self.grounds),
  }
}

///|
pub impl ToJson for GroundState with fn to_json(self) {
  {
    "kind": "mattpocock-cli.grounded",
    "version": 1,
    "prerequisites": json_texts(self.prerequisites),
    "landed": Json::array(self.landed.map(b => ToJson::to_json(b))),
  }
}

///|
/// Every concept grounded: the prerequisites, then what each landed block
/// introduced.
pub fn GroundState::grounded(self : GroundState) -> Array[String] {
  let out = self.prerequisites.copy()
  for b in self.landed {
    for g in b.grounds {
      if !out.contains(g) {
        out.push(g)
      }
    }
  }
  out
}

///|
/// What `block` requires that `grounded` lacks.
pub fn ground_missing(
  block : GroundBlock,
  grounded : Array[String],
) -> Array[String] {
  block.requires.filter(r => !grounded.contains(r))
}

///|
/// Each candidate: whether it is reachable from `grounded`, what it lacks,
/// what it grounds, and (when reachable) the other candidates picking it
/// would make reachable.
pub fn ground_report(
  grounded : Array[String],
  candidates : Array[GroundBlock],
) -> Json {
  Json::array(
    candidates.map(c => {
      let missing = ground_missing(c, grounded)
      let unlocks = if missing.is_empty() {
        let after = grounded + c.grounds
        candidates
        .filter(d => {
          d.name != c.name &&
          !ground_missing(d, grounded).is_empty() &&
          ground_missing(d, after).is_empty()
        })
        .map(d => d.name)
      } else {
        []
      }
      {
        "name": Json::string(c.name),
        "reachable": Json::boolean(missing.is_empty()),
        "missing": json_texts(missing),
        "grounds": json_texts(c.grounds),
        "unlocks": json_texts(unlocks),
      }
    }),
  )
}
