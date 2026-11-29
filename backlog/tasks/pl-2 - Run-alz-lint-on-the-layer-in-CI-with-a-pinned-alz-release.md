---
id: PL-2
title: Run alz lint on the layer in CI with a pinned alz release
status: To Do
assignee: []
created_date: '2026-11-29T14:00:00Z'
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
