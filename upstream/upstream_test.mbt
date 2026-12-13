///|
test "a blob id is git's: `git hash-object` of the same text" {
  // `printf 'hello\n' | git hash-object --stdin`
  assert_eq(
    @upstream.blob_id("hello\n"),
    "ce013625030ba8dba906f756967f9e9ca394464a",
  )
  // `printf '' | git hash-object --stdin`
  assert_eq(@upstream.blob_id(""), "e69de29bb2d1d6434b8b29ae775ad8c2e48c5391")
}

///|
test "every pinned file is the text its blob id names" {
  let stale = []
  for file in @upstream.files {
    if @upstream.blob_id(file.text) != file.blob {
      stale.push(file.path)
    }
  }
  assert_eq(stale, [])
}

///|
test "lexical orders as a dictionary does, not shortest first" {
  let names = ["tdd", "git-guardrails", "new-skill", "a", "ab"]
  names.sort_by(@upstream.lexical)
  assert_eq(names, ["a", "ab", "git-guardrails", "new-skill", "tdd"])
}
