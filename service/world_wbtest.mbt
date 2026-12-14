///|
async test "in_tmpdir removes its directory with what the body left in it" {
  let tmp = in_tmpdir("probe", tmp => {
    @fs.write_text(tmp + "/left", "left\n", create_mode=CreateOrTruncate)
    tmp
  })
  assert_false(@fs.exists(tmp), msg="left behind: \{tmp}")
}
