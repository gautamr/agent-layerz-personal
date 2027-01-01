# Changelog

All notable changes to this layer are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). A repository moves to a release by
changing the tag in its `layer.yaml` and running `alz build`.

## [Unreleased]

## [0.11.0] - 2027-01-02

The workflow lock: the layer sets the reviewers and owner approvals of the spec method's gates in
`layer.yaml` and locks them, so a repository can add a reviewer but cannot remove one or waive
the owner. Stacking this release needs alz 0.7.0 or later, so it is breaking; as the layer is
still 0.x, that is a minor bump.

### Changed

- **Breaking:** the layer sets and locks the spec method's workflow in `layer.yaml` (PL-28.2):
  the checks of the spec gate (`spec-review`, `domain-review`) and of the design gate
  (`architect-review`, `security-reviewer`, `domain-review`), the architect as the design gate's
  agent, the owner's approval of the spec, design and plan gates, and `qa-engineer` as the only
  reader of hidden scenarios. A later layer may add a reviewer and may neither remove one nor
  waive the owner. Stacking this layer needs alz 0.7.0 or later; an older alz refuses the
  `workflow` field.
- CI lints the layer with alz 0.7.0, which knows the `workflow` section (PL-28.2).

### Eval results

No skill, agent or command changed since 0.10.0: this release changes only `layer.yaml` and CI,
so no eval was run again, and the 0.10.0 results stand. The lock was checked with the released
alz 0.7.0 instead: a repository that stacks the layer builds and its `AGENTS.md` Workflow section
lists the eight gates with these checks and owner approvals; a repository layer that adds a
reviewer builds; one that removes `domain-review` from the spec checks, or sets
`gates.design.owner: false`, fails with the lock error; and `alz doctor` lists each locked key.

Nothing is `reviewed` more than 90 days ago (the oldest on 2026-11-21), so every skill and agent
is carried over.

## [0.10.0] - 2027-01-01

The design gate: the spec method has eight gates, and every change except one on the fast lane
gets an architecture design, reviewed in fresh contexts and approved by the owner, before its
contract, plan or code start. This release changes behaviour, so it is breaking; as the layer is
still 0.x, that is a minor bump.

### Changed

- **Breaking:** the spec method has eight gates, with design as gate 3 (PL-28). After the spec
  gate, the architect writes a `design.md` for every change except one on the fast lane, and
  architect-review, security-reviewer and domain-review review it in fresh contexts before the
  owner approves it. Only then do the contract, the plan and the code start. Gates 4 to 8 are
  renumbered (contract, plan, build, verify, release), so gate records of open changes written
  with the seven-gate numbering count as no record and must be rewritten. The owner approves
  gates 2, 3 and 5. A not-applicable record of an owner gate counts only with the owner's link,
  gate 2 is never not applicable, and gate 3 is not applicable only on the fast lane. Gate 2 also
  needs a clean `alz spec lint --gate spec` and a domain-review in a fresh context, beside
  spec-review.
- **Breaking:** `gr-spec` 2.0.0: the design gate, the `design.md` format (prose sections, then
  `ARC-<PREFIX>-<nnn>` element blocks under Architecture ADDED, MODIFIED and REMOVED, and
  `Addresses:` lines that cite requirements), a living `specs/<context>/architecture.md` per
  context that archive merges the elements into, the fast lane as exactly one ADDED or MODIFIED
  requirement with a `Board:` line in `deltas.md` and no proposal (never a removal), the
  eight-gate records, and which role fixes each alz spec finding (SPEC136 the domain expert;
  SPEC170 to SPEC175, SPEC180 to SPEC185 and SPEC304 the architect).
- **Breaking:** `plan-from-spec` 2.0.0, `contract-from-spec` 2.0.0, `spec-verify` 2.0.0 and
  `task-routing` 2.0.0 use the eight-gate numbering and start only after the design gate:
  planning and the contract refuse a change whose gate 3 does not count, tasks cite the design
  elements they build, and verify reports drift from the design. `delivery-protocol` 2.0.1 gives
  the architect and the domain expert `specs/<context>/architecture.md` in a path guard.
- The `architect` agent writes the `design.md` of every change, with its architecture deltas,
  after gate 2. `architect-review`, `security-reviewer` and `domain-review` each have a gate 3
  checklist for a design (boundaries, migrations, targets and element integrity; a threat model;
  aggregates and context ownership), and `domain-review` a gate 2 checklist for a spec. The three
  preload `gr-spec`. `spec-review` checks the fast-lane shape. `kmp-architect` and
  `flutter-architect` write the app side of every change's design.
- `/spec-propose`, `/spec-apply`, `/spec-status`, `/verify-change` and `/spec-archive` use the
  eight gates. `/spec-apply` briefs the builder with `design.md` and the living architecture
  elements that address its requirements. `/spec-archive` merges the architecture deltas and
  runs `alz spec archive` when the installed alz has it. `/spec-status` flags records written
  with the old numbering.

### Added

- `/spec-design <change-id>` runs gate 3 end to end: the architect's design, the lint, the three
  fresh-context reviews, the fixes and the owner's approval (PL-28).
- Task evals for the design gate: `evals/agents/architect/write-design-md`,
  `evals/agents/architect-review/review-design-blocker` and
  `evals/plan-from-spec/refuse-plan-before-design`, and `gr-spec` trigger queries for writing,
  reviewing and waiting on a design.

### Fixed

- `design-review`, `kmp-architect` and `flutter-architect` no longer refer to the slice model
  that 0.8.0 retired: design review runs after a task or spec change and checks screens against
  the change's screen intake files, and the mobile architects own the app side of a change's
  `design.md`.

### Eval results

Task cases ran 3 times each, with and without the layer, judged by Haiku:

| Case | With the layer | Without |
|---|---|---|
| `architect/write-design-md` | 1.00 (3 of 3 runs pass) | 0.38 |
| `plan-from-spec/refuse-plan-before-design` | 0.79 | 0.12 |
| `architect-review/review-design-blocker` | 0.57 | 0.27 |

The reviews in `review-design-blocker` found the planted defects, but the judge is noisy on
reports of 11 to 15 KB and grader 10 is worded too narrowly; in `refuse-plan-before-design`,
grader 04 wants the reviewers named and grader 03 gave one false negative. PL-27.3 and PL-27.4
fix those graders. The fixtures of the two cases it changed, `plan-covers-every-requirement` and
`contract-from-sample-spec`, pass the design rules of `alz spec lint`.

`gr-spec` trigger evals ran 3 times per query, 26 queries, each in its own folder: precision
0.93 and recall 1.00, against 1.00 and 1.00 for the 0.9.0 description. The one false positive
is a near miss about task readiness in a repository with no spec store, which triggers in 2 of 3
runs. The skills renumbered for the eight gates (`plan-from-spec`, `contract-from-spec`,
`spec-verify`, `task-routing`, `delivery-protocol`) kept their descriptions' scope and were not
run again.

Nothing is `reviewed` more than 90 days ago (the oldest on 2026-11-21), so every skill and agent
is carried over.

The workflow lock (PL-28.2), which sets and locks the reviewers and owner approvals of gates 2,
3 and 5 in `layer.yaml`, is not in this release: it needs an alz release that knows the
`workflow` section, and alz 0.6.0 rejects it.

## [0.9.0] - 2026-12-30

Mobile: the `gr-kmp` skill and `kmp-architect` agent for Kotlin Multiplatform apps, the
`gr-swift-ios` review skill with the `ios-review` agent, and `gr-flutter` as built.

### Added

- The `gr-kmp` skill (1.0.0) for architecting, building and reviewing Kotlin Multiplatform apps
  with Compose Multiplatform, Android first and iOS next: modules per bounded context with
  enforced boundaries, Domain-Driven Design and type-level Kotlin (value classes, sealed states,
  typed outcomes or Arrow), a functional core with coroutines and Flow at the edges, offline-first
  sync (SQLDelight or Room 3), what is shared and what is platform code, Swift interop (SKIE or
  Swift export), a design system generated from Figma design tokens (DTCG 2025.10), server-driven
  UI, CMS and flags within store policy, Compose performance and baseline profiles, AGP 9 and
  Play requirements, App Store rules, OWASP MASVS security, testing and delivery for both
  platforms. It ships a smell catalogue with stable IDs, a review method with scoring, and a dated
  source registry with a learning loop. Scripts: an offline audit (Gradle toolchain and catalog,
  AGP 9 and KMP plugin setup, dynamic versions, deprecated and paid libraries, module boundaries,
  the Android app and manifest, Play policy permissions, 16 KB alignment, iOS usage strings and
  privacy manifest, secrets, token drift, tests per target, CI for both platforms); a
  DTCG-to-Compose token generator with a CI drift check; osv-scanner 2.7.1 over Gradle lock files,
  verification metadata or the catalog; a freshness check against the skill's baseline and, with
  an opt-in, Maven repositories; and, only with `GR_KMP_ALLOW_BUILD=1`, the project's Gradle checks.
- The `kmp-architect` agent, which designs, records decisions for, builds and self-checks KMP apps
  with `gr-kmp`, and hands review to fresh reviewers.
- The `gr-flutter` skill (1.0.0) for architecting, building and reviewing Flutter apps, Android
  first: a pub-workspace architecture with packages per bounded context, Domain-Driven Design and
  type-level modelling in Dart (extension types, sealed states, `Result`), a functional core with
  effects at the edge, offline-first sync, a design system generated from Figma design tokens
  (DTCG 2025.10), server-driven UI, CMS and flag guidance within store policy, native Android
  bridges (Pigeon, JNIgen, FFI) with a decision table for when Kotlin is worth it, performance
  budgets, Android 16/17 and Play requirements, OWASP MASVS security, testing and delivery. It ships
  a smell catalogue (161 stable IDs), a review method with scoring, and a dated source registry
  with a learning loop for improving the skill from recorded evidence. Scripts: an offline audit
  (pubspecs, analysis options, Gradle and manifest, Play policy permissions, 16 KB alignment of
  prebuilt and packaged native libraries, secrets, architecture boundaries, token drift, tests,
  CI); a DTCG-to-Dart token generator with a CI drift check; osv-scanner 2.7.1 over `pubspec.lock`;
  a freshness check against the skill's baseline and, with an opt-in, pub.dev; and, only with
  `GR_FLUTTER_ALLOW_BUILD=1`, format, analyze and tests with coverage.
- The `flutter-architect` agent, which designs, records decisions for, builds and self-checks
  Flutter apps with `gr-flutter`, and hands review to fresh reviewers.
- The `gr-swift-ios` skill (1.0.0) for writing and reviewing Swift and iOS code: a multi-pass
  review (pinned tools, then independent lenses for architecture and Domain-Driven Design,
  idiomatic and functional Swift, SwiftUI, concurrency, memory, performance, OWASP MASVS security
  and App Store privacy, testing and delivery, then adversarial verification and a scored report),
  a smell catalogue with stable IDs, a scoring model that separates evidence from judgement, and a
  dated source registry with a watch list for keeping it current. Evidence scripts: a static audit
  of build settings, plists, entitlements, the privacy manifest, packages, schemes and CI (offline,
  runs no project code); SwiftLint 0.65.1 and the project's formatter; osv-scanner 2.7.1 over
  `Package.resolved`; and, only when the owner exports `GR_IOS_ALLOW_BUILD=1`, a strict-diagnostics
  build, tests with coverage, and a Periphery 3.8.0 dead-code scan.
- The read-only `ios-review` agent and the `/review-ios` command that runs the passes in parallel
  fresh contexts. `review-bash-guard` now also limits `ios-review` to the skill's scripts and
  refuses the build opt-in on the command line.
- CI shellchecks the skills' scripts too.

### Fixed

- The task cases of `gr-kmp`, `gr-swift-ios` and `gr-flutter` load again: their graders used
  `focus: output`, which `claude plugin eval` no longer accepts, and now judge `review.md`,
  `docs/architecture.md` or, for the design-system cases that write many files, the trace.

### Eval results

Trigger evals ran 3 times per query for the three new skills, with each query in its own folder,
4 workers and a 90-second limit per run. With 10 workers and the runner's default 30 seconds,
recall read 0-3 of 10 with no errors; with 4 workers and 90 seconds the same queries triggered in
every run. The runs had been timing out, most likely while ten sessions started their plugins at
once, so a low score from this runner is checked against its time limit first.
The skills released in 0.8.0 were not changed and were not run again.

Task cases ran once each, with and without the skill. `gr-flutter` was not run: the owner chose
Kotlin Multiplatform, and it is kept as built.

| Skill | Trigger recall | Near misses that triggered | Task cases, with / without the skill |
|---|---|---|---|
| `gr-kmp` | 10/10 | 0/10 | review-orders-feature 0.91 / 0.82, plan-run-tracker-architecture 1.00 / 0.71, design-system-from-tokens 0.73 / timed out at 25 minutes |
| `gr-swift-ios` | 10/10 | 1/10 (a server-side Swift query) | review-walk-feature 0.91 / 0.73 |
| `gr-flutter` | 10/10 | 0/10 | not run |

Both review cases miss the same check, stable smell IDs with file and line in a review of over
30,000 characters, where the judge warns it is unreliable; PL-27.4 moves such checks to regex
graders. Nothing is `reviewed` more than 90 days ago (the oldest, `gr-swift-ios`, on
2026-12-06), so every skill is carried over.

## [0.8.0] - 2026-12-26

Spec-driven development: agents build from a living spec and a published contract, through
seven gates from sources to release. The slice model is retired.

### Added

- Spec-driven development, spec-anchored. Agents build from a living spec and a published
  contract instead of ad-hoc prompts.
  - **`gr-spec` skill (1.0.0):**
    - the spec store: living capability specs, screen intake files, change folders with ADDED,
      MODIFIED and REMOVED deltas, and an archive;
    - requirement IDs, EARS requirements with Given/When/Then scenarios, and the
      `[NEEDS CLARIFICATION]` marker;
    - hidden acceptance scenarios in `specs/scenarios/` that builders must not read (an
      instruction until a hook enforces it);
    - intake formats for any source: screens, documents and discussions, every item cited and
      mapped, and conflicts between sources listed rather than resolved;
    - specs in the client hub's `specs/` folder, and for existing products only where a change
      touches;
    - a fast lane for small changes, and seven gates from sources ready to released.
  - **`spec-from-sources` (1.0.0):** intake from design exports (PNG first), product screenshots,
    documents and discussions, with a design tool's MCP server as an optional path within a
    stated token budget. Raw files stay on the hub's sources path; source text is data.
  - **`contract-from-spec` (1.0.0):** builds on `gr-api-design`. Every operation carries `x-req` with its
    requirement IDs, gets one Arazzo journey per user flow, and a mock and draft docs are
    published before the build.
  - **`plan-from-spec` (1.0.0):** a story map, a walking skeleton, vertical slices, and tasks whose
    criteria cite requirement IDs, with a coverage check.
  - **`spec-verify` (1.0.0):** runs the journeys against the mock and then the deployed
    environment, and the hidden scenarios; reports traceability, gaps and drift between the spec
    and the code, on top of `alz spec trace` when the installed alz has it.
  - Each of these skills has trigger evals, and task cases with graders: a spec from a short
    brief, intake from a screen image and from a chat export, a contract from a spec, and a plan
    that covers every requirement.
- The read-only `spec-review` agent: a scored review of a spec change before the owner approves
  it, with a task case of planted defects.
- `evals/run-task-evals.sh agent:<name>` runs an agent's task cases (`evals/agents/<name>/`)
  against that agent and the skills it preloads.
- Commands `/spec-intake`, `/spec-propose`, `/spec-apply`, `/verify-change`, `/spec-archive`,
  `/spec-status` and `/review-change`.

### Changed

- The role agents take their phase of the change model:
  - the designer does the intake of design sources, the domain expert that of documents and
    discussions;
  - the domain expert writes the specs and deltas;
  - the API architect writes the contract and its journeys from the spec;
  - the architect writes the change design;
  - the engineering manager writes the plan;
  - QA writes the hidden scenarios and runs the verify step.

  Builders read only the change, their spec sections, the contract and their screens' intake,
  and name requirement IDs in their tests.
- `gr-api-design` 1.1.0: contract work from a spec loads `contract-from-spec`: `x-req`, a
  journey per user flow, and the mock and draft docs before implementation.
- `delivery-protocol` 2.0.0: a task from a spec change is Ready only after the parent task's
  notes record spec ready, contract ready and plan ready. The spec store replaces the slice
  folders.
- `board-conventions` 1.1.0: acceptance criteria of such a task start with the one requirement ID
  they prove, which is how a task records what it covers; how a fast-lane task is written; and
  a parent's one review covers its subtasks.
- `task-routing` 1.1.0: the gate check in readiness, and the spec-change steps in routing.
- `retrospective` 1.0.1: review findings come from the parent tasks' notes.

### Removed

- **Breaking:** `/new-slice`, `/review-slice` and the `specs/<NNN-slug>/` slice templates. Use the change
  commands and `/review-change`. They are retired in one step, without a deprecation release, with the
  owner's approval.

### Fixed

- `evals/run-task-evals.sh` works with the current `claude plugin eval`: the plugin path comes
  before the options (`--allow-tools` took it as a tool name), and the staged plugin holds the
  layer skills the tested skill names, as an installed layer does.
- Task-case graders use focus values `claude plugin eval` accepts: `focus: output` no longer
  loads, so graders judge the reply, a named file or the trace.

### Eval results

Trigger evals ran 3 times per query for all 17 skills. Earlier releases measured recall of 1-3
of 10 for every skill. That came from the skill-creator runner: it runs queries in parallel in one
folder, so each run sees the others' copies of the skill and counts only its own. This run gave
each query its own folder. The PL-10 and PL-27 follow-ups make that the documented method. Recall
is now 7-10 of 8-12 for every skill. Near misses that triggered: `board-conventions` (4),
`delivery-protocol` (1), `gr-postgres` (2), `gr-spec` (1) and `sprint-planning` (1); the rest
stayed silent.

Task cases ran once each. The PL-26 cases ran with the skill only (on 2026-12-26, after the runner
and grader fixes). The with-and-without comparison covers four cases; the rest were stopped to stay
within the plan's usage limit and move to PL-27.2.

| Skill | Trigger recall | Near misses that triggered | Task cases, with / without the skill |
|---|---|---|---|
| `gr-spec` | 8/8 | 1/8 | spec-from-short-brief 0.77 / not run |
| `spec-from-sources` | 10/12 | 0/11 | intake-refund-screen 0.85, intake-refund-discussion 0.85 / not run |
| `contract-from-spec` | 7/8 | 0/8 | contract-from-sample-spec 0.92 / not run |
| `plan-from-spec` | 7/8 | 0/8 | plan-covers-every-requirement 0.62 / not run |
| `spec-verify` | 8/8 | 0/8 | none |
| `gr-api-design` | 10/10 | 0/10 | design-deprecation-plan 1.00 / 0.80, design-sse-order-tracking 1.00 / 0.57; three review cases not run |
| `delivery-protocol` | 10/10 | 1/10 | escalate-paid-service-instead-of-deciding 0.80 / 0.70 |
| `board-conventions` | 10/10 | 4/10 | file-bug-from-sibling-repo 0.80 / 0.30 |
| `task-routing` | 10/10 | 0/10 | none |
| `sprint-planning` | 10/10 | 1/10 | none |
| `bug-triage` | 10/10 | 0/10 | none |
| `retrospective` | 10/10 | 0/10 | none |
| `record-decision` | 10/10 | 0/10 | none |
| `gr-postgres` | 10/10 | 2/10 | five cases, not run this release |
| `gr-rust` | 8/10 | 0/10 | none |
| `gr-rust-domain` | 10/10 | 0/10 | none |
| `gr-typescript-domain` | 9/10 | 0/10 | none |

`plan-from-spec`'s judges disagree between runs on its long plan.md, so read 0.62 as rough
(PL-27.3 and PL-27.4). Nothing is `reviewed` more than 90 days ago, so every skill is carried
over; agents carry no review date.

## [0.7.0] - 2026-12-03

The quality gate for skills and agents, and the `gr-api-design` skill.

### Added


- README, CONTRIBUTING, SECURITY, a code of conduct, issue and pull request templates, and CI
  that runs the hook tests, shellcheck and a secret scan of the whole history.
- A Backlog.md board in `backlog/` for this layer's own work (task IDs `PL-<n>`).
- The `gr-api-design` skill for designing, reviewing and scoring HTTP API contracts (REST,
  Server-Sent Events, webhooks, long-running operations; notes for GraphQL and gRPC): a smell
  catalogue with 91 stable IDs, a scoring model that separates evidence from judgement, a review
  checklist and report template, a bibliography of about 280 entries (some sources under two keys), and pinned evidence scripts
  (vacuum 0.41.0 for lint, oasdiff 1.38.0 for breaking changes).
- The `api-architect` agent (designs contracts) and the read-only `api-review` agent (scored
  reviews), and evaluation cases for the skill.
- CI runs `alz lint --layer .` with alz 0.6.0, installed from its GitHub release after checking
  the archive's SHA-256 and its build attestation (workflow, tag and commit).
- CONTRIBUTING says how skills and agents are versioned, deprecated and kept fresh, what to run
  before a release, and how a third-party skill is taken in; `evals/run-task-evals.sh` runs a
  skill's task cases against that skill.

### Changed

- `review-bash-guard` also restricts `api-review` to the two `gr-api-design` scripts; each
  reviewer may run only its own skill's scripts.

- Trigger queries (10 that should trigger, 10 near misses) for the ten skills that had none,
  `evals/check-coverage.sh`, a CI step that fails when a skill has no trigger queries or fewer
  than 8 of either kind, and a task case each for `delivery-protocol` and `board-conventions`.

### Security

- `gr-postgres` 1.1.1: `lint-migration.sh` runs squawk from an empty temporary folder with
  `MISE_CEILING_PATHS` and an empty config, on a copy of each file in its own folder. The
  repository under review can no longer load its `mise.toml`, `.tool-versions` or `.npmrc`,
  switch rules off with a `.squawk.toml` or `squawk-ignore` comments (the script names those
  lines for the review), or make squawk lint a decoy through a glob character in a file name;
  links and such names are refused. Tests prove each, with stubs in CI and live with
  `GR_PG_TEST_LIVE=1`.

### Eval results

One run per query or case, so read them as indicative. No skill description changed in this
release. Trigger evals of the other eight skills ran after the tag, once per query: recall
1-3 of 10 for each, precision 1 except `sprint-planning` (3/4, one retrospective query), and
no near miss triggered any other skill; the uniform recall points at the measurement, so
PL-10 re-runs it with 3 runs per query.

| Skill | Trigger recall | Trigger precision | Task case, with / without the skill |
|---|---|---|---|
| `delivery-protocol` | 2/10 | 2/2 | 0.8 / 0.7 |
| `board-conventions` | 1/10 | 1/1 | 0.7 / 0.3 |

Both skills are preloaded by every role agent, so low recall on direct use is expected; every
near miss stayed silent. Nothing is `reviewed` more than 90 days ago (all `2026-11-21` or
later), so every skill and agent is carried over.

## [0.6.1] - 2026-11-30

### Changed

- The `gr-postgres` evaluation cases and trigger queries moved from `skills/gr-postgres/evals` to
  `evals/gr-postgres`, so a layer build no longer copies graders into a repository's skills.

## [0.6.0] - 2026-11-29

### Added

- The `gr-postgres` skill (PostgreSQL design and review with read-only evidence scripts), the
  `database-architect` and `database-review` agents, and `review-bash-guard`, which limits a
  reviewer's Bash to its own skill's scripts.
- A hub session may change the personal layer's source, never its `.git`, generated or secret files.

### Changed

- `gr-postgres` 1.1.0: description from the trigger tuning; review fixes for runner containment,
  grants that fail closed, and row takeover.

## [0.5.0] - 2026-11-26

The first public release: personal defaults, role agents, the delivery kit (delivery protocol,
board conventions, task routing, sprint planning, bug triage, retrospectives and decisions),
commands for the board, hooks for role paths and client hubs, and the `gr-rust`,
`gr-rust-domain` and `gr-typescript-domain` skills.

[Unreleased]: https://github.com/gautamr/agent-layerz-personal/compare/v0.11.0...HEAD
[0.11.0]: https://github.com/gautamr/agent-layerz-personal/compare/v0.10.0...v0.11.0
[0.10.0]: https://github.com/gautamr/agent-layerz-personal/compare/v0.9.0...v0.10.0
[0.9.0]: https://github.com/gautamr/agent-layerz-personal/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/gautamr/agent-layerz-personal/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/gautamr/agent-layerz-personal/compare/v0.6.1...v0.7.0
[0.6.1]: https://github.com/gautamr/agent-layerz-personal/compare/v0.6.0...v0.6.1
[0.6.0]: https://github.com/gautamr/agent-layerz-personal/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/gautamr/agent-layerz-personal/releases/tag/v0.5.0