---
id: PL-2
title: Run alz lint on the layer in CI with a pinned alz release
status: In Progress
assignee:
  - '@gautamr'
created_date: '2026-11-29T14:00:00Z'
updated_date: '2026-12-03T15:55:00Z'
labels:
  - area:ci
milestone: m-0
dependencies: []
priority: medium
type: task
ordinal: 2000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
alz lint --layer . checks every layer file as a build would, and its leak guard runs the secret scan and the private-hostname heuristic. CI should run it with a pinned alz release, installed from the agent-layerz GitHub release with its SHA-256 and attestation checked. Waits for the first alz release (agent-layerz TASK-55.8.4).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 CI installs a pinned alz release, verifies its checksum and attestation, and runs alz lint --layer . (run link)
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-03: unblocked. alz v0.6.0 is on GitHub releases with four binaries and checksums (agent-layerz run 47039668504; the crates.io job of that run is a separate owner action). alz lint --layer . on this layer passes today with three leak-host warnings (.gitignore, hooks/scripts/hub-guard.sh, tests/hub-guard.test.sh) that are false positives: settings.local.json and CLAUDE.local look like .local host names. Warnings do not fail lint, so CI can run it now.

2026-12-03: CI job 'alz lint' added to .github/workflows/ci.yml. It downloads alz 0.6.0 (x86_64-unknown-linux-musl), checks the archive's SHA-256 against the value pinned in the workflow (from the release's SHA256SUMS), verifies its build attestation with gh against repo gautamr/agent-layerz, signer workflow release.yml, ref refs/tags/v0.6.0, commit cda8870 and no self-hosted runner, then runs alz lint --layer .
- Checked locally: the same install commands pass; the attestation check fails (rc 1) with a wrong commit digest; the Linux binary in a clean ubuntu:24.04 container with no network and no config prints 'lint ok: personal' (rc 0); alz 0.6.0 lint exits 1 on a layer copy with an invalid agent field. actionlint and zizmor --offline --pedantic report nothing.
- AC #1 waits for the run link on the pull request.
<!-- SECTION:NOTES:END -->
