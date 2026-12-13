# Local, reversible writes only

Status: accepted

## Decision

A command reads, or plans, unless it is a write the caller asks for by name: `grill settle`, `grill reopen`, `tickets write`, `tickets remove`. A write takes `--dry-run`, answers its `undo`, writes only on the caller's machine, and never overwrites or removes a file whose text it did not write.

The tool publishes nothing to an issue tracker and reaches no network: external effects stay in the project's own workflow. The agent words the questions, chooses the dependencies and records the person's answer; the tool keeps the order and the format.

The wizard skill's writes of `.env` files and its handling of secrets are not carried forward: those steps are judgements in the audit, never commands.

## Considered

- Publishing tickets to GitHub or Linear from the tool: rejected, a remote write cannot be undone from here.
