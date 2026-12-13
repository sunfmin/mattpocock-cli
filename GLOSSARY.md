# Glossary

- **Skill**: one skill file of the upstream, with its supporting files; named by its directory, as `help <skill>` takes it.
- **Pin**: the upstream revision this build carries, every file of it with its git blob id.
- **Digest**: the blob id of the list of a skill's files and their blob ids; an audit holds while the digest it recorded is the skill's.
- **Audit**: the table of every skill's steps, each a `Run` (a command does it), a `Plan` (fixed work, its command not built yet) or a `Judge` (judgement, with what needs it).
- **Coverage gap**: a way the audit falls short of the pin: missing, duplicate, stale, dangling, empty, planned or untested.
- **Design tree**: the decisions of a plan and what each depends on, which `grill` works.
- **Decision**: an item of a design tree, open until the person's answer settles it.
- **Frontier**: the open items whose prerequisites are all closed: what to ask, or start, now.
- **Round**: the frontier's questions asked together, in the grilling skill's format.
- **Ticket**: an item of a ticket list: open, claimed or done, blocked by other tickets.
- **Fixed point**: the commit, branch or tag a review measures the change from.
