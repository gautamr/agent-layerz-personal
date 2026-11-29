---
id: PL-5
title: Release v0.6.0 with the open-source files and the database skills
status: To Do
assignee: []
created_date: '2026-11-29T14:00:00Z'
labels:
  - area:release
milestone: m-0
dependencies: []
priority: medium
type: chore
ordinal: 5000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The next release ships the open-source files of PL-1 and the work committed on main since v0.5.0 (gr-postgres, the database agents, the review Bash guard and hub-guard fixes). Update CHANGELOG, tag v0.6.0 on GitHub, then move agent-layerz's layer.yaml to the new tag with alz build.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 CHANGELOG.md has a 0.6.0 section and the tag exists on GitHub (release link)
- [ ] #2 agent-layerz stacks v0.6.0 and its alz check passes (PR link)
<!-- AC:END -->
