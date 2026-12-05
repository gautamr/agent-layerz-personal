# Changelog

All notable changes to this layer are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). A repository moves to a release by
changing the tag in its `layer.yaml` and running `alz build`.

## [Unreleased]

### Added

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

[Unreleased]: https://github.com/gautamr/agent-layerz-personal/compare/v0.7.0...HEAD
[0.7.0]: https://github.com/gautamr/agent-layerz-personal/compare/v0.6.1...v0.7.0
[0.6.1]: https://github.com/gautamr/agent-layerz-personal/compare/v0.6.0...v0.6.1
[0.6.0]: https://github.com/gautamr/agent-layerz-personal/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/gautamr/agent-layerz-personal/releases/tag/v0.5.0
