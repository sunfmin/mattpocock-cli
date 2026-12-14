///|
/// A test body that fails on purpose once it has made its directory, held
/// as every test that makes one holds it.
async fn failing(made : Ref[String]) -> Unit {
  @scratch.hold()
  defer @scratch.release()
  made.val = @scratch.dir()
  @fs.write_text(made.val + "/file", "kept?", create_mode=CreateOrTruncate)
  fail("on purpose")
}

///|
/// One test, as the tests of a process run at once and share the hold: a
/// second test here would hold it while this one looks.
async test "a directory outside a hold is refused, and a test that fails removes its own and the root" {
  let refused = try {
    @scratch.dir() |> ignore
    false
  } catch {
    _ => true
  }
  assert_true(refused)
  let made : Ref[String] = { val: "", }
  let failed = try {
    failing(made)
    false
  } catch {
    _ => true
  }
  assert_true(failed)
  assert_true(made.val != "")
  assert_false(@fs.exists(made.val))
  let root = match made.val.rev_find("/") {
    Some(i) => made.val[:i].to_owned()
    None => fail("no root: \{made.val}")
  }
  assert_false(@fs.exists(root))
}
