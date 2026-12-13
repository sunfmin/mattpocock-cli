# Carry the skills standalone, from a pin

Status: accepted

## Context

The owner asked for Matt Pocock's agent skills ([mattpocock/skills](https://github.com/mattpocock/skills), MIT) as one tool built on tide-cli, named after the upstream with `-cli` added, and for every part of them a program can do to be done by it. The sibling [pstack-cli](https://github.com/sunfmin/pstack-cli) does the same for pstack's skills, the same way.

The upstream, at revision 8497ce434abe59d36dc159ef47d46b4f84912c4f, holds 40 skill files: 20 engineering, 7 productivity, 4 misc and 9 in progress. Its plugin manifest lists only 27 of them.

## Decision

The tool carries every skill standalone: its text is in the binary, and it needs no installed skill, no clone of the upstream and no model at run time.

- `scripts/vendor-upstream.sh` writes every file under the upstream's skills directory, its license and its plugin manifest at one revision into `upstream/files.mbt`, each with its git blob id; a test holds each text to its id.
- The pin moves only when someone runs that script on a checkout they chose. `upstream diff` answers what another revision adds, edits and removes, and never moves the pin.
- Each skill is a help topic named exactly as the skill is, all four groups included, with its maturity and its supporting files; `grill-me` stays a skill of its own that hands over to `grilling`.

## Considered

- The skills as the runtime, or a model inside the tool: rejected, the tool must work offline without them.
- Only the plugin's 27 skills: rejected, the owner chose the whole inventory.
- Copies updated by hand: rejected, the pin makes each upgrade explicit.

## Undo

Stop invoking the tool and keep the upstream skills installed. The public copies cannot be recalled.
