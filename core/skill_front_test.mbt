///|
/// The lines `@core.skill_front` refuses in the frontmatter `front`.
fn unparsed(front : String) -> Array[String] {
  @core.skill_front("---\n" + front + "---\n\nBody.\n").unwrap().unparsed
}

///|
test "skill_front refuses a plain value starting with a reserved character" {
  assert_eq(unparsed("name: x\ndescription: @x\n"), [
    "frontmatter line 3: a plain value starting with a reserved `@`",
  ])
  assert_eq(unparsed("name: x\ndescription: `x`\n"), [
    "frontmatter line 3: a plain value starting with a reserved ```",
  ])
}

///|
test "skill_front passes blank and comment lines" {
  assert_eq(unparsed("name: x\n\n# a comment\ndescription: y\n"), [])
}

///|
test "skill_front refuses a plain value's continuation holding `: `" {
  assert_eq(unparsed("name: x\ndescription: y\n  z: w\n"), [
    "frontmatter line 4: a plain value holding `: `, which YAML reads as a second mapping",
  ])
}

///|
test "skill_front refuses a line that is no `key: value`, by its line" {
  assert_eq(unparsed("name: x\njunk\n"), [
    "frontmatter line 3: `junk` is no `key: value`",
  ])
}

///|
test "skill_front passes a quoted value holding `: `" {
  let front = @core.skill_front("---\nname: x\ndescription: \"y: z\"\n---\n").unwrap()
  assert_eq(front.unparsed, [])
  assert_eq(front.description, "y: z")
}

///|
test "skill_front passes a frontmatter indented as a whole" {
  assert_eq(unparsed("  name: x\n  description: y\n"), [])
}

///|
test "skill_front reads no line after a block value as a plain value's" {
  assert_eq(unparsed("name: x\nd: >\n  y\n# c\n  z: w\n"), [])
}
