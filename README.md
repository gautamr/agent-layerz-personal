# agent-layerz-personal

[![CI](https://github.com/gautamr/agent-layerz-personal/actions/workflows/ci.yml/badge.svg)](https://github.com/gautamr/agent-layerz-personal/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A public **personal layer** for [agent-layerz](https://github.com/gautamr/agent-layerz) (`alz`):
the standards, role agents, delivery workflow and language skills one developer brings to every
repository, written once and composed into Claude Code (and later Codex) configuration by `alz`.

It is layer 1 of a stack: a client or team layer can refine it, and each repository's own layer
has the last word. Security only gets stricter down the stack, so a repository can tighten what
this layer sets but never loosen it.

## Use it

In a repository's `layer.yaml`, stack it first and pin a release:

```yaml
stack:
  - source: github:gautamr/agent-layerz-personal@v0.5.0
  - source: path:./.layer
```

Then run `alz build`. `alz` fetches the layer at that tag, records its revision and content hash
in `layer.lock`, and writes `AGENTS.md`, `CLAUDE.md`, `.claude/` and `.mcp.json`. `alz check`
in CI proves the generated files are current. See the agent-layerz README for installing `alz`.

**Read before you stack it.** A layer is code you trust: its hooks run scripts on your machine,
and it declares a commit identity. This layer's identity is its author's, so a repository that
stacks it as is commits under that name. Fork it and make it yours instead (below).

## What it contains

| Path | What |
| --- | --- |
| `instructions/` | Personal defaults: how to work, defaults for new projects, secrets, confidentiality |
| `agents/` | Role agents: architect, backend, frontend, platform and QA engineers, designer, domain expert, content writer, engineering manager, database, API, Flutter and Kotlin Multiplatform architects, and read-only reviewers (architecture, design, domain, security, database, API, iOS, spec) |
| `skills/` | Delivery workflow (`delivery-protocol`, `board-conventions`, `task-routing`, `sprint-planning`, `bug-triage`, `retrospective`, `record-decision`), language skills (`gr-rust`, `gr-rust-domain`, `gr-typescript-domain`), engineering skills (`gr-postgres`, `gr-api-design`, `gr-kmp`, `gr-swift-ios`, `gr-flutter`) and spec-driven development (`gr-spec`, `spec-from-sources`, `contract-from-spec`, `plan-from-spec`, `spec-verify`) |
| `commands/` | `/next-task`, `/spec-intake`, `/spec-propose`, `/spec-design`, `/spec-apply`, `/verify-change`, `/spec-archive`, `/spec-status`, `/review-change`, `/review-pr`, `/review-ios`, `/bug`, `/triage`, `/standup`, `/plan-sprint`, `/retro` |
| `hooks/` | A role path guard, a client-hub boundary guard, a review shell guard (database, API and iOS reviewers run only their skill's scripts), a session brief and an optional phone notification |
| `permissions.yaml` | Deny rules every repository inherits: no reading `.env` files or secrets, no force push |
| `models.yaml` | Model aliases by role: a strong model for planning and review, a fast one for implementation |
| `tests/` | Shell tests of the hook scripts |
| `backlog/` | This layer's own [Backlog.md](https://github.com/MrLesk/Backlog.md) board |

Skills prefixed `gr-` are the author's own; the rest are general and meant to be reused.

## Make your own

1. Fork this repository, or copy only the parts you want into a new one.
2. In `layer.yaml`, set `commit_identity` to yours (a GitHub noreply address keeps your email
   private), and change `name` and `description`.
3. Keep it free of client and employer names, hostnames, emails and secrets. It is public, and
   so is its history. `alz lint --layer .` checks the layer's files, and its leak guard scans
   them for secrets before a release.
4. Tag a release (`v0.1.0`) and stack it with `github:<you>/<repo>@v0.1.0`.

## Status

The layer follows [Semantic Versioning](https://semver.org): a change that can make a stacked
repository's build fail, or that loosens nothing but changes what agents do noticeably, is
called out in [CHANGELOG.md](CHANGELOG.md). Work is planned on the board in `backlog/`.

## Contributing

Issues and pull requests are welcome: a sharper skill, a missing role, a bug in a hook. Read
[CONTRIBUTING.md](CONTRIBUTING.md) first. Security problems go through
[SECURITY.md](SECURITY.md), never a public issue.

## License

[MIT](LICENSE)