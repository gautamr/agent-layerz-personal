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
- **Evals** (`evals/<skill>/`): every skill has `trigger-queries.json`, with at least 8 queries
  that should trigger it and 8 near misses that should not. A skill with scripts or a
  checklist also has task cases (`<case>/prompt.md`, `case.yaml` and `graders/`), in the
  layout `claude plugin eval` reads, run with `evals/run-task-evals.sh`. `evals/gr-postgres`
  is the example to copy. An agent's task cases live in `evals/agents/<agent>/` and run with
  `evals/run-task-evals.sh agent:<agent>`. Evals live outside `skills/` so a build never copies graders into a
  repository. An llm grader judges the final reply by default. To judge a file the run writes,
  set `focus:` to `source: file` and `path:` with its exact path (no glob), so give the prompt
  names that fix the path. `focus: trace` is for what the run did, and the judge sees it with
  messages elided from the middle; `focus: files` shows only file names.

## How skills and agents change

Repositories pin this layer by tag, so a change to a skill or an agent changes what agents do in
every repository that upgrades. Each skill declares `metadata` in its frontmatter: `owner`,
`layer`, `version` and `reviewed`. Agents get the same keys once alz accepts them (PL-9); until
then, an agent's change is described in the CHANGELOG line.

### Versions

`version` follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html), judged by what an
agent does differently, not by the size of the diff:

| Bump | When | Example |
|---|---|---|
| **Major** | Default behaviour changes, a rule is removed or reversed, or the skill triggers in fewer situations | `gr-rust` stops recommending one error crate for another; a description loses "migrations" from what it covers; an agent loses a tool |
| **Minor** | A capability, reference, script or trigger is added, and everything that worked before still works | `gr-postgres` gains a partitioning reference; a description adds "deadlocks" to when it applies |
| **Patch** | Wording, a fixed example or citation, or a script fix that keeps what it reports | a typo; a broken link; `lint-migration.sh` running from an empty folder (1.1.0 to 1.1.1) |

- Bump `version` in the same pull request as the change, and name the skill and its new
  version in the CHANGELOG line.
- The layer's own version (`layer.yaml`, the tag) takes the largest bump of anything in the
  release. While the layer is `0.x`, a major change to a skill or agent bumps the layer's minor
  version, and the CHANGELOG line says it is breaking.
- A description change that could change triggering needs a run of the skill's trigger evals,
  with the before and after precision and recall in the pull request.

### Deprecation

1. Say so at the start of the `description` ("Deprecated: use `<other>` instead.") and in the
   body, and add a `Deprecated` line to the CHANGELOG. This is a minor bump.
2. Keep it working for at least one minor release of the layer.
3. Remove it at the next major release of the layer (the next minor while the layer is `0.x`),
   with a `Removed` line in the CHANGELOG that names what replaces it.

### Freshness

- Set `reviewed` to the day of every substantive review: someone read the whole skill or agent
  against current practice and its sources, not just the lines a change touched.
- Before each release, anything whose `reviewed` date is more than 90 days old is listed in the
  release notes, and either reviewed or carried over on purpose.

### Third-party skills

A skill or agent written by someone else is code that runs on users' machines. Before it comes
into this layer:

- [ ] Its license allows redistribution, and the license text is kept next to it, with a
      `NOTICE` that names the source and what was changed.
- [ ] It is pinned to a commit (not a branch or a tag), and the commit is recorded in the
      `NOTICE`.
- [ ] Every script and hook in it has been read and security-reviewed in the pull request, and
      any tool it installs is pinned by version and checksum.
- [ ] It makes no network calls, or the skill states why it needs each one.
- [ ] It names no client, employer or person, and passes `alz lint --layer .`.
- [ ] It has trigger evals like any other skill, and its `owner` is whoever maintains it here.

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

Before tagging:

1. Run every skill's evals. They call a model, so they run here rather than on each pull
   request:
   - trigger evals, with skill-creator's runner, from the skill-creator folder:
     `python3 -m scripts.run_eval --eval-set <layer>/evals/<skill>/trigger-queries.json --skill-path <layer>/skills/<skill>`;
   - task cases, where a skill has them:
     `evals/run-task-evals.sh <skill> --scaffold --allow-tools Write Edit Bash`. It stages the
     skill with its cases so that `claude plugin eval` tests that skill; a run against the layer
     folder itself resolves no plugin and tests plain Claude Code.
2. Summarise the results in the release notes: precision and recall for each skill's trigger
   evals, and each task case's score with and without the skill. Say which changed since the
   last release and why.
3. List the skills and agents whose `reviewed` date is more than 90 days old, and say for each
   whether it was reviewed now or carried over.
4. Move `Unreleased` in the CHANGELOG to the new version, and set `version` in `layer.yaml`.

## Work on the board

Planned work is on a [Backlog.md](https://github.com/MrLesk/Backlog.md) board in `backlog/`
(task IDs `PL-<n>`). Read and change it with the `backlog` CLI, never by editing its files.
Changes that need a change in `alz` itself belong on the
[agent-layerz board](https://github.com/gautamr/agent-layerz) instead.

## Code of conduct

Everyone taking part follows the [Code of Conduct](CODE_OF_CONDUCT.md).
