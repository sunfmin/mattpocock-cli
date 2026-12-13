///|
/// The manual's topics of the pinned upstream: `upstream`, then one per
/// group, one per skill, and one per supporting file, `<skill>/<file>`.
pub fn topics(binary : String) -> Array[@help.Topic] {
  let skills = skills()
  let out = [@help.Topic::new("upstream", upstream_topic(binary, skills))]
  for group in Group::all() {
    match @upstream.find("skills/\{group.name()}/README.md") {
      Some(readme) =>
        out.push(
          @help.Topic::new(
            group.name(),
            "The upstream's `\{group.name()}` group, as its README describes it.\n\n" +
            headings(readme.text),
          ),
        )
      None => ()
    }
  }
  for skill in skills {
    out.push(@help.Topic::new(skill.name, skill_topic(binary, skill)))
  }
  for skill in skills {
    let dir = skill.path.strip_suffix("SKILL.md").unwrap().to_owned()
    for path in skill.supporting {
      guard @upstream.find(path) is Some(file) else { continue }
      let rest = path.strip_prefix(dir).unwrap().to_owned()
      out.push(
        @help.Topic::new(
          "\{skill.name}/\{rest}",
          "Supporting file `\{rest}` of the skill `\{skill.name}`, as the pinned upstream has it.\n\n" +
          supporting_text(rest, file.text),
        ),
      )
    }
  }
  out
}

///|
fn upstream_topic(binary : String, skills : Array[Skill]) -> String {
  let out = StringBuilder()
  out.write_string(
    (
      $|The skills this tool carries are Matt Pocock's, from \{@upstream.repository} at revision `\{@upstream.revision}`, used under the MIT license below.
      $|
      $|This tool is unofficial: it is not made or endorsed by Matt Pocock. It carries each skill's text as the pinned revision has it, and does by itself the steps a program can do. `\{binary} coverage` answers how it carries every step; `\{binary} upstream diff` answers what changed upstream since the pin.
      $|
      $|## Skills
      $|
      $|| Skill | Group | Upstream | Started by |
      $|| --- | --- | --- | --- |
      $|
    ),
  )
  for skill in skills {
    out.write_string(
      "| `\{skill.name}` | \{skill.group.name()} | \{maturity(skill)} | \{if skill.by_hand { "a person" } else { "a person or the model" }} |\n",
    )
  }
  out.write_string("\n## License\n\n```\n")
  match @upstream.find("LICENSE") {
    Some(license) =>
      out.write_string(license.text.trim_end(chars="\n").to_owned())
    None => ()
  }
  out.write_string("\n```")
  out.to_string()
}

///|
/// How settled a skill is upstream.
pub fn maturity(skill : Skill) -> String {
  match (skill.group, skill.listed) {
    (InProgress, _) => "in progress, not published"
    (_, true) => "published in the plugin"
    (_, false) => "in the repository, not in the plugin"
  }
}

///|
fn skill_topic(binary : String, skill : Skill) -> String {
  let out = StringBuilder()
  let description = skill.description.trim_end(chars=" ").to_owned()
  out.write_string(description)
  if !(description.has_suffix(".") ||
    description.has_suffix("!") ||
    description.has_suffix("?")) {
    out.write_string(".")
  }
  out.write_string(
    "\n\nUpstream: `\{skill.path}` at `\{@upstream.revision}` ([upstream](help:upstream)). Group: `\{skill.group.name()}`, \{maturity(skill)}.",
  )
  if skill.by_hand {
    out.write_string(
      " A person starts it: the model does not invoke it on its own.",
    )
  }
  out.write_string("\n\n## Steps in this tool\n\n")
  match audit_of(skill.name) {
    Some(steps) =>
      for i, step in steps {
        out.write_string("\{i + 1}. \{step_line(binary, step)}\n")
      }
    None => out.write_string("Not audited yet: follow the original guidance.\n")
  }
  if skill.supporting.length() > 0 {
    out.write_string("\n## Supporting files\n\n")
    let dir = skill.path.strip_suffix("SKILL.md").unwrap().to_owned()
    for path in skill.supporting {
      let rest = path.strip_prefix(dir).unwrap().to_owned()
      out.write_string("- [`\{rest}`](help:\{skill.name}/\{rest})\n")
    }
  }
  out.write_string("\n## Original guidance\n\n")
  match @upstream.find(skill.path) {
    Some(file) => out.write_string(headings(body(file.text)))
    None => ()
  }
  out.to_string().trim_end(chars="\n").to_owned()
}

///|
/// One step as the skill's page lists it.
pub fn step_line(binary : String, step : Step) -> String {
  match step {
    Run(title, command) =>
      "\{title}: run `\{binary} \{command}` (its `--help` first)."
    Plan(title, command) =>
      "\{title}: fixed work, planned as `\{binary} \{command}`, not built yet; do it by the original guidance."
    Judge(title, why) => "\{title}: judgement, yours or the person's: \{why}"
  }
}

///|
/// `text` with each `#` heading outside a code block made `##`, so it reads
/// as a page of the manual.
fn headings(text : String) -> String {
  let out = []
  let mut fenced = false
  for line in text.split("\n") {
    let trimmed = line.trim_start(chars=" ")
    if trimmed.has_prefix("```") || trimmed.has_prefix("~~~") {
      fenced = !fenced
    }
    if !fenced && line.has_prefix("# ") {
      out.push("#" + line.to_owned())
    } else {
      out.push(line.to_owned())
    }
  }
  out.join("\n").trim_end(chars="\n").to_owned()
}

///|
/// A supporting file's text as a page: Markdown as written, anything else in
/// a code block long enough to hold it.
fn supporting_text(name : String, text : String) -> String {
  if name.has_suffix(".md") {
    return headings(body(text))
  }
  let language = if name.has_suffix(".sh") {
    "sh"
  } else if name.has_suffix(".cjs") || name.has_suffix(".js") {
    "js"
  } else if name.has_suffix(".yaml") || name.has_suffix(".yml") {
    "yaml"
  } else {
    ""
  }
  let mut fence = "```"
  while text.contains(fence) {
    fence = fence + "`"
  }
  "\{fence}\{language}\n\{text.trim_end(chars="\n")}\n\{fence}"
}
