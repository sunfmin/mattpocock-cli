# One audit of every step

Status: accepted

## Decision

`inventory/audit.mbt` is the one table of every skill's steps, in source order. `Run` names the command that does a step; `Plan` names the command planned for fixed work not built yet; `Judge` says exactly what in the step needs judgement. Each entry records the digest of its skill's files when it was audited.

`coverage` reports the table and refuses it with `coverage_gap` where it falls short of the pin: a skill missing or audited twice, a stale digest, an entry of no skill, a step naming no command, a step still planned, a judgement without a reason, or a command that a step runs with no test of the real binary answering and refusing. A test says which command it holds by its name: `<command> answers …` or `<command> refuses …`. `cmd/main/tests.mbt` lists the names, and a test fails while it differs from the sources.

## Considered

- A report written by hand: rejected, it drifts from the tests.
- Counting a skill's text in help as its steps done: rejected, help is guidance, not execution.

## Consequences

A `Plan` is a gap: a step is either done by a command or names what needs judgement, so the gate holds every fixed step executable. Moving the pin makes each skill whose files moved `stale` until it is audited again.
