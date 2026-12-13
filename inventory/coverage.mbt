///|
/// One step as `coverage` reports it.
#derive(Eq, Debug)
pub(all) struct Covered {
  step : Step
  /// The tests of its command, for a step a command runs.
  tests : FixedArray[String]
}

///|
/// One skill as `coverage` reports it.
#derive(Eq, Debug)
pub(all) struct SkillCoverage {
  skill : Skill
  steps : FixedArray[Covered]
}

///|
/// Why the inventory does not cover the pinned upstream whole.
#derive(Eq, Debug)
pub(all) struct Gap {
  /// `missing`, `duplicate`, `stale`, `dangling`, `empty`, `planned` or
  /// `untested`.
  kind : String
  /// The skill or command it is about.
  name : String
  message : String
  fix : String
}

///|
/// What `coverage` answers.
#derive(Eq, Debug)
pub(all) struct Coverage {
  revision : String
  skills : FixedArray[SkillCoverage]
  run : Int32
  plan : Int32
  judge : Int32
  /// Each command planned and not built yet, with the number of steps it
  /// would do.
  planned : FixedArray[(String, Int32)]
  gaps : FixedArray[Gap]
}

///|
/// The coverage of the audit this build carries, against `commands`, every
/// command name of the binary (`grill next`, `help`, …), and `tests`, every
/// test name of its suite.
pub fn coverage(commands : Array[String], tests : Array[String]) -> Coverage {
  check(audit, commands, tests)
}

///|
/// The command of `commands` that `line` runs: the longest one it starts
/// with, at a word's end.
fn command_of(line : String, commands : Array[String]) -> String? {
  let mut best : String? = None
  for c in commands {
    if line == c || line.has_prefix(c + " ") {
      match best {
        Some(b) if b.length() >= c.length() => ()
        _ => best = Some(c)
      }
    }
  }
  best
}

///|
/// `entries`, each `(name, digest, steps)`, held to the pinned upstream, to
/// `commands` and to `tests`: every skill once, audited at its digest, each
/// step's command one the binary has, and each command run by a step tested
/// by its binary, a success (`<command> answers …`) and a refusal
/// (`<command> refuses …`).
pub fn check(
  entries : FixedArray[(String, String, FixedArray[Step])],
  commands : Array[String],
  tests : Array[String],
) -> Coverage {
  let skills = skills()
  let gaps = []
  let seen = []
  for entry in entries {
    if seen.contains(entry.0) {
      gaps.push(Gap::{
        kind: "duplicate",
        name: entry.0,
        message: "the inventory audits `\{entry.0}` twice",
        fix: "keep one entry of `\{entry.0}` in inventory/audit.mbt",
      })
    } else {
      seen.push(entry.0)
    }
    if !skills.iter().any(s => s.name == entry.0) {
      gaps.push({
        kind: "dangling",
        name: entry.0,
        message: "the inventory audits `\{entry.0}`, which the pinned upstream has no skill of",
        fix: "drop its entry, or pin the revision that has it",
      })
    }
  }
  let reported = []
  let mut run = 0
  let mut plan = 0
  let mut judge = 0
  let planned : Array[(String, Int32)] = []
  let untested = []
  for skill in skills {
    let mut found : (String, String, FixedArray[Step])? = None
    for entry in entries {
      if entry.0 == skill.name && found is None {
        found = Some(entry)
      }
    }
    guard found is Some(entry) else {
      gaps.push({
        kind: "missing",
        name: skill.name,
        message: "`\{skill.path}` has no entry in the inventory",
        fix: "audit every step of `\{skill.name}` into inventory/audit.mbt",
      })
      reported.push(SkillCoverage::{ skill, steps: [], })
      continue
    }
    if entry.1 != skill.digest {
      gaps.push({
        kind: "stale",
        name: skill.name,
        message: "`\{skill.name}` was audited at digest `\{entry.1}`; its files are `\{skill.digest}` now",
        fix: "audit `\{skill.name}` again against its files, then record `\{skill.digest}`",
      })
    }
    if entry.2.length() == 0 {
      gaps.push({
        kind: "empty",
        name: skill.name,
        message: "`\{skill.name}` is audited with no step",
        fix: "list every step of `\{skill.name}`",
      })
    }
    let steps = []
    for step in entry.2 {
      let tested = []
      match step {
        Run(title, line) => {
          run = run + 1
          match command_of(line, commands) {
            None =>
              gaps.push({
                kind: "dangling",
                name: skill.name,
                message: "`\{skill.name}`'s step \"\{title}\" runs `\{line}`, which is no command",
                fix: "name a command `--help` lists, or audit the step as a `Judge`",
              })
            Some(command) => {
              for t in tests {
                if t.has_prefix(command + " answers") ||
                  t.has_prefix(command + " refuses") {
                  tested.push(t)
                }
              }
              if !untested.contains(command) &&
                (
                  !tests.iter().any(t => t.has_prefix(command + " answers")) ||
                  !tests.iter().any(t => t.has_prefix(command + " refuses"))
                ) {
                untested.push(command)
                gaps.push({
                  kind: "untested",
                  name: command,
                  message: "`\{command}` lacks a test of the binary answering (`\{command} answers …`) or refusing (`\{command} refuses …`)",
                  fix: "add both tests of the real binary",
                })
              }
            }
          }
        }
        Plan(title, command) => {
          plan = plan + 1
          gaps.push({
            kind: "planned",
            name: skill.name,
            message: "`\{skill.name}`'s step \"\{title}\" is still planned (`\{command}`)",
            fix: "build `\{command}` and make the step a `Run`, or audit it again as a `Judge` saying what needs judgement",
          })
          match planned.search_by(p => p.0 == command) {
            Some(i) => planned[i] = (command, planned[i].1 + 1)
            None => planned.push((command, 1))
          }
        }
        Judge(title, why) => {
          judge = judge + 1
          if why.trim(chars=" ") == "" {
            gaps.push({
              kind: "empty",
              name: skill.name,
              message: "`\{skill.name}`'s step \"\{title}\" is a judgement with no reason",
              fix: "say exactly what in the step needs judgement",
            })
          }
        }
      }
      steps.push(Covered::{ step, tests: FixedArray::from_array(tested), })
    }
    reported.push({ skill, steps: FixedArray::from_array(steps), })
  }
  planned.sort_by((a, b) => @upstream.lexical(a.0, b.0))
  {
    revision: @upstream.revision,
    skills: FixedArray::from_array(reported),
    run,
    plan,
    judge,
    planned: FixedArray::from_array(planned),
    gaps: FixedArray::from_array(gaps),
  }
}

///|
/// The digest each skill's audit records: what `stale` compares.
pub fn digests() -> Array[(String, String)] {
  skills().map(s => (s.name, s.digest))
}
