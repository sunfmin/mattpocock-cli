///|
test "the fixed text of the author commands is the pinned upstream's" {
  let review = @core.pinned("engineering/code-review/SKILL.md")
  assert_true(review.contains("`" + @core.review_standards_heading + "`"))
  assert_true(review.contains("`" + @core.review_spec_heading + "`"))
  assert_true(review.contains("\"" + @core.review_no_spec + "\""))
  assert_eq(@core.spec_sections(), [
    "Problem Statement", "Solution", "User Stories", "Implementation Decisions",
    "Testing Decisions", "Out of Scope", "Further Notes",
  ])
  assert_true(@core.spec_sections().contains(@core.spec_stories_section))
  assert_eq(@core.pr_doors(), ["one-way", "two-way"])
  assert_eq(@core.design_constraints().length(), 4)
  assert_eq(@core.design_outputs().length(), 5)
  assert_eq(@core.report_strengths(), [
    ("Strong", "emerald"),
    ("Worth exploring", "amber"),
    ("Speculative", "slate"),
  ])
  assert_eq(@core.report_categories(), [
    "in-process", "local-substitutable", "ports & adapters", "mock",
  ])
  assert_eq(@core.report_legend().length(), 4)
  assert_true(@core.report_scaffold().contains("{{repo name}}"))
}

///|
test "a remote's web address, from each URL form" {
  assert_eq(
    @core.branch_web("git@github.com:acme/shop.git"),
    Some("https://github.com/acme/shop"),
  )
  assert_eq(
    @core.branch_web("ssh://git@gitlab.example.com:2222/acme/shop.git"),
    Some("https://gitlab.example.com/acme/shop"),
  )
  assert_eq(
    @core.branch_web("https://github.com/acme/shop"),
    Some("https://github.com/acme/shop"),
  )
  assert_eq(@core.branch_web("/srv/git/shop.git"), None)
}
