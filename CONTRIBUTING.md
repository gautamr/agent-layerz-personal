# Contributing

Thanks for improving this layer. It is used by real repositories through `alz`, so a change here
changes what agents do in every repository that stacks the next release.

## Before you start

- **Open an issue first** for anything bigger than a typo: a new skill, agent, command or hook,
  or a change to what an existing one tells agents to do. The issue forms ask what you want to
  change and why.
- **Public means public, history included.** Never put client or employer names, domains,
  hostnames, emails, people's identities, secrets or paths from your machine into a file, a test,
  a commit message or an issue. Write "a client" or describe the kind of thing instead.
- **Layers are trusted code.** A hook runs a script on the user's machine. Hook changes need a
  test in `tests/` and a security review in the pull request.

## Set up

You need [`alz`](https://github.com/gautamr/agent-layerz) and a POSIX shell with bash.

```sh
git clone https://github.com/gautamr/agent-layerz-personal.git
cd agent-layerz-personal
alz lint --layer .               # checks every layer file, as a build would
for t in tests/*.test.sh; do bash "$t" || exit 1; done
```

To try a change in a repository, stack your clone with `source: path:../agent-layerz-personal`
instead of the `github:` source, run `alz build` there, and look at the generated files.

## What good changes look like

- **Skills** (`skills/<name>/SKILL.md`): a `description` that says when to use the skill, then
  instructions an agent can follow without guessing. Small files; references in
  `references/` when the main file grows.
- **Agents** (`agents/<name>.md`): one role, the tools it needs and no more. Reviewers are
  read-only.
- **Hooks** (`hooks/hooks.yaml`, `hooks/scripts/`): fail closed, quote every expansion, never
  read `.env` files, and run within their timeout. Each one has a test.
- **Wording**: plain, direct sentences; say what to do, not what to avoid, where you can.

## Pull requests

- One change per pull request, described with what changed, why, and the checks you ran.
- Commit messages follow [Conventional Commits](https://www.conventionalcommits.org), for
  example `feat(skills): ...` or `fix(hooks): ...`, and end with the board task ID when there
  is one, such as `(PL-3)`.
- CI runs `alz lint --layer .` with a pinned alz release (its checksum and build attestation
  checked), the hook tests, shellcheck and a secret scan of the whole history. A pull request
  merges when CI passes and the maintainer has reviewed it.
- Add a line to the `Unreleased` section of [CHANGELOG.md](CHANGELOG.md) for anything a user
  of the layer would notice.

## Releases

The maintainer tags releases (`v<major>.<minor>.<patch>`). Repositories move to a release by
changing the tag in their `layer.yaml` and running `alz build`, so every release is an explicit
upgrade, never a silent one.

## Work on the board

Planned work is on a [Backlog.md](https://github.com/MrLesk/Backlog.md) board in `backlog/`
(task IDs `PL-<n>`). Read and change it with the `backlog` CLI, never by editing its files.
Changes that need a change in `alz` itself belong on the
[agent-layerz board](https://github.com/gautamr/agent-layerz) instead.

## Code of conduct

Everyone taking part follows the [Code of Conduct](CODE_OF_CONDUCT.md).
