///|
/// The root every scratch directory of this test process is made under;
/// `None` while no test holds it.
let root : Ref[String?] = { val: None, }

///|
/// How many scratch directories the root has held, naming the next.
let made : Ref[Int32] = { val: 0, }

///|
/// How many running tests hold the root.
let holders : Ref[Int32] = { val: 0, }

///|
/// Takes hold of the scratch root for the running test. Begin each test
/// that makes a scratch directory, directly or through a helper, with
///
/// ```moonbit nocheck
/// @scratch.hold()
/// defer @scratch.release()
/// ```
///
/// so its directories are removed when it ends, pass or fail.
pub fn hold() -> Unit {
  holders.val += 1
}

///|
/// Lets go of the scratch root; the last test to let go removes it and
/// every directory made under it, even when the test was cancelled.
pub async fn release() -> Unit nocancel {
  @async.protect_from_cancel(() => {
    holders.val -= 1
    if holders.val > 0 {
      return
    }
    guard root.val is Some(dir) else { return }
    root.val = None
    @fs.remove(dir, recursive=true, allow_missing=true)
  })
}

///|
/// A new, empty scratch directory under the root; fails unless the running
/// test holds it (`hold`), as a directory made outside a hold would be left
/// behind.
pub async fn dir() -> String {
  if holders.val <= 0 {
    fail(
      "a scratch directory made outside a hold is left behind: begin the test with `@scratch.hold()` and `defer @scratch.release()`",
    )
  }
  let base = match root.val {
    Some(dir) => dir
    None => {
      let dir = @fs.tmpdir(prefix="\{@core.binary}-test-")
      // Another test may have made the root while this one waited: keep
      // theirs, so no root is made twice and orphaned.
      match root.val {
        Some(theirs) => {
          @fs.remove(dir, recursive=true, allow_missing=true)
          theirs
        }
        None => {
          root.val = Some(dir)
          dir
        }
      }
    }
  }
  made.val += 1
  let dir = "\{base}/\{made.val}"
  @fs.mkdir(dir)
  dir
}
