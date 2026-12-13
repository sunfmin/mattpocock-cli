///|
/// Answers an op: the command its name picks, its refusal when it raises.
async fn ops(op : @core.Op) -> @core.Answer {
  let answered = Ok(op_json(op)) catch {
    @core.Refuse(faults) => Err(faults)
    @core.Report(json, faults) =>
      return @core.Answer::data(json, faults=faults.iter().collect())
    e =>
      Err([
        {
          code: Unreadable,
          message: "`\{op.name()}` failed: \{e}",
          fix: "read the message, fix what it names, and run the command again",
        },
      ])
  }
  match answered {
    Ok(json) => @core.Answer::data(json)
    Err(faults) => @core.Answer::faults(faults)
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
