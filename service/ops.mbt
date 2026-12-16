///|
/// Answers an op: the command its name picks, its report, or a refusal of
/// what it raised that is none.
async fn ops(op : @core.Op) -> @core.Answer {
  @core.Answer::data(op_json(op)) catch {
    @core.Refuse(_) as refused => raise refused
    @core.Report(json, faults) =>
      @core.Answer::data(json, faults=faults.iter().collect())
    e =>
      @core.refuse(
        Unreadable,
        "`\{op.name()}` failed: \{e}",
        "read the message, fix what it names, and run the command again",
      )
  }
}

///|
/// Each op's command, by its name.
async fn op_json(op : @core.Op) -> Json {
  match op.command {
    "setup" => setup(op)
    "context" | "vocab" | "glossary" | "record" => domain(op)
    "diagnose" | "integration" | "tickets" => repair_op(op)
    "tracker" => tracker_op(op)
    "triage" | "brief" | "outofscope" | "map" | "paths" => triage_op(op)
    "review"
    | "spec"
    | "pr"
    | "design"
    | "architecture"
    | "file"
    | "branch"
    | "prototype" => author_op(op)
    "session"
    | "checks"
    | "steering"
    | "handoff"
    | "questionnaire"
    | "wizard"
    | "wiki" => session_op(op)
    "docs" | "pm" | "deepmodules" | "precommit" => project_op(op)
    "guardrails"
    | "shoehorn"
    | "exercises"
    | "teach"
    | "quiz"
    | "doc"
    | "ground"
    | "factory"
    | "skill" => craft_op(op)
    _ => op.unknown()
  }
}
