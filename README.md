# mattpocock-cli

An unofficial CLI for agents working with Matt Pocock's skills: every one of the upstream's skills as a help topic, and the steps of them a program can do as commands (the frontier of a design tree, tickets in dependency order, a code review's material).

Based on [mattpocock/skills](https://github.com/mattpocock/skills), pinned to one revision. See the [upstream MIT license](LICENSE.upstream). Not made or endorsed by Matt Pocock. Its sibling for pstack's skills is [pstack-cli](https://github.com/sunfmin/pstack-cli).

## Install

```sh
brew install sunfmin/tap/mattpocock-cli
```

## Use

Run `mattpocock-cli --help`: it is the manual. Start from a skill, such as `mattpocock-cli help grilling`, and run `mattpocock-cli doctor` first on a new machine. The [agent skill](skills/mattpocock-cli/SKILL.md) points to the manual.

## Develop

One director coordinates work with `ringmaster` in one directory on one branch. When Slimfit needs a mutant record, the director uses `ringmaster start` to have a second agent pick from `slimfit check --mutants`. The director runs `./gate.sh` once and pushes the default branch directly if it passes. Track unfinished work in GitHub issues.

Only when the owner asks for a release, run `sendoff plan mattpocock-cli`. Review the commits, versions, order and any refusals, then run `sendoff run <plan id>`.

The decisions are in [docs/adr](docs/adr/), the terms in [GLOSSARY.md](GLOSSARY.md). To move the pin, run `scripts/vendor-upstream.sh <checkout> <revision>` after reading `mattpocock-cli upstream diff --help`, then audit again each skill `mattpocock-cli coverage` names stale.
