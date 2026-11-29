## What and why

<!-- What changes for agents in a repository that stacks the next release, and why. -->

Task: <!-- PL-<n>, or "none" for a small fix -->

## Checklist

- [ ] `alz lint --layer .` passes
- [ ] Every test in `tests/` passes; a hook change has a test
- [ ] CHANGELOG.md `Unreleased` has a line for anything a user of the layer would notice
- [ ] No client or employer names, hostnames, emails, secrets or machine paths, in files or commit messages
- [ ] A hook or permission change says how it fails closed
