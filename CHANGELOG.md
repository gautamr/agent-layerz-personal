# Changelog

All notable changes to this layer are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/spec/v2.0.0.html). A repository moves to a release by
changing the tag in its `layer.yaml` and running `alz build`.

## [Unreleased]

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

### Security

- `gr-postgres` 1.1.1: `lint-migration.sh` runs squawk from an empty temporary folder with
  `MISE_CEILING_PATHS` and an empty config, on a copy of each file in its own folder. The
  repository under review can no longer load its `mise.toml`, `.tool-versions` or `.npmrc`,
  switch rules off with a `.squawk.toml` or `squawk-ignore` comments (the script names those
  lines for the review), or make squawk lint a decoy through a glob character in a file name;
  links and such names are refused. Tests prove each, with stubs in CI and live with
  `GR_PG_TEST_LIVE=1`.

## [0.5.0] - 2026-11-26

The first public release: personal defaults, role agents, the delivery kit (delivery protocol,
board conventions, task routing, sprint planning, bug triage, retrospectives and decisions),
commands for the board, hooks for role paths and client hubs, and the `gr-rust`,
`gr-rust-domain` and `gr-typescript-domain` skills.

[Unreleased]: https://github.com/gautamr/agent-layerz-personal/compare/v0.5.0...HEAD
[0.5.0]: https://github.com/gautamr/agent-layerz-personal/releases/tag/v0.5.0
