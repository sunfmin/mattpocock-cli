///|
/// One file a write makes, edits or removes, decided against the text it
/// held when read: a write applies only while the file still holds it.
#derive(Eq, Debug)
pub(all) enum FileChange {
  /// `path` made with `text`: refused when it is there with other text.
  Create(path~ : String, text~ : String)
  /// `path` changed from `before` to `after`.
  Edit(path~ : String, before~ : String, after~ : String)
  /// `path` removed while it holds `before`.
  Delete(path~ : String, before~ : String)
}

///|
pub fn FileChange::path(self : FileChange) -> String {
  match self {
    Create(path~, ..) | Edit(path~, ..) | Delete(path~, ..) => path
  }
}

///|
/// The change that writes `after` at `path`, which holds `before` (`None`
/// when it is not there); `None` when it already holds `after`.
pub fn change_to(
  path : String,
  before : String?,
  after : String,
) -> FileChange? {
  match before {
    None => Some(Create(path~, text=after))
    Some(b) if b == after => None
    Some(b) => Some(Edit(path~, before=b, after~))
  }
}

///|
/// The shell line that takes `change` back, run from anywhere once `path`
/// is absolute.
pub fn FileChange::undo(self : FileChange) -> String {
  match self {
    Create(path~, ..) => "rm -- \{shell_word(path)}"
    Edit(path~, before~, ..) | Delete(path~, before~) =>
      "printf '%s' \{shell_word(before)} > \{shell_word(path)}"
  }
}

///|
/// What a write answers: each change, whether it was made, and its undo,
/// the last change's first.
pub fn changes_json(
  changes : Array[FileChange],
  write : Bool,
  extra : Map[String, Json],
) -> Json {
  let object : Map[String, Json] = {
    "write": Json::boolean(write),
    "changed": Json::boolean(write && !changes.is_empty()),
    "changes": Json::array(
      changes.map(c => {
        match c {
          Create(path~, text~) =>
            {
              "path": Json::string(path),
              "action": "create",
              "text": Json::string(text),
            }
          Edit(path~, after~, ..) =>
            {
              "path": Json::string(path),
              "action": "edit",
              "text": Json::string(after),
            }
          Delete(path~, ..) =>
            { "path": Json::string(path), "action": "delete" }
        }
      }),
    ),
    "undo": json_texts(changes.rev().map(c => c.undo())),
  }
  for key, value in extra {
    object[key] = value
  }
  if !write {
    object["next"] = Json::string(
      "This is a preview: nothing was written. Show it to the person; once they approve, run the same command with `--write`.",
    )
  }
  Json::object(object)
}

///|
/// `change` with its path taken under `dir`.
pub fn FileChange::at(self : FileChange, dir : String) -> FileChange {
  let under = fn(path : String) {
    if dir == "." || dir == "" || path.has_prefix("/") {
      path
    } else {
      dir.trim_end(chars="/").to_owned() + "/" + path
    }
  }
  match self {
    Create(path~, text~) => Create(path=under(path), text~)
    Edit(path~, before~, after~) => Edit(path=under(path), before~, after~)
    Delete(path~, before~) => Delete(path=under(path), before~)
  }
}

///|
/// The change `change_to` decided, as the list a write takes: none when the
/// file already holds its text.
pub fn changes_to(
  path : String,
  before : String?,
  after : String,
) -> Array[FileChange] {
  match change_to(path, before, after) {
    Some(c) => [c]
    None => []
  }
}
