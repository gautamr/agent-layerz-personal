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

## [0.5.0] - 2026-11-26

The first public release: personal defaults, role agents, the delivery kit (delivery protocol,
board conventions, task routing, sprint planning, bug triage, retrospectives and decisions),
commands for the board, hooks for role paths and client hubs, and the `gr-rust`,
`gr-rust-domain` and `gr-typescript-domain` skills.

[Unreleased]: https://github.com/gautamr/agent-layerz-personal/compare/v0.5.0...HEAD
[0.5.0]: https://github.com/gautamr/agent-layerz-personal/releases/tag/v0.5.0
