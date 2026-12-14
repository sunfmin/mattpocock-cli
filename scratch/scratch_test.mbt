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
async test "a test that fails still removes its scratch directory and the root" {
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

///|
async test "a scratch directory made outside a hold is refused" {
  let refused = try {
    @scratch.dir() |> ignore
    false
  } catch {
    _ => true
  }
  assert_true(refused)
}
