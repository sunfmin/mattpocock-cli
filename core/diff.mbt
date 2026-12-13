///|
/// What the upstream paths `upstream diff` compares are: the ones the pin
/// holds, and `git ls-tree` lists them by.
pub let upstream_paths : FixedArray[String] = [
  "LICENSE", ".claude-plugin/plugin.json", "skills",
]

///|
/// What `upstream diff` answers: how another revision differs from the pin.
#derive(Eq, Debug, ToJson)
pub(all) struct Diff {
  pinned : String
  revision : String
  /// Paths that revision has and the pin does not.
  added : FixedArray[String]
  /// Paths both have, with other text.
  edited : FixedArray[String]
  /// Paths the pin has and that revision does not.
  removed : FixedArray[String]
  /// The skills whose directory any of those touch: their audit goes stale
  /// when the pin moves.
  skills : FixedArray[String]
  same : Bool
  next : String
}

///|
/// How `listing`, what `git ls-tree -r <revision>` printed for
/// `upstream_paths`, differs from the pinned files.
pub fn diff(listing : String, revision : String) -> Diff {
  let theirs : Map[String, String] = Map([])
  for line in listing.split("\n") {
    guard line.split_once("\t") is Some((head, path)) else { continue }
    let parts = head.split(" ").to_array()
    if parts.length() == 3 && parts[1] == "blob" {
      theirs[path.to_owned()] = parts[2].to_owned()
    }
  }
  let added = []
  let edited = []
  let removed = []
  let pinned : Map[String, String] = Map([])
  for file in @upstream.files {
    pinned[file.path] = file.blob
    match theirs.get(file.path) {
      None => removed.push(file.path)
      Some(blob) if blob != file.blob => edited.push(file.path)
      Some(_) => ()
    }
  }
  for path, _ in theirs {
    if !pinned.contains(path) {
      added.push(path)
    }
  }
  added.sort_by(@upstream.lexical)
  edited.sort_by(@upstream.lexical)
  removed.sort_by(@upstream.lexical)
  let skills = []
  for path in added + edited + removed {
    let parts = path.split("/").map(p => p.to_owned()).to_array()
    if parts.length() >= 4 && parts[0] == "skills" {
      let name = parts[2]
      if !skills.contains(name) {
        skills.push(name)
      }
    }
  }
  skills.sort_by(@upstream.lexical)
  let same = added.is_empty() && edited.is_empty() && removed.is_empty()
  {
    pinned: @upstream.revision,
    revision,
    added: FixedArray::from_array(added),
    edited: FixedArray::from_array(edited),
    removed: FixedArray::from_array(removed),
    skills: FixedArray::from_array(skills),
    same,
    next: if same {
      "Nothing to carry over: that revision's skills are the pinned ones."
    } else {
      "Read each change (`git -C <checkout> diff \{@upstream.revision} \{revision} -- skills`). Moving the pin is a change of its own: run scripts/vendor-upstream.sh on that checkout and revision, then audit again each skill listed, as `coverage` will name them stale."
    },
  }
}
