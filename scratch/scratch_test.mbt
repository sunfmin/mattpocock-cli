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
/// Directories made at once, as tests that start together make their
/// first: the root each is under.
async fn made_at_once() -> Array[String] {
  @scratch.hold()
  defer @scratch.release()
  let dirs : Array[String] = []
  @async.with_task_group(group => {
    for _ in 0..<4 {
      group.spawn_bg(() => dirs.push(@scratch.dir()))
    }
  })
  dirs.map(d => {
    match d.rev_find("/") {
      Some(i) => d[:i].to_owned()
      None => d
    }
  })
}

///|
/// One test, as the tests of a process run at once and share the hold: a
/// second test here would hold it while this one looks.
async test "a directory outside a hold is refused; a failing test, and directories made at once, leave nothing" {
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
  for root in made_at_once() {
    assert_false(@fs.exists(root), msg="left behind: \{root}")
  }
}
