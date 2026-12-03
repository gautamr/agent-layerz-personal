---
id: PL-2
title: Run alz lint on the layer in CI with a pinned alz release
status: To Do
assignee: []
created_date: '2026-11-29T14:00:00Z'
updated_date: '2026-12-03T14:35:00Z'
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
<!-- SECTION:NOTES:END -->
