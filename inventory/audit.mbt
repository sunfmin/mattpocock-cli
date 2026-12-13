///|
/// Every skill's steps, as audited against its files at the digest recorded
/// beside them: `(name, digest, steps)`, one entry per upstream skill, in
/// path order. A step is `Run` where a command does it, `Plan` where it is
/// fixed work no command does yet, `Judge` where it needs judgement, which
/// its reason names. `coverage` holds this table to the pin.
let audit : FixedArray[(String, String, FixedArray[Step])] = [
  // skills/engineering/ask-matt/SKILL.md
  (
    "ask-matt",
    "f8c7b0b8ad3d328053e13a0eb7012e03486dbfc8",
    [
      Run(
        "Read a skill's SKILL.md before stating what it does or recommending a step be skipped",
        "help <skill-name>",
      ),
      Judge(
        "Place the user's situation on the main flow, an on-ramp, codebase health, the vocabulary layer or standalone",
        "which flow fits depends on reading the user's situation, which no rule over files can see",
      ),
      Judge(
        "Main flow step 1: /grill-with-docs when working in a working directory, else /grill-me",
        "whether the thing being sharpened lives in a repo is about the user's subject, not the current directory",
      ),
      Judge(
        "Branch: settle every question in conversation, or detour via /handoff, /prototype, /handoff back",
        "whether a question needs runnable code to answer (state, logic, a UI to see) is a design judgment",
      ),
      Judge(
        "Branch: multi-session build goes /to-spec, /to-tickets, then /implement per ticket or /implement-spec; else /implement",
        "sizing the build against one session, and choosing to drive or orchestrate, is the user's judgment",
      ),
      Judge(
        "Keep steps 1-3 in one context window; /compact at the nearest phase boundary if nearing the ~150k smart zone",
        "where a phase ends is defined as when you think 'we're done with that'",
      ),
      Judge(
        "Close the loop with /retro in the session it looks back on, before clearing",
        "whether a build went sideways enough to retro is the user's read of the session",
      ),
      Judge(
        "On-ramps: /triage only for issues you didn't create, /diagnosing-bugs for hard bugs, /wayfinder for huge foggy efforts",
        "whether a bug is hard or an effort is foggy and too big for one session is a judgment of the situation",
      ),
      Judge(
        "Codebase health and vocabulary: route to /improve-codebase-architecture, /domain-modeling or /codebase-design",
        "whether the problem is the words or the process needs understanding what the user is stuck on",
      ),
      Judge(
        "Phase boundary: ask the five questions in order, first yes wins (continue, /clear, /handoff, subagent, /compact)",
        "PHASE-BOUNDARIES.md says each question has taste in it and the same boundary can go two ways",
      ),
      Judge(
        "Standalone: recommend /grill-me, /grilling, /prototype, /research, /to-questionnaire, /wizard, /wait-what, /teach",
        "matching the situation to a standalone skill needs understanding what the user wants",
      ),
      Plan(
        "Precondition: check the repo is configured by /setup-matt-pocock-skills before the first engineering flow",
        "setup check",
      ),
    ],
  ),
  // skills/engineering/code-review/SKILL.md
  (
    "code-review",
    "b429d6443082c71d38a33ea9e18f9963f2d7029b",
    [
      Plan(
        "Check the issue tracker is configured; if not, tell the user to run /setup-matt-pocock-skills",
        "setup check",
      ),
      Judge(
        "Pin the fixed point the user named; ask for it if they gave none", "only the user knows which commit, branch or tag the review is measured from",
      ),
      Run(
        "Build the diff: git diff --merge-base <ref>, untracked files, and git log <ref>..HEAD",
        "review prepare",
      ),
      Run(
        "Confirm the ref resolves and the diff is non-empty before any sub-agent starts",
        "review prepare",
      ),
      Run(
        "Spec source 1: collect issue references (#123, Closes #45, !67) from the commit messages",
        "review prepare",
      ),
      Plan(
        "Fetch each referenced issue's body and comments through the tracker doc's workflow",
        "tracker read",
      ),
      Judge(
        "Spec source 2: use a path the user passed as an argument", "the argument is the user's, and it ranks above file candidates only by their word",
      ),
      Run(
        "Spec source 3: list spec file candidates under docs/, specs/, .scratch/ matching the branch or feature",
        "review prepare",
      ),
      Judge(
        "Spec source 4: pick the spec among the candidates, or ask the user; none means the Spec axis skips",
        "whether a candidate file is the originating spec needs reading it against the change",
      ),
      Run(
        "List standards sources, CODING_STANDARDS.md and CONTRIBUTING.md always included when present",
        "review prepare",
      ),
      Judge(
        "Confirm every other file that documents how code should be written", "recognising a doc as a coding standard (vs a README section, a design note) needs reading it",
      ),
      Run(
        "Carry the twelve-smell Fowler baseline into the Standards axis", "review prepare",
      ),
      Run(
        "Assemble the Standards and Spec sub-agent prompts: diff commands, commit list, sources, baseline, briefs",
        "review prepare",
      ),
      Judge(
        "Standards sub-agent: report documented-standard violations and baseline smells, hard vs judgment calls",
        "matching hunks against prose standards and smell heuristics is reading code",
      ),
      Judge(
        "Spec sub-agent: report missing/partial requirements, scope creep, and wrong-looking implementations",
        "deciding whether code meets a requirement needs reading both",
      ),
      Plan(
        "Skip the Spec sub-agent when no spec exists and note it in the final report",
        "review aggregate",
      ),
      Plan(
        "Present both reports verbatim under ## Standards and ## Spec, without merging or reranking",
        "review aggregate",
      ),
      Judge(
        "End with a one-line summary: findings per axis and the worst issue within each axis",
        "counting findings in free prose and choosing the worst within an axis is judgment",
      ),
    ],
  ),
  // skills/engineering/codebase-design/SKILL.md
  (
    "codebase-design",
    "ac568283a2620e650386db8b3af0c0e91742aa4e",
    [
      Plan(
        "Use the glossary terms exactly; flag component, service, unit, API, signature, boundary as substitutes",
        "vocab check",
      ),
      Judge(
        "Ask of each interface: fewer methods, simpler params, more complexity hidden?",
        "weighing an interface's size against what it hides is design judgment",
      ),
      Judge(
        "Apply the deletion test: would deleting the module concentrate complexity or just move it?",
        "imagining where complexity reappears across callers needs understanding the code",
      ),
      Judge(
        "Keep the interface as the test surface; no testing past it", "whether a test reaches past the interface needs reading the test and the module",
      ),
      Judge(
        "Introduce a seam only when something varies across it (two adapters, not one)",
        "whether a second adapter is justified depends on what the system actually varies",
      ),
      Judge(
        "Design for testability: accept dependencies, return results, small surface",
        "choosing what to inject and what to return is design",
      ),
      Judge(
        "DEEPENING: classify each dependency as in-process, local-substitutable, remote-owned or true external",
        "the category depends on what the dependency is and whether a local stand-in exists",
      ),
      Judge(
        "DEEPENING: keep internal seams private; don't expose them through the interface for tests",
        "telling an internal seam from the external one needs understanding the module",
      ),
      Judge(
        "DEEPENING: replace, don't layer; delete old shallow-module unit tests once interface tests exist",
        "which old tests the new interface tests supersede needs reading both suites",
      ),
      Judge(
        "DESIGN-IT-TWICE 1: frame the problem space (constraints, dependency categories, illustrative sketch) for the user",
        "stating a candidate's constraints and sketching them needs understanding the code",
      ),
      Judge(
        "DESIGN-IT-TWICE 2: write each sub-agent's technical brief (files, coupling, category, what sits behind the seam)",
        "describing the coupling and what sits behind the seam needs understanding the code",
      ),
      Plan(
        "DESIGN-IT-TWICE 2: assemble 3-4 prompts, one fixed design constraint each, with SKILL.md and GLOSSARY.md vocabulary",
        "design prompts",
      ),
      Judge(
        "DESIGN-IT-TWICE 2: each sub-agent designs a radically different interface, usage, hidden parts, trade-offs",
        "designing an interface is the creative work the pattern exists for",
      ),
      Judge(
        "DESIGN-IT-TWICE 3: present designs in sequence and compare by depth, locality and seam placement",
        "comparing designs on leverage and locality is judgment",
      ),
      Judge(
        "DESIGN-IT-TWICE 3: recommend the strongest design or a hybrid, opinionated",
        "the source asks for a strong read, not a menu",
      ),
    ],
  ),
  // skills/engineering/diagnosing-bugs/SKILL.md
  (
    "diagnosing-bugs",
    "a4c58ba6c129f2269ec70af555fcb024b615850e",
    [
      Plan(
        "Find GLOSSARY.md and the ADRs in the area being touched", "context find",
      ),
      Judge(
        "Redact every secret in shown commands, outputs and artifacts as <REDACTED>; build loops against env vars",
        "out of scope: secrets and .env writes are not carried forward; spotting a secret in arbitrary output needs reading it",
      ),
      Judge(
        "If the redacted output is not enough to diagnose, say so and ask the user",
        "whether the remaining signal suffices is a judgment about the bug",
      ),
      Judge(
        "Phase 1: build a feedback loop, trying the ten constructions in order (failing test ... HITL script)",
        "which seam reaches the bug and which construction can go red on it needs understanding the bug",
      ),
      Plan(
        "HITL loop: generate the script from step/capture lines on hitl-loop.template.sh and parse its KEY=VALUE output",
        "diagnose loop",
      ),
      Judge(
        "HITL loop: capture observations only, leave signing in to the user as a step",
        "telling an observation from a credential prompt needs reading what each step asks",
      ),
      Judge(
        "Tighten the loop: faster, sharper signal, more deterministic", "what to cache, narrow, pin or seed depends on the code under test",
      ),
      Plan(
        "Non-deterministic bugs: loop the trigger N times and report the reproduction rate",
        "diagnose repeat",
      ),
      Judge(
        "If no loop can be built: stop, list what was tried, ask for access, an artifact, or instrumentation",
        "deciding that every construction has failed is judgment",
      ),
      Plan(
        "Completion: one command already run, same verdict every run, finishing in seconds",
        "diagnose repeat",
      ),
      Judge(
        "Completion: the command is red-capable, driving the bug path and asserting the user's exact symptom",
        "whether an assertion matches the user's symptom needs understanding the report",
      ),
      Plan(
        "Phase 2: run the loop, watch it go red, confirm it reproduces across runs",
        "diagnose repeat",
      ),
      Judge(
        "Phase 2: confirm the failure is the one the user described, not a nearby one",
        "matching a failure to the user's description needs reading both",
      ),
      Plan(
        "Phase 2: capture the exact symptom (error message, output, timing) for later phases",
        "diagnose repeat",
      ),
      Judge(
        "Minimise: cut inputs, callers, config, data and steps one at a time until every element is load-bearing",
        "choosing what to cut and how to cut it needs understanding the repro",
      ),
      Judge(
        "Phase 3: generate 3-5 ranked, falsifiable hypotheses as 'If X is the cause, then ...'",
        "forming hypotheses about a cause is reasoning about code",
      ),
      Judge(
        "Phase 3: show the ranked list to the user before testing; proceed on own ranking if AFK",
        "the user's domain knowledge re-ranks it, and only they have it",
      ),
      Judge(
        "Phase 4: instrument one variable at a time, each probe mapped to a prediction; debugger before logs",
        "choosing where a probe distinguishes hypotheses needs understanding the code",
      ),
      Plan(
        "Phase 4: tag every debug log with a unique prefix such as [DEBUG-a4f2]",
        "diagnose tag",
      ),
      Judge(
        "Perf branch: establish a baseline measurement, then bisect", "what to measure (timing, profiler, query plan) depends on the regression",
      ),
      Judge(
        "Phase 5: decide whether a correct seam exists; if not, record that as the finding",
        "whether a seam exercises the real bug pattern needs understanding the call chain",
      ),
      Judge(
        "Phase 5: turn the minimised repro into a failing test at that seam", "writing the test is authoring code",
      ),
      Plan(
        "Phase 5: watch the test fail; if the red was forced by a mutation, diff against a pristine copy",
        "diagnose mutation",
      ),
      Judge("Phase 5: apply the fix", "the fix is authored code"),
      Plan(
        "Phase 5: watch the test pass, then re-run the Phase 1 loop on the original scenario",
        "diagnose repeat",
      ),
      Plan(
        "Phase 6: the original repro no longer reproduces and the regression test passes",
        "diagnose repeat",
      ),
      Plan(
        "Phase 6: no [DEBUG-...] instrumentation remains (grep the prefix)", "diagnose cleanup",
      ),
      Judge(
        "Phase 6: delete throwaway prototypes or move them to a marked debug location",
        "which files were throwaway is known only from the session",
      ),
      Judge(
        "Phase 6: state the hypothesis that proved correct in the commit or PR message",
        "stating the cause in prose is writing",
      ),
    ],
  ),
  // skills/engineering/domain-modeling/SKILL.md
  (
    "domain-modeling",
    "5845dcc4844eb5878d71fb340533bf24f96ba647",
    [
      Plan(
        "Infer the layout: GLOSSARY-MAP.md means multi-context, a root GLOSSARY.md single, neither means create lazily",
        "context find",
      ),
      Judge(
        "With several contexts, infer which one the topic relates to; ask if unclear",
        "relating a topic to a bounded context needs understanding both",
      ),
      Judge(
        "Challenge a term that conflicts with GLOSSARY.md the moment the user uses it",
        "whether the user's meaning differs from the defined one needs understanding both",
      ),
      Judge(
        "Sharpen vague or overloaded terms by proposing a precise canonical term",
        "picking the canonical word is a naming decision",
      ),
      Judge(
        "Stress-test domain relationships with invented edge-case scenarios", "inventing scenarios that probe a boundary needs understanding the domain",
      ),
      Judge(
        "Cross-reference what the user states with the code and surface contradictions",
        "deciding whether code agrees with a stated rule needs reading the code",
      ),
      Judge(
        "Write the resolved term: tight 1-2 sentence definition of what it IS, _Avoid_ list, project-specific only",
        "defining a term and judging it project-specific rather than general is domain judgment",
      ),
      Plan(
        "Update GLOSSARY.md inline in GLOSSARY-FORMAT, creating it lazily; bold other glossary terms",
        "glossary add",
      ),
      Plan(
        "Check GLOSSARY.md stays in format: H1, description, ## Language, **Term**: entries, _Avoid_ lines",
        "glossary check",
      ),
      Judge(
        "Keep GLOSSARY.md free of implementation details", "telling a domain definition from an implementation note needs reading it",
      ),
      Judge(
        "Offer an ADR only when hard to reverse, surprising without context, and a real trade-off",
        "all three criteria are judgments about the decision",
      ),
      Plan(
        "Write the ADR as docs/adr/NNNN-slug.md, next number, directory created lazily, title plus 1-3 sentences",
        "record new",
      ),
      Judge(
        "When code moves on from an ADR: new ADR with the old approach under Considered Options, delete the old",
        "deciding the code has moved on from a decision needs reading both",
      ),
    ],
  ),
  // skills/engineering/grill-with-docs/SKILL.md
  (
    "grill-with-docs",
    "d065274a5d38efcd6dd67ba53b74fbadadb727d1",
    [
      Run("Load grilling's guidance", "help grilling"),
      Run("Load domain-modeling's guidance", "help domain-modeling"),
      Run(
        "Delegate to grilling's steps: compute each round's frontier and render it",
        "grill next",
      ),
      Run(
        "Delegate to grilling's steps: record each answer the user gives", "grill settle",
      ),
      Judge(
        "Delegate to domain-modeling's steps: sharpen terms and update GLOSSARY.md and ADRs as decisions land",
        "see domain-modeling: challenging and defining terms is domain judgment",
      ),
    ],
  ),
  // skills/engineering/implement-spec/SKILL.md
  (
    "implement-spec",
    "972569d4201cfa4cbdae01e9628d5b8b4c253389",
    [
      Plan(
        "Check the issue tracker is configured; if not, tell the user to run /setup-matt-pocock-skills",
        "setup check",
      ),
      Judge(
        "Read the spec and tickets to understand the task graph", "understanding what each ticket asks needs reading its prose",
      ),
      Plan(
        "Export the spec's tickets with their blocking edges and states from the tracker into tickets.json",
        "tracker export",
      ),
      Judge(
        "Optionally run an exploration subagent that saves notes outside the repo for all implementers",
        "whether the tickets need exploration first is a judgment",
      ),
      Plan("Create the integration branch", "integration branch"),
      Run("Compute the ready frontier of tickets", "tickets ready"),
      Plan(
        "Start one implementer per ready ticket in its own worktree and branch, based on the integration branch",
        "integration worktree",
      ),
      Plan(
        "Implementer: confirm the worktree is based on the integration branch, reset onto it if not",
        "integration worktree",
      ),
      Run("Implementer: build the ticket by tdd's guidance", "help tdd"),
      Plan(
        "Implementer: merge the integration tip into its own branch before reporting done",
        "integration merge",
      ),
      Plan(
        "Merger: merge a finished implementer's branch into the integration branch, refusing on conflict",
        "integration merge",
      ),
      Plan(
        "Open a draft PR after the first merge, closing the spec and tickets, when the tracker closes by PR",
        "integration pr",
      ),
      Plan("Mark the ticket done once its work is merged", "tickets mark"),
      Run(
        "Recompute the frontier and start implementers for newly ready tickets",
        "tickets ready",
      ),
      Run(
        "All tickets done: run code-review steps 1-3 against the integration branch",
        "review prepare",
      ),
      Judge(
        "Fix every issue the review raised in one fresh implementer subagent", "fixing review findings is authoring code",
      ),
      Judge(
        "Draft PR: rewrite its body, keeping the closing references", "the body is prose describing the change (see pr)",
      ),
      Plan(
        "Draft PR: comment the review's reports on it and mark it ready for review",
        "integration pr",
      ),
      Plan(
        "No PR: resolve each ticket the way the tracker closes work and report the integration branch",
        "tracker close",
      ),
      Plan("Clean up all implementer worktrees", "integration worktree"),
    ],
  ),
  // skills/engineering/implement/SKILL.md
  (
    "implement",
    "216cf01cb6c8067d19da097896c2bd0ecb8d2e3f",
    [
      Plan(
        "Fetch a passed ticket reference (and its spec) from the tracker and state its title",
        "tracker read",
      ),
      Judge(
        "If the ticket reference is ambiguous, ask", "which ticket the user meant is theirs to say",
      ),
      Run("Build at pre-agreed seams by tdd's guidance", "help tdd"),
      Plan(
        "Run typechecking and single test files regularly, and the full suite once at the end",
        "checks run",
      ),
      Judge(
        "Commit the work to the current branch", "the commit message has to say what the change amounts to",
      ),
      Run("Review the work with code-review", "review prepare"),
      Judge(
        "Commit any review fixes on top", "which findings to fix and how is judgment",
      ),
    ],
  ),
  // skills/engineering/improve-codebase-architecture/SKILL.md
  (
    "improve-codebase-architecture",
    "6917c0a502aa2a35069174a78e738082dc79b309",
    [
      Run(
        "Load codebase-design's vocabulary and principles", "help codebase-design",
      ),
      Plan(
        "Use module, interface, depth, seam, adapter, leverage, locality exactly; flag drift to component/service/API/boundary",
        "vocab check",
      ),
      Plan(
        "Find GLOSSARY.md and the ADRs in docs/adr/ in the area being touched", "context find",
      ),
      Judge(
        "Scope: take the direction the user named (a module, subsystem, pain point), if any",
        "the direction is the user's",
      ),
      Plan(
        "Otherwise rank hot spots: files and areas changed most over a stretch of git log",
        "architecture hotspots",
      ),
      Judge(
        "Decide where to look; widen the net if changes are scattered", "whether a ranking shows a clear hot spot is judgment",
      ),
      Judge(
        "Walk the codebase in a fresh sub-agent, noting friction: bouncing modules, shallow interfaces, leaks, untested parts",
        "exploring organically for friction is reading code",
      ),
      Judge(
        "Apply the deletion test to every suspected shallow module", "see codebase-design: imagining deletion needs understanding the code",
      ),
      Plan(
        "Write the HTML-REPORT scaffold to <tmpdir>/architecture-review-<timestamp>.html",
        "architecture report",
      ),
      Judge(
        "Per candidate: files, one-sentence problem and solution, wins, strength, dependency category",
        "naming the friction and the deepening is design judgment",
      ),
      Judge(
        "Draw each before/after diagram (Mermaid, boxes, cross-section, mass, call-graph collapse)",
        "choosing and drawing the view that shows the shallowness is design",
      ),
      Plan(
        "Render each card in the HTML-REPORT layout: badges, mono file list, wins of at most 6 words, ADR callout",
        "architecture report",
      ),
      Judge(
        "Surface a candidate that contradicts an ADR only when the friction warrants reopening it",
        "weighing friction against a recorded decision is judgment",
      ),
      Judge(
        "End with a Top recommendation: which candidate first and why", "ranking candidates is judgment",
      ),
      Plan(
        "Open the report for the user and give its absolute path", "file open",
      ),
      Judge(
        "Ask which candidate to explore; propose no interfaces yet", "the pick is the user's",
      ),
      Run("Grilling loop: load grilling's guidance", "help grilling"),
      Run(
        "Grilling loop: load domain-modeling's guidance", "help domain-modeling",
      ),
      Run(
        "Delegate to grilling's steps for the picked candidate's decision tree",
        "grill next",
      ),
      Plan(
        "Add a new or sharpened term to GLOSSARY.md, creating it lazily", "glossary add",
      ),
      Judge(
        "On a load-bearing rejection, offer an ADR so future reviews don't re-suggest it",
        "telling a load-bearing reason from an ephemeral one is judgment",
      ),
      Plan("Write the accepted ADR as docs/adr/NNNN-slug.md", "record new"),
      Run(
        "Explore alternative interfaces with codebase-design's design-it-twice pattern",
        "help codebase-design",
      ),
    ],
  ),
  // skills/engineering/pr/SKILL.md
  (
    "pr",
    "277f4c7f5a3a6ed5dc42829af498b9d56d1ecc46",
    [
      Plan(
        "Lay the body out in the template: ## Summary, ## Evidence (Before/After), ## Merge Danger (Door, Blast Radius)",
        "pr assemble",
      ),
      Plan(
        "Use GLOSSARY.md's domain terms, not their _Avoid_ synonyms", "vocab check",
      ),
      Judge(
        "Skip preambles and keep prose brief", "brevity of prose is a writing judgment",
      ),
      Judge(
        "Summary: pick the smallest view (pseudocode, call tree, component tree, file tree, Mermaid, diff, full block)",
        "which view makes the key point clear depends on the change",
      ),
      Judge(
        "Summary: place each visual next to its text; keep only the calls, files and boundaries needed",
        "deciding what is needed is judgment",
      ),
      Judge(
        "Evidence: a before and after, screenshots when visual, else the test that now fails then passes",
        "choosing evidence that proves the change works needs understanding it",
      ),
      Judge(
        "Merge Danger: call it a one-way or two-way door", "reversibility of a change is a judgment about its effects",
      ),
      Judge(
        "Merge Danger: name the blast radius in one word, considering all possibilities",
        "foreseeing impact on consumers, layout, mobile is judgment",
      ),
    ],
  ),
  // skills/engineering/prototype/SKILL.md
  (
    "prototype",
    "f3a60f19f785433139115bcd40bc8220876a5f3f",
    [
      Judge(
        "Pick the branch: logic/state question goes to LOGIC.md, look question to UI.md; ask if the user is around",
        "which question is being asked needs reading the user's prompt",
      ),
      Judge(
        "If ambiguous and the user unreachable, default by surrounding code and state the assumption at the top",
        "whether the surrounding code is a backend module or a page is a reading",
      ),
      Judge(
        "Throwaway and marked: locate it near where it will be used, named as a prototype, per routing convention",
        "where the real use is and what the project's convention is need reading the repo",
      ),
      Judge(
        "Trivial to run: one task-runner command for UI, a double-clickable HTML file for logic",
        "wiring into the project's task runner depends on its setup",
      ),
      Judge(
        "No persistence by default; if the question involves a database, a scratch one named 'PROTOTYPE, wipe me'",
        "whether the question involves persistence is a reading of it",
      ),
      Judge(
        "Skip the polish: no tests, minimal error handling, no abstractions", "what counts as needed to make it runnable is judgment",
      ),
      Judge(
        "Surface the full relevant state after every action or variant switch", "which state is relevant depends on the question",
      ),
      Judge(
        "Capture: fold any validated decision into the real code", "folding a decision into production code is authoring",
      ),
      Plan(
        "Capture: commit the prototype to a throwaway prototype/<name> branch off main, pointer on the implementation issue",
        "branch capture",
      ),
      Judge(
        "Capture the answer: the verdict and the question it settled, in the issue or a commit",
        "stating the verdict is writing",
      ),
      Judge(
        "LOGIC 1: state the state model and question in one paragraph in a visible intro",
        "framing the question is judgment",
      ),
      Judge(
        "LOGIC 2: isolate the logic in a pure portable module, shaped as reducer, machine, functions or class",
        "picking the shape that fits the question is design",
      ),
      Judge(
        "LOGIC 3: label everything in domain language for a non-developer", "translating code into the business's words needs understanding both",
      ),
      Plan(
        "LOGIC 3: build the one-file shell: title, state panel, free-play buttons, walkthrough tabs that reset state",
        "prototype shell",
      ),
      Judge(
        "LOGIC 3: choose scenarios showing the awkward cases: happy path, tricky edge, an illegal attempt",
        "which cases are awkward is a judgment about the model",
      ),
      Plan("LOGIC 4: hand the file over or open it for them", "file open"),
      Judge(
        "LOGIC 4: add new actions or scenarios the user asks for", "extending the model is authoring",
      ),
      Judge(
        "LOGIC 5: lift the validated module into the real code; the shell rides to the throwaway branch",
        "lifting the module into production is authoring",
      ),
      Judge(
        "UI: choose sub-shape A (variants on an existing page) or B (new throwaway route, last resort)",
        "whether a plausible host page exists needs reading the app",
      ),
      Judge(
        "UI 1: state the question and pick N variants (default 3, at most 5), written as a one-line plan",
        "how many radically different options the question supports is judgment",
      ),
      Judge(
        "UI 2: generate structurally different variants VariantA..N in the project's styling system",
        "designing layouts is creative work",
      ),
      Judge(
        "UI 3: wire a switcher on ?variant= keeping existing data fetching above it",
        "adapting it to the project's framework and router is code authoring",
      ),
      Judge(
        "UI 4: build the floating bottom switcher: wrap-around arrows, keyboard, URL param, hidden in production",
        "the behaviour is fixed but implementing it in the project's router and shared-UI location is authoring",
      ),
      Judge(
        "UI 5: hand over the URL and variant keys; collect which parts of which variants the user wants",
        "the user's preference is theirs",
      ),
      Judge(
        "UI 6: fold the winner into the page or promote it to a real route, rewritten properly",
        "rewriting prototype code for production is authoring",
      ),
      Plan(
        "UI 6: move the full variant set and switcher onto the throwaway branch, out of main",
        "branch capture",
      ),
    ],
  ),
  // skills/engineering/research/SKILL.md
  (
    "research",
    "06fa06d2125ac01a2e37cbf0d7afd91b8379ffe2",
    [
      Judge(
        "Run the research in a background agent with a fresh context window", "phrasing the question for the agent needs understanding what the user asked",
      ),
      Judge(
        "Investigate against primary sources, following every claim back to the source that owns it",
        "judging which source owns a claim and whether it supports it is reading",
      ),
      Judge(
        "Write the findings to one Markdown file, citing each claim's source", "writing findings is prose",
      ),
      Judge(
        "Save it where the repo keeps such notes; if no convention, somewhere sensible, and say where",
        "recognising an unwritten notes convention needs reading the repo",
      ),
    ],
  ),
  // skills/engineering/retro/SKILL.md
  (
    "retro",
    "86b43f74db00f1dbaca85d84b05ea776620db489",
    [
      Run(
        "Load writing-for-agents as the style guide for steering files", "help writing-for-agents",
      ),
      Plan(
        "Find the primary sources: the specified session's logs on this machine, defaulting to the current session",
        "session find",
      ),
      Judge(
        "Navigation: where did the agent take long to find information; would a navigation pointer help?",
        "reading a transcript for wasted search is interpretation",
      ),
      Plan(
        "Automated checks: read the repo's check scripts and CI; flag a repo with no pre-commit hook and no CI guardrail",
        "checks inventory",
      ),
      Judge(
        "Automated checks: which of the agent's mistakes an existing or new check could have caught",
        "linking a mistake to a check needs understanding both",
      ),
      Judge(
        "Coding standards: classify each missed violation mechanical (build a check) or judgment (CODING_STANDARDS.md)",
        "the classification itself is the judgment the step asks for",
      ),
      Plan(
        "Global AGENTS.md: measure repo and global CLAUDE.md/AGENTS.md size to see whether it is particularly large",
        "steering measure",
      ),
      Judge(
        "Global AGENTS.md: which steering instructions belong in coding standards or checks instead",
        "deciding where an instruction belongs needs reading it",
      ),
      Plan(
        "Tool economy: rank the session's tool calls by the tokens they returned",
        "session costs",
      ),
      Judge(
        "Tool economy: which expensive calls or token-hungry tools could be streamlined",
        "whether a call could be cheaper needs understanding its purpose",
      ),
      Judge(
        "No-ops: find steering instructions that don't change the agent's behaviour",
        "a no-op is model-relative; the source says it is settled by running the document",
      ),
      Judge(
        "Information access: where a crucial piece of information was unavailable (logs, read-only services)",
        "spotting a missing source in a transcript is interpretation",
      ),
      Judge(
        "Present the candidates to the user, most severe first", "ranking severity is judgment",
      ),
      Plan(
        "Reference: add navigation pointers to docs when CODING_STANDARDS.md passes 1,000 lines",
        "steering measure",
      ),
    ],
  ),
  // skills/engineering/setup-matt-pocock-skills/SKILL.md
  (
    "setup-matt-pocock-skills",
    "3bcd720d603eefdc5b355d82bd80a3e3a35a31a2",
    [
      Plan(
        "Explore: git remote host, CLAUDE.md/AGENTS.md and ## Agent skills, GLOSSARY and legacy CONTEXT files, ADR dirs",
        "setup explore",
      ),
      Plan(
        "Explore: docs/agents/ prior output, .scratch/ local-tracker sign, and whether the triage skill is installed",
        "setup explore",
      ),
      Judge(
        "Explore: count the repo's bounded contexts", "a bounded context in the DDD sense is a design judgment",
      ),
      Judge(
        "Offer to git mv a legacy CONTEXT.md / CONTEXT-MAP.md to its GLOSSARY name",
        "the user accepts or declines the rename",
      ),
      Plan(
        "On yes: git mv the legacy files and rewrite those names in docs/agents/domain.md",
        "setup migrate",
      ),
      Plan(
        "Present findings: summarise what is present and what is missing", "setup explore",
      ),
      Plan(
        "Section A: propose GitHub or GitLab from the git remote, else offer GitHub, GitLab, local markdown, other",
        "setup explore",
      ),
      Judge(
        "Section A: the user picks the tracker; for Other, they describe the workflow in one paragraph",
        "the user's answer is theirs alone",
      ),
      Plan(
        "Section A: for GitHub/GitLab with no matching remote, git init / git remote add, then check gh/glab repo view",
        "setup remote",
      ),
      Judge(
        "Section A: get the repo URL from the user when no remote points at the host",
        "only the user knows the URL",
      ),
      Plan(
        "Section B: skip it when the triage skill isn't installed", "setup explore",
      ),
      Judge(
        "Section B: ask 'keep the default triage labels?' and collect overrides on no",
        "the user's answer is theirs alone",
      ),
      Judge(
        "Section C: default single-context; offer multi-context only when several contexts were found and confirm",
        "the bounded-context count and the layout choice are judgment and the user's",
      ),
      Plan(
        "Step 3: draft the ## Agent skills block and docs/agents/*.md from the seed templates for review",
        "setup write",
      ),
      Judge(
        "Step 3: let the user edit the drafts before writing", "the edits are the user's",
      ),
      Plan(
        "Step 4: pick the file: CLAUDE.md, else AGENTS.md; never create one when the other exists",
        "setup write",
      ),
      Judge(
        "Step 4: if neither exists, ask the user which to create", "the source forbids picking for them",
      ),
      Plan(
        "Step 4: upsert the ## Agent skills block in place; triage sub-block only when Section B ran; GitLab MR line",
        "setup write",
      ),
      Plan(
        "Step 4: create each configured label the GitHub/GitLab tracker lacks", "setup labels",
      ),
      Plan(
        "Step 4: write docs/agents/issue-tracker.md, triage-labels.md, domain.md from the seed templates",
        "setup write",
      ),
      Judge(
        "Step 4: for an Other tracker, write docs/agents/issue-tracker.md from the user's description",
        "turning a prose description into a tracker doc is writing",
      ),
      Plan(
        "Step 5: report completion and that docs/agents/*.md may be edited directly",
        "setup write",
      ),
      Plan(
        "Seed rule (GitHub): before the first issue create, check gh repo view --json nameWithOwner; refuse mattpocock/skills",
        "tracker publish",
      ),
      Judge(
        "Seed rule (GitHub): confirm with the user when the target repo is not theirs",
        "ownership intent is the user's",
      ),
      Plan(
        "Seed rule (domain.md): read GLOSSARY.md or GLOSSARY-MAP.md and ADRs before exploring; proceed silently if absent",
        "context find",
      ),
      Judge(
        "Seed rule (domain.md): surface output that contradicts an ADR", "detecting a contradiction with a decision needs reading both",
      ),
    ],
  ),
  // skills/engineering/tdd/SKILL.md
  (
    "tdd",
    "57252a942949792d40bcf9991056a700831428b4",
    [
      Plan(
        "Find GLOSSARY.md and the ADRs in the area being touched", "context find",
      ),
      Judge(
        "Write down the seams under test, each with a one-line note on what it catches and misses",
        "choosing where testing effort lands needs understanding the code",
      ),
      Judge(
        "Confirm the seams with the user; no test at an unconfirmed seam", "agreement is the user's",
      ),
      Run(
        "When the interface's shape is in question, consult codebase-design", "help codebase-design",
      ),
      Judge(
        "Write tests through public interfaces that read like specifications (tests.md)",
        "writing a test is authoring",
      ),
      Judge(
        "Avoid implementation-coupled, tautological, mock-drift tests and horizontal slicing",
        "recognising these needs reading the test against the code",
      ),
      Judge(
        "Mock only at system boundaries, SDK-style (mocking.md)", "what counts as a system boundary depends on the system",
      ),
      Plan(
        "Red before green: run the new test and see it fail, then pass after the minimal code",
        "checks run",
      ),
      Judge(
        "Write only enough code to pass; one seam, one test, one minimal implementation per cycle",
        "what is minimal is judgment",
      ),
      Judge(
        "Leave refactoring to the review stage", "telling refactoring from making a test pass needs reading the change",
      ),
    ],
  ),
  // skills/engineering/to-spec/SKILL.md
  (
    "to-spec",
    "caf4d5fcf0e5c7ca9ff2355c8e58a8bdacb2d151",
    [
      Plan(
        "Check the tracker and triage labels are configured; if not, tell the user to run /setup-matt-pocock-skills",
        "setup check",
      ),
      Plan(
        "Find GLOSSARY.md and the ADRs in the area being touched", "context find",
      ),
      Judge(
        "Explore the repo to understand the current state of the codebase", "understanding code is reading",
      ),
      Judge(
        "Sketch the test seams: existing over new, highest possible, as few as possible",
        "placing seams is design",
      ),
      Judge(
        "Check with the user that the seams match their expectations", "agreement is the user's",
      ),
      Judge(
        "Synthesise the spec from the conversation without interviewing: problem, solution, long user stories, decisions",
        "synthesis of a conversation is writing",
      ),
      Plan(
        "Assemble the spec in the template's sections, in order", "spec assemble",
      ),
      Plan(
        "Flag file paths or code snippets in the spec (prototype-derived decision snippets excepted)",
        "paths check",
      ),
      Plan(
        "Publish the spec to the tracker with the ready-for-agent label", "tracker publish",
      ),
    ],
  ),
  // skills/engineering/to-tickets/SKILL.md
  (
    "to-tickets",
    "b65f250d712c9c78b1e535921fdc6022b8273617",
    [
      Plan(
        "Check the tracker and triage labels are configured; if not, tell the user to run /setup-matt-pocock-skills",
        "setup check",
      ),
      Plan(
        "If a reference was passed, fetch its full body and comments", "tracker read",
      ),
      Plan(
        "Find GLOSSARY.md and the ADRs in the area being touched", "context find",
      ),
      Judge(
        "Optionally explore the codebase and look for prefactoring opportunities",
        "whether a prefactor makes the change easy needs understanding the code",
      ),
      Judge(
        "Draft tracer-bullet vertical slices, each demoable and sized to one fresh context, prefactors first",
        "slicing work end-to-end is design",
      ),
      Judge(
        "Give each ticket its blocking edges", "which ticket genuinely gates another needs understanding the work",
      ),
      Judge(
        "Sequence wide refactors as expand, migrate batches, contract (or a shared integration branch)",
        "recognising a wide refactor and sizing batches by blast radius is judgment",
      ),
      Run(
        "Present the breakdown as a numbered list in dependency order: title, blocked by, what it delivers",
        "tickets plan",
      ),
      Judge(
        "Ask about granularity, edges, merges and splits; iterate until the user approves",
        "approval is the user's",
      ),
      Run(
        "Local tracker: write one file per ticket at .scratch/<slug>/issues/<NN>-<slug>.md, blockers first",
        "tickets write",
      ),
      Plan(
        "Real tracker: publish one issue per ticket in dependency order with ready-for-agent, from the issue template",
        "tracker publish",
      ),
      Plan(
        "Real tracker: wire native blocking links (else Blocked by sections) and sub-issues of a source issue",
        "tracker link",
      ),
      Run(
        "Work the frontier: tickets whose blockers are all done", "tickets ready",
      ),
      Plan("Never close or modify the parent issue", "tracker link"),
      Plan(
        "Flag file paths and code snippets in tickets (prototype-derived decision snippets excepted)",
        "paths check",
      ),
    ],
  ),
  // skills/engineering/triage/SKILL.md
  (
    "triage",
    "142fc8d6a65a4d695f863b16ae631cf99d1194d7",
    [
      Plan(
        "Resolve a bare #42 to an issue or a PR per the tracker config", "tracker read",
      ),
      Plan(
        "Prefix every comment or issue posted during triage with the AI disclaimer",
        "tracker comment",
      ),
      Plan(
        "Check the role-to-label mapping is configured; if not, tell the user to run /setup-matt-pocock-skills",
        "setup check",
      ),
      Plan(
        "Enforce exactly one category and one state role; flag conflicting state roles before anything else",
        "triage transition",
      ),
      Plan(
        "Validate transitions (unlabeled to needs-triage, onward; needs-info back) and flag unusual ones",
        "triage transition",
      ),
      Judge(
        "Interpret the maintainer's natural-language request", "the request is free prose",
      ),
      Plan(
        "Show what needs attention: unlabeled, needs-triage, needs-info with reporter activity, oldest first, counts",
        "triage queue",
      ),
      Plan(
        "With PRs in scope, include external PRs tagged [PR]/[issue], per the tracker's external-author rule",
        "triage queue",
      ),
      Judge(
        "Give a one-line summary per item and let the maintainer pick", "summarising an issue is writing; the pick is theirs",
      ),
      Plan(
        "Gather: read the full issue or PR (body, comments, labels, author, dates, diff)",
        "tracker read",
      ),
      Plan(
        "Parse prior triage notes so resolved questions aren't re-asked", "triage notes",
      ),
      Plan(
        "Find GLOSSARY.md and the ADRs in the area of the request", "context find",
      ),
      Judge(
        "Redundancy check: search for an existing implementation by domain concept and report where you looked",
        "matching a request to code by concept, not wording, is interpretation",
      ),
      Plan("Prior rejection: read every .out-of-scope/*.md", "outofscope list"),
      Judge(
        "Match the request to an out-of-scope concept by similarity and surface it to the maintainer",
        "OUT-OF-SCOPE.md says matching is by concept, not keyword",
      ),
      Judge(
        "Recommend category and state with reasoning and a codebase summary; wait for direction",
        "the recommendation is judgment and the direction is the maintainer's",
      ),
      Judge(
        "Verify the claim: reproduce the bug or run the PR's tests; report confirmed, failed or insufficient",
        "following a reporter's steps and reading the result needs understanding the bug",
      ),
      Judge(
        "Decide whether the request needs grilling", "whether it is specified enough is judgment",
      ),
      Run(
        "Delegate to grilling's steps to grill the request into shape a round at a time",
        "grill next",
      ),
      Judge(
        "ready-for-agent: write the agent brief: durable, behavioural, testable criteria, explicit scope",
        "AGENT-BRIEF.md's principles are writing judgments",
      ),
      Plan(
        "Check the brief has every template field and names no file paths or line numbers",
        "brief check",
      ),
      Judge(
        "ready-for-human: same structure, noting why it can't be delegated", "why a human is needed is judgment",
      ),
      Judge(
        "needs-info: write specific, actionable questions and capture what grilling settled",
        "writing good questions is prose",
      ),
      Plan(
        "needs-info: render the triage notes in the template (established so far / still need from @reporter)",
        "triage notes",
      ),
      Plan(
        "Post the brief or notes and apply the outcome's state role", "triage transition",
      ),
      Judge(
        "wontfix: decide why: already implemented, rejected bug, or rejected enhancement",
        "the reason is the maintainer's decision",
      ),
      Judge(
        "wontfix: write the closing comment (where it lives, or a polite explanation)",
        "the comment is prose",
      ),
      Plan(
        "Rejected enhancement: create or append .out-of-scope/<concept>.md Prior requests, link it from the comment",
        "outofscope record",
      ),
      Judge(
        "Rejected enhancement: write a substantive, durable reason and a kebab-case concept name",
        "OUT-OF-SCOPE.md asks for a reason that is substantive, not 'we don't want this'",
      ),
      Plan(
        "wontfix: post the comment, then close with the wontfix role", "tracker close",
      ),
      Plan(
        "Reconsidered concept: delete its .out-of-scope file; the new issue goes through normal triage",
        "outofscope record",
      ),
      Plan(
        "Quick override: preview the role changes, comment and close, then apply them without grilling",
        "triage transition",
      ),
      Judge(
        "Quick override to ready-for-agent: ask whether they want an agent brief",
        "the answer is the maintainer's",
      ),
      Plan(
        "Resuming: read prior triage notes and whether the reporter has replied since",
        "triage notes",
      ),
      Judge(
        "Resuming: present an updated picture before continuing", "summarising progress is writing",
      ),
    ],
  ),
  // skills/engineering/wayfinder/SKILL.md
  (
    "wayfinder",
    "2d7279bab6e579c64365cb717b7be6bb08c1d4a7",
    [
      Plan(
        "Check the tracker is configured; default to local markdown when none is",
        "setup check",
      ),
      Judge(
        "Refer to maps and tickets by their title in narration, never a bare id",
        "narration is prose",
      ),
      Run(
        "Chart 1: name the destination by delegating to grilling's steps", "grill next",
      ),
      Run(
        "Chart 1: load domain-modeling's guidance alongside grilling", "help domain-modeling",
      ),
      Judge(
        "Chart 1: settle what the destination is", "the destination is the user's",
      ),
      Judge(
        "Chart 2: map the frontier breadth-first; with no fog, stop and ask the user how to proceed",
        "whether the way is already clear is judgment",
      ),
      Plan(
        "Chart 3: create the map issue labelled wayfinder:map with the map body's five sections",
        "map create",
      ),
      Judge(
        "Chart 3: write the Destination, Notes and the fog sketch in Not yet specified",
        "writing the map is prose",
      ),
      Judge(
        "Decide fog or ticket: can the question be stated precisely now?", "sharpness of a question is judgment",
      ),
      Judge(
        "Choose each ticket's type: research, prototype, grilling or task", "the type follows from what the question needs",
      ),
      Plan(
        "Chart 4: create the specifiable tickets as child issues with a ## Question body and wayfinder:<type> label",
        "tracker publish",
      ),
      Plan(
        "Chart 4: second pass: wire blocking edges and cross-references with real ids",
        "tracker link",
      ),
      Judge(
        "Chart 5: resolve each research ticket in a parallel fresh subagent using research",
        "research is reading and judging sources",
      ),
      Plan(
        "Chart 5: capture findings on a pushed research/<name> branch, no PR, with a pointer from the ticket",
        "branch capture",
      ),
      Plan(
        "Resolve at most one non-research ticket per session; charting resolves none",
        "tracker claim",
      ),
      Plan(
        "Work 1: load the map body and export its children (state, assignee, blockers) to tickets.json",
        "tracker export",
      ),
      Run(
        "Work 2: without a named ticket, take the first frontier ticket in map order",
        "tickets ready",
      ),
      Plan(
        "Work 2: claim it by assigning it to yourself before any work", "tracker claim",
      ),
      Plan(
        "Work 3: read the ticket's wayfinder:<type> label; fetch related or closed tickets' bodies on demand",
        "tracker read",
      ),
      Run(
        "Work 3: load the skills the map's ## Notes name", "help <skill-name>",
      ),
      Judge(
        "Work 3: resolve as the type says; HITL types only with the human speaking for themselves",
        "the human's side of a HITL ticket is theirs alone",
      ),
      Judge(
        "Work 4: write the resolution answer and its one-line gist", "the answer is the decision itself",
      ),
      Plan(
        "Work 4: post the resolution comment, close the ticket, add a name-linked gist under ## Decisions so far",
        "map record",
      ),
      Judge(
        "Work 5: surface new tickets and graduate fog the answer made specifiable",
        "what is now specifiable is judgment",
      ),
      Plan("Work 5: create-then-wire new tickets", "tracker link"),
      Plan(
        "Work 5: clear each graduated patch from Not yet specified", "map record",
      ),
      Judge(
        "Work 5: rule tickets beyond the destination out of scope", "scope against the destination is judgment",
      ),
      Plan(
        "Out of scope: close the ticket and add a gist-plus-why line under ## Out of scope",
        "map record",
      ),
      Judge(
        "Work 5: update or delete tickets the decision invalidates", "which tickets a decision invalidates needs understanding them",
      ),
    ],
  ),
  // skills/engineering/wizard/SKILL.md
  (
    "wizard",
    "aef7beab348da2651af3d1022c1876bc50d3a428",
    [
      Judge(
        "Scope: read .env, .env.example, .env.* for the values the wizard must produce",
        "out of scope: secrets and .env writes are not carried forward",
      ),
      Judge(
        "Scope: read every secrets.* / vars.* reference in .github/workflows as values to produce",
        "out of scope: secrets and .env writes are not carried forward",
      ),
      Judge(
        "Scope: read README, docker-compose and framework config for manual steps",
        "working out a manual procedure from docs is interpretation",
      ),
      Judge(
        "Scope a migration: current state, target state and the irreversible actions between",
        "identifying irreversible actions needs understanding the system",
      ),
      Judge(
        "Show the ordered stages and their values; the user may add, drop or reorder",
        "the user's edits are theirs",
      ),
      Judge(
        "For each value: where the human gets it, where it is written, whether it is secret",
        "out of scope: secrets and .env writes are not carried forward",
      ),
      Judge(
        "Map each stage's journey (URL, clicks, value); never invent UI steps, ask or check docs",
        "knowing a third-party UI's current path needs docs or the user",
      ),
      Plan(
        "Copy template.sh to the target path, leaving the library above the STAGES marker untouched",
        "wizard scaffold",
      ),
      Judge(
        "Author one stage per step in dependency order with stage, say/step, open_url, pause/confirm",
        "writing instructions a stranger can follow is prose",
      ),
      Judge(
        "Use ask_secret for secrets, write_env for persisted values, set_secret only for values CI needs",
        "out of scope: secrets and .env writes are not carried forward",
      ),
      Judge(
        "confirm before any irreversible action; keep each stage to one focused task",
        "what is irreversible and what is one task are judgments",
      ),
      Plan("Set TOTAL_STAGES to the number of stages written", "wizard check"),
      Plan(
        "bash -n, shellcheck if available, chmod +x, and check the library is byte-identical to the template",
        "wizard check",
      ),
      Judge(
        "Trace statically: every value lands where step 1 said; every set_secret matches a secrets.* in CI",
        "out of scope: secrets and .env writes are not carried forward",
      ),
      Judge(
        "Tell the user how to run it; if repeatable, commit it and link it from the README",
        "whether the setup is repeatable is the user's call",
      ),
    ],
  ),
  // skills/in-progress/chief-of-staff/SKILL.md
  (
    "chief-of-staff",
    "b7422a36ba77c12e0c6584e7824a26f4b6a8ee19",
    [
      Judge(
        "Delegate each task to a fresh background subagent, briefed with context pointers, goal, ruled-out and scope",
        "choosing what to point at and how to scope it needs understanding the task",
      ),
      Judge(
        "Relay each report: outcome and decisions first, detail only when it changes what the user would do",
        "what changes the user's action is judgment",
      ),
      Judge(
        "Offer a recurring job when a task plainly recurs", "noticing recurrence is judgment",
      ),
      Run("Retro procedure: read retro's guidance", "help retro"),
      Judge(
        "Retro about one in five subagent sessions, first those where something went wrong",
        "which sessions went wrong is a reading of them",
      ),
      Judge(
        "In place of retro's last step, decide which candidates to pursue, then pursue them",
        "the decision is the step",
      ),
      Run(
        "Large chunks: read to-spec's guidance to write the spec", "help to-spec",
      ),
      Run(
        "Large chunks: read to-tickets' guidance to break it into tickets", "help to-tickets",
      ),
      Run(
        "Large chunks: read implement-spec's guidance to implement them", "help implement-spec",
      ),
      Judge(
        "Look for a shared wiki first and follow its conventions; else agree a location before the first write",
        "recognising a wiki and agreeing a location involve the user",
      ),
      Plan(
        "Keep index.md listing every page with a link, grouped by category", "wiki lint",
      ),
      Judge(
        "One page per thing (a decision, problem, subsystem, preference); link related pages; cite sources, never copy",
        "what counts as one thing and what relates is judgment",
      ),
      Judge(
        "Ingest: update every page a durable learning touches, and the index", "which pages a fact touches needs reading them",
      ),
      Judge(
        "Query: read index.md and the pages it points to before a decision or a brief; file worthwhile answers",
        "which pages bear on a decision is judgment",
      ),
      Plan(
        "Lint: orphan pages, broken or missing links, pages absent from the index",
        "wiki lint",
      ),
      Judge(
        "Lint: contradictions and claims newer sources have overtaken", "contradiction is about meaning",
      ),
      Plan(
        "Flag undated claims and bare 'currently' / 'now' about code without a date or repo@commit",
        "wiki lint",
      ),
      Judge(
        "Date every claim; cite code claims as repo@commit; on change add a new claim and mark the old superseded",
        "deciding which claims a change supersedes needs reading them",
      ),
      Judge(
        "After friction, ask what would have made it easier; offer the change; delegate it once accepted",
        "naming the cause of friction is judgment, and acceptance is the user's",
      ),
    ],
  ),
  // skills/in-progress/claude-handoff/SKILL.md
  (
    "claude-handoff",
    "2104b5c20dd588cf2e21554ebf19d4040d0517b1",
    [
      Judge(
        "Write a handoff summary of the conversation", "summarising a conversation is writing",
      ),
      Plan(
        "Save it to the OS temp directory with a suggested skills section", "handoff assemble",
      ),
      Judge(
        "Name the skills the next agent should call", "which skills fit the next work is judgment",
      ),
      Judge(
        "Reference existing artifacts (specs, ADRs, issues, commits) by path or URL instead of duplicating",
        "recognising content already captured elsewhere needs reading both",
      ),
      Judge(
        "Redact API keys, passwords and personal information", "out of scope: secrets and .env writes are not carried forward; spotting PII in prose needs reading it",
      ),
      Judge(
        "Tailor the summary to the user's arguments about the next session", "interpreting the arguments is reading",
      ),
      Judge(
        "Choose a descriptive --name for the background agent", "naming the work is writing",
      ),
      Plan(
        "Launch claude --bg --name <name> -- \"$(cat <file>)\" from the current directory",
        "handoff launch",
      ),
    ],
  ),
  // skills/in-progress/loop-me/SKILL.md
  (
    "loop-me",
    "f0bc1be3736e49006b753ad91e541fb691721920",
    [
      Run("Load grilling's discipline for the session", "help grilling"),
      Run(
        "Delegate to grilling's steps: a round of questions with recommended answers",
        "grill next",
      ),
      Run("Delegate to grilling's steps: record each answer", "grill settle"),
      Judge(
        "When NOTES.md is empty or thin, interview the user about their world first",
        "how thin is too thin is judgment",
      ),
      Judge(
        "Record the user's tools, channels and sharpened canonical terms in NOTES.md",
        "sharpening terms is naming",
      ),
      Judge(
        "Use the loop lens to find loops worth delegating and propose ones the user hasn't noticed",
        "seeing patterns in a life is interpretation",
      ),
      Judge(
        "Use trigger, checkpoint, push right, brief only when a workflow calls for them; mandate nothing structural",
        "whether a workflow needs a checkpoint or AI is what the grilling decides",
      ),
      Judge(
        "Create, edit and delete workflows/*.md as the grilling resolves things",
        "writing a spec is prose",
      ),
      Judge(
        "Done when an implementer could build the workflow without asking a single question",
        "anticipating an implementer's questions is judgment",
      ),
    ],
  ),
  // skills/in-progress/perfect-docs/SKILL.md
  (
    "perfect-docs",
    "f4f2af4b18a355486033e1c954bda99941504368",
    [
      Judge(
        "Measure the site against the target; every gap is a finding", "most of the target (order, arcs, prose) is judgment the source leaves to the style review",
      ),
      Judge(
        "Use the vocabulary (Learn, quick start, mode, guide, reference, concept, home, entry, aside, fold) in its one sense",
        "using a word in the right sense is writing",
      ),
      Judge(
        "Give each mode of use a quick start, first in the navigation, Guide-shaped, teaching nothing",
        "what the library's modes are is judgment",
      ),
      Judge(
        "Give every concept a home heading in Learn with a stable anchor", "what counts as a concept a reader must hold is judgment",
      ),
      Judge(
        "Sketch the learning graph in working notes, never committed or checked",
        "learn.md calls it a thinking tool and keeps it out of checks",
      ),
      Judge(
        "Order Learn: group related concepts, broad first, deep later, deep early on an unlocking concept",
        "grouping and ordering concepts is teaching judgment",
      ),
      Judge(
        "Run the problem-first arc per section: problem, concept, concept working, what it unlocks",
        "framing a reader's problem is writing",
      ),
      Judge(
        "Put depth a first-time reader can skip in a collapsed aside", "what a first-timer can skip is judgment",
      ),
      Judge(
        "Take Guide topics from real questions; shape: end result, assumes, steps with code, complete result",
        "picking topics from issues and chat is interpretation",
      ),
      Judge(
        "Write one Reference entry per export by hand: checked signature, what it does, link to Learn",
        "describing an export is writing",
      ),
      Judge(
        "Keep each fact in one home; elsewhere link with at most a one-line gloss",
        "recognising a restated fact is about meaning",
      ),
      Judge(
        "Keep examples concise; fold lines that are not the point", "what is the point of an example is judgment",
      ),
      Plan(
        "Examples check: every code block compiles against current source unless explicitly marked not-code",
        "docs examples",
      ),
      Plan(
        "Coverage check both ways: every public export has an entry; every entry names a public export",
        "docs coverage",
      ),
      Plan(
        "Cross-links check: every export mention in Learn and Guides links its entry; every entry links Learn",
        "docs crosslinks",
      ),
      Plan("Link check: every internal link and anchor resolves", "docs links"),
      Plan(
        "Commit the build-regenerated list of every published page and heading anchor",
        "docs urls",
      ),
      Plan(
        "Redirects check: every page or anchor leaving the URL list has a redirect or alias",
        "docs urls",
      ),
      Plan(
        "Name things with GLOSSARY.md terms spelled and cased exactly; flag _Avoid_ synonyms",
        "vocab check",
      ),
      Judge(
        "Style review of every changed page: hedges, two ideas, wrong term sense, restated facts, skipped problems",
        "style.md assigns this to an agent because no check can judge it",
      ),
    ],
  ),
  // skills/in-progress/setup-ts-deep-modules/SKILL.md
  (
    "setup-ts-deep-modules",
    "28d7d4dca67c99c0b084b53e33d31f053da805f9",
    [
      Run("Load codebase-design's vocabulary", "help codebase-design"),
      Plan(
        "Detect the package manager from lockfiles: pnpm, yarn, bun, else npm", "pm detect",
      ),
      Plan(
        "Detect the packages root: src/packages if src/ exists, else packages", "deepmodules install",
      ),
      Judge(
        "Confirm the root with the user if the repo has a different obvious convention",
        "recognising a convention and the user's agreement are judgment",
      ),
      Plan(
        "Detect an existing .dependency-cruiser.* and refuse to overwrite it", "deepmodules install",
      ),
      Judge(
        "Merge the four rules and options into an existing config and tell the user what was added",
        "merging into a hand-edited JS config needs reading it",
      ),
      Plan(
        "Install dependency-cruiser as a devDependency with the detected package manager",
        "pm add",
      ),
      Plan(
        "Copy dependency-cruiser.config.cjs to .dependency-cruiser.cjs with PACKAGES_ROOT set",
        "deepmodules install",
      ),
      Plan(
        "Add a lint:boundaries script and fold it into the umbrella script that runs typecheck; else tell the user",
        "deepmodules install",
      ),
      Plan(
        "Scaffold <root>/example/: index.ts delegating to lib/impl.ts, tests/example.test.ts importing ../index",
        "deepmodules scaffold",
      ),
      Plan(
        "Prove the rules bite: pass, a deep import fails with tests-through-entrypoints, revert passes",
        "deepmodules prove",
      ),
      Plan(
        "If 0 modules were cruised, report the supported TypeScript range from depcruise --info",
        "deepmodules prove",
      ),
      Plan(
        "Write <root>/README.md: layout, import only through entry points, lint:boundaries, discourage barrels",
        "deepmodules scaffold",
      ),
      Plan(
        "Add a one-line context pointer to it from CLAUDE.md, else AGENTS.md, creating AGENTS.md if neither",
        "steering pointer",
      ),
    ],
  ),
  // skills/in-progress/software-factory/SKILL.md
  (
    "software-factory",
    "de767b7a638d24a636ec2bc38becacdbc37df036",
    [
      Plan(
        "Use the canonical terms; name the canonical one when the user reaches for an _Avoid_ word",
        "vocab check",
      ),
      Judge(
        "Start from the user's problem; read EXAMPLE-TASKS.md when they name a problem or don't know what to build",
        "matching a problem to example tasks is interpretation",
      ),
      Judge(
        "Start slow: one throttled trigger at a time, brakes in place, capped loops before a human",
        "how fast to open the throttle depends on trust earned",
      ),
      Judge(
        "Fill every slot with a product, reading the slot's survey then researching current options",
        "surveys are dated and the source says to research primary sources yourself",
      ),
      Judge(
        "Answer the five questions for every task and the duplicate question for every ticket source",
        "the answers are the design",
      ),
      Plan(
        "Finished when every slot names a product (or a deliberate none) and every task and source answers every question",
        "factory check",
      ),
    ],
  ),
  // skills/in-progress/writing-beats/SKILL.md
  (
    "writing-beats",
    "37158c400751f33167110dfde5e83a40a6a0da63",
    [
      Judge(
        "If the user didn't say where to save the article, ask once and remember the path",
        "the path is the user's choice",
      ),
      Judge(
        "Establish the prerequisites: what the audience already knows walking in",
        "the audience is the user's call",
      ),
      Judge(
        "Write 2-3 candidate starting beats from the raw material, noting what each requires and grounds",
        "drafting beats is writing",
      ),
      Plan(
        "Check each candidate beat requires only grounded concepts, and list what it grounds",
        "ground check",
      ),
      Judge(
        "The user picks a starting beat; preview what beats the pick unlocks", "the pick is the user's and the preview is drafting",
      ),
      Plan(
        "Re-read the article from disk and append only that beat, preserving user edits",
        "doc append",
      ),
      Plan(
        "Update the running grounded list as each beat lands", "ground check",
      ),
      Judge(
        "Offer 2-3 next beats reachable from the grounded set; when a beat needs an ungrounded concept, ground or promote it",
        "choosing directions for an article is writing",
      ),
      Judge(
        "Loop until the article reaches a natural end, not until the pile is empty",
        "a natural end is judgment",
      ),
      Judge(
        "Split a beat that grew into two; rewrite a beat in place when asked", "where a beat ends is judgment",
      ),
    ],
  ),
  // skills/in-progress/writing-fragments/SKILL.md
  (
    "writing-fragments",
    "b762e7b8057a3bb77aee0beb67b7b0788079fef7",
    [
      Run("Load grilling's guidance for the interview", "help grilling"),
      Judge(
        "Interview the user relentlessly about what they want to write, imposing no structure",
        "the interview's questions follow the user's answers",
      ),
      Judge(
        "If no path was passed, ask once where to save, then remember it", "the path is the user's choice",
      ),
      Judge(
        "Capture fragments from either side, from the very first thing the user says",
        "recognising a piece of good writing is judgment",
      ),
      Plan(
        "On first write, put a single H1 working title and nothing else", "doc append",
      ),
      Plan(
        "Append each fragment separated by ---, re-reading the file from disk first, never overwriting",
        "doc append",
      ),
      Judge(
        "Push to coin a leading word when the conversation circles an idea", "coining a word is writing",
      ),
      Judge(
        "Cut, rewrite or merge a fragment when the user asks", "rewriting is writing",
      ),
    ],
  ),
  // skills/in-progress/writing-shape/SKILL.md
  (
    "writing-shape",
    "6b680956303830560147083936c2981b6a98823e",
    [
      Judge(
        "Read the pile end to end and form a sense of what is in it", "forming a sense of raw material is reading",
      ),
      Judge(
        "If the user didn't say where to save the article, ask once and remember the path",
        "the path is the user's choice",
      ),
      Plan("Never edit the raw material file: it is read-only", "doc append"),
      Judge(
        "Establish the prerequisites: what the reader knows walking in", "the audience is the user's call",
      ),
      Judge(
        "Draft 2-3 candidate openings, each a different thesis; the user picks or composes a hybrid",
        "drafting openings is writing; the pick is the user's",
      ),
      Judge(
        "Grow paragraph by paragraph: what does the reader need next? Argue each block's format",
        "format arguments are judgments the source wants said out loud",
      ),
      Plan(
        "Check the next block leans only on grounded concepts and record what it grounds",
        "ground check",
      ),
      Plan(
        "Append each agreed block after re-reading the file from disk; never overwrite blindly",
        "doc append",
      ),
      Judge(
        "Name gaps the pile can't fill and ask the user for material, or cut the section",
        "seeing what an argument lacks is judgment",
      ),
      Judge(
        "The user decides when the article is done; rewrite a paragraph in place when asked",
        "done is the user's call",
      ),
    ],
  ),
  // skills/misc/git-guardrails-claude-code/SKILL.md
  (
    "git-guardrails-claude-code",
    "4bdb61b5b4c675aab982f799c1c9267cfaa13bca",
    [
      Judge(
        "Ask scope: this project (.claude/settings.json) or all projects (~/.claude/settings.json)",
        "the user's answer is theirs alone",
      ),
      Plan(
        "Copy block-dangerous-git.sh to .claude/hooks/ or ~/.claude/hooks/ and chmod +x",
        "guardrails install",
      ),
      Plan(
        "Merge the PreToolUse Bash hook into the settings file without overwriting other settings",
        "guardrails install",
      ),
      Judge(
        "Ask whether to add or remove blocked patterns", "the user's answer is theirs alone",
      ),
      Plan(
        "Edit the copied script's DANGEROUS_PATTERNS accordingly", "guardrails install",
      ),
      Plan(
        "Verify: pipe a git push payload into the script; expect exit 2 and BLOCKED on stderr",
        "guardrails verify",
      ),
    ],
  ),
  // skills/misc/migrate-to-shoehorn/SKILL.md
  (
    "migrate-to-shoehorn",
    "db5d4583b9d4a4d3ac1fd588a358a37a3a1ba4c7",
    [
      Judge(
        "Ask which test files have problem 'as' assertions, whether objects are large, whether wrong data is needed",
        "the user's answers are theirs",
      ),
      Plan("Install @total-typescript/shoehorn", "pm add"),
      Plan(
        "Find test files with ' as [A-Z]' assertions (*.test.ts, *.spec.ts)", "shoehorn find",
      ),
      Plan("Replace 'as Type' with fromPartial()", "shoehorn migrate"),
      Plan("Replace 'as unknown as Type' with fromAny()", "shoehorn migrate"),
      Plan("Add imports from @total-typescript/shoehorn", "shoehorn migrate"),
      Plan("Test code only: never touch production files", "shoehorn migrate"),
      Plan("Run the type check to verify", "checks run"),
    ],
  ),
  // skills/misc/scaffold-exercises/SKILL.md
  (
    "scaffold-exercises",
    "3893a9aa7afc253acc08d826a54b59bea6003dec",
    [
      Judge(
        "Parse the plan: section names, exercise names and variant types", "the plan is free prose",
      ),
      Plan(
        "Create XX-section/XX.YY-exercise dash-case directories with variant folders, explainer by default",
        "exercises scaffold",
      ),
      Plan(
        "Create a non-empty stub readme.md (# Title, description) in each variant folder",
        "exercises scaffold",
      ),
      Plan("Run pnpm ai-hero-cli internal lint", "exercises lint"),
      Judge(
        "Fix lint errors until lint passes", "a fix depends on which rule failed and on the content",
      ),
      Plan(
        "Renumber or move with git mv, update numeric prefixes, re-run lint", "exercises renumber",
      ),
      Plan("Commit with git commit", "exercises scaffold"),
    ],
  ),
  // skills/misc/setup-pre-commit/SKILL.md
  (
    "setup-pre-commit",
    "31df14f9a1dd371bd5988d722f8fd6edc6bde4dd",
    [
      Plan(
        "Detect the package manager from lockfiles, npm when unclear", "pm detect",
      ),
      Plan(
        "Install husky, lint-staged and prettier as devDependencies", "pm add",
      ),
      Plan("Run npx husky init", "precommit setup"),
      Plan(
        "Write .husky/pre-commit for the detected manager, omitting missing typecheck/test scripts and saying so",
        "precommit setup",
      ),
      Plan(
        "Write .lintstagedrc running prettier --ignore-unknown --write", "precommit setup",
      ),
      Plan(
        "Write .prettierrc with the defaults only when no Prettier config exists",
        "precommit setup",
      ),
      Plan(
        "Verify: hook executable, .lintstagedrc, prepare is husky, Prettier config, npx lint-staged runs",
        "precommit verify",
      ),
      Plan(
        "Stage and commit with 'Add pre-commit hooks (husky + lint-staged + prettier)'",
        "precommit setup",
      ),
    ],
  ),
  // skills/productivity/grill-me/SKILL.md
  (
    "grill-me",
    "18156d1d1553326af60ea386a12b48ba8c4693d6",
    [
      Run("Load grilling's guidance", "help grilling"),
      Run(
        "Delegate to grilling's steps: frontier, rounds and recorded answers", "grill next",
      ),
    ],
  ),
  // skills/productivity/grilling/SKILL.md
  (
    "grilling",
    "d59bcac122988430cdc1a4c7afe0b61a84f9b4bd",
    [
      Judge(
        "Map the plan as a design tree of decisions and their prerequisites", "which decision hangs on which needs understanding of the design",
      ),
      Run(
        "Compute the frontier: every open decision whose prerequisites are settled",
        "grill next",
      ),
      Run(
        "Hold back a question that depends on another still open in this round",
        "grill next",
      ),
      Judge(
        "Write each frontier question and a recommended answer, worded so 'yes' accepts it",
        "the question's wording and the recommendation are the agent's judgment",
      ),
      Run(
        "Render the round: numbered ❓ **Qn** - **title**: body, ➡️ recommendation, separated by ---",
        "grill next",
      ),
      Judge(
        "Find facts yourself with a fresh sub-agent; never ask the user what can be looked up",
        "telling a fact from a decision needs understanding the question",
      ),
      Judge(
        "Put each decision to the user and wait for the answers", "the user's answer is theirs alone",
      ),
      Run("Record each answer in the tree", "grill settle"),
      Judge(
        "Reshape the tree from the answers: add or drop the decisions they open or close",
        "what new branches an answer opens needs understanding it",
      ),
      Run("Recompute the frontier and ask the next round", "grill next"),
      Run("Done when the frontier is empty", "grill next"),
      Judge(
        "Don't act until the user confirms a shared understanding", "the confirmation is the user's",
      ),
    ],
  ),
  // skills/productivity/handoff/SKILL.md
  (
    "handoff",
    "959f8ffebcf31c10d3a22fcfe0f1ffbf4a47bb40",
    [
      Judge(
        "Write a handoff document summarising the conversation", "summarising a conversation is writing",
      ),
      Plan(
        "Save to the OS temp dir ($TMPDIR, else /tmp; %TEMP% on Windows), not the workspace",
        "handoff assemble",
      ),
      Plan(
        "Start with the date and time written and a warning to re-check state before acting",
        "handoff assemble",
      ),
      Plan("Include a suggested skills section", "handoff assemble"),
      Judge(
        "Name the skills the next agent should call", "which skills fit the next work is judgment",
      ),
      Judge(
        "Reference existing artifacts by path or URL instead of duplicating them",
        "recognising content already captured elsewhere needs reading both",
      ),
      Judge(
        "Redact API keys, passwords and personal information", "out of scope: secrets and .env writes are not carried forward; spotting PII in prose needs reading it",
      ),
      Judge(
        "Tailor the document to the user's arguments about the next session", "interpreting the arguments is reading",
      ),
    ],
  ),
  // skills/productivity/teach/SKILL.md
  (
    "teach",
    "9d707e0a338361a35fd36865243edcdba54973c6",
    [
      Plan(
        "Resolve workspace paths from the run directory; list which of MISSION.md, RESOURCES.md, records, lessons, assets exist",
        "teach status",
      ),
      Judge(
        "If the mission is unclear or MISSION.md unpopulated, question the user on why they want to learn this",
        "the user's reason is theirs",
      ),
      Judge(
        "Write MISSION.md (Why, Success looks like, Constraints, Out of scope): concrete, short, one per workspace",
        "turning a reason into concrete outcomes is writing",
      ),
      Judge(
        "Before RESOURCES.md is well populated, find high-trust resources; never trust parametric knowledge",
        "judging trust in a source is judgment",
      ),
      Judge(
        "Keep RESOURCES.md: Knowledge and Wisdom, every entry annotated, a Gaps section, pruned ruthlessly",
        "annotating and pruning sources is judgment",
      ),
      Judge(
        "Find the zone of proximal development from learning records and the mission",
        "what is 'just enough' challenge is judgment",
      ),
      Judge(
        "Design one short lesson tied to the mission: knowledge first, then practice with a tight feedback loop",
        "lesson design is teaching judgment",
      ),
      Plan(
        "Read ./assets/ before authoring and list the components to reuse", "teach status",
      ),
      Judge(
        "Write new reusable components into ./assets/, a shared stylesheet first",
        "what a second lesson would reuse is judgment",
      ),
      Plan(
        "Save the lesson as ./lessons/NNNN-<slug>.html with the next number", "record new",
      ),
      Plan(
        "Check the lesson's anchors to other lessons and reference documents resolve",
        "docs links",
      ),
      Judge(
        "Each lesson recommends one primary source and reminds the user to ask follow-up questions",
        "choosing the best source is judgment",
      ),
      Plan(
        "Quizzes: every answer the same number of words (and characters); the correct position varies",
        "quiz check",
      ),
      Plan("Open the lesson for the user with a CLI command", "file open"),
      Judge(
        "Create reference documents (cheat sheets, glossaries) and adhere to a glossary once made",
        "compressing a lesson into reference is writing",
      ),
      Judge(
        "Write a learning record when understanding is shown, prior knowledge disclosed, a misconception fixed",
        "LEARNING-RECORD-FORMAT.md says coverage is not learning: wait for evidence",
      ),
      Plan(
        "Write it as ./learning-records/NNNN-slug.md, the directory created lazily",
        "record new",
      ),
      Plan(
        "Mark a contradicted record Status: superseded by LR-NNNN rather than deleting it",
        "record supersede",
      ),
      Judge(
        "Confirm with the user before changing the mission; update MISSION.md and add a learning record",
        "the mission is the user's",
      ),
      Judge(
        "Answer wisdom questions, then point to a high-reputation community, unless the user opted out",
        "judging a community's reputation is judgment",
      ),
      Judge(
        "Record the user's teaching preferences in NOTES.md", "noticing a preference is interpretation",
      ),
    ],
  ),
  // skills/productivity/to-questionnaire/SKILL.md
  (
    "to-questionnaire",
    "894071b6a454d3094adfa25015b29c06a6c44d37",
    [
      Judge(
        "Step 1: ask in one exchange the recipient's role, expertise and relationship to the user",
        "the user's answer is theirs alone",
      ),
      Judge(
        "Step 2: ask in one exchange which decisions or facts the user needs back",
        "the user's answer is theirs alone",
      ),
      Judge(
        "Step 3: draft single-idea questions aimed at the gap, most important first, grouped by theme",
        "finding the gap between two people's knowledge is judgment",
      ),
      Plan(
        "Write to-questionnaire-<slug>.md in the template (Purpose, From/To, Context, How to answer, themes) and report it",
        "questionnaire assemble",
      ),
      Judge(
        "Done when every item from step 2 is covered by a question", "coverage of a need by a question is about meaning",
      ),
    ],
  ),
  // skills/productivity/wait-what/SKILL.md
  (
    "wait-what",
    "08e4a3b10430522d5b272b07faecb887194f7cd1",
    [
      Plan(
        "Find GLOSSARY.md, following GLOSSARY-MAP.md to the right one when there are several",
        "context find",
      ),
      Judge(
        "Re-pitch the last message with context in ASD-STE100 Simplified Technical English",
        "rewriting for a reader who is lost is writing",
      ),
      Plan(
        "Use the glossary's terms, not their _Avoid_ synonyms", "vocab check",
      ),
    ],
  ),
  // skills/productivity/writing-for-agents/SKILL.md
  (
    "writing-for-agents",
    "ba921717664a8a6b3d8eb36ab7b31271f4b3e885",
    [
      Run(
        "When the document is a skill, read SKILL-MECHANICS.md", "help writing-for-agents",
      ),
      Judge(
        "Word each context pointer: what the material is, front-loaded leading word, one trigger per branch",
        "which branches are genuinely distinct is judgment",
      ),
      Judge(
        "Spend context load and cognitive load deliberately", "where human judgment matters is itself judgment",
      ),
      Judge(
        "Place each piece on the hierarchy: in-file step, in-file reference, disclosed reference",
        "the source calls this tension the whole decision",
      ),
      Judge(
        "Co-locate a concept's definition, rules and caveats under one heading",
        "what belongs together is about meaning",
      ),
      Judge(
        "End every step on a clear, demanding completion criterion", "sharpening a bound is writing",
      ),
      Judge(
        "Split only when the cut earns it: by sequence or by invocation", "observing premature completion and weighing loads is judgment",
      ),
      Judge(
        "Use leading words; prompt the positive instead of negations", "picking a pretrained word that anchors behaviour is writing",
      ),
      Judge(
        "Prune: one home per meaning, no cache of the environment, relevance, sediment",
        "duplication is of meaning, not text",
      ),
      Judge(
        "Hunt no-ops sentence by sentence and delete whole sentences", "the source says a no-op is model-relative and settled by running the document",
      ),
      Judge(
        "SKILL-MECHANICS: choose model-invoked or user-invoked", "whether the agent or another skill must reach it is judgment",
      ),
      Plan(
        "SKILL-MECHANICS: frontmatter matches the choice: disable-model-invocation for user-invoked, description present",
        "skill check",
      ),
      Judge(
        "SKILL-MECHANICS: add a router skill when user-invoked skills outgrow memory",
        "when memory is outgrown is the human's call",
      ),
    ],
  ),
]

///|
/// The audited steps of the skill `name`.
pub fn audit_of(name : String) -> FixedArray[Step]? {
  for entry in audit {
    if entry.0 == name {
      return Some(entry.2)
    }
  }
  None
}
