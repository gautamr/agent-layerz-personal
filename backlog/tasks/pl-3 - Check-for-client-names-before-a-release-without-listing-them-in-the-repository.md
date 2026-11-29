---
id: PL-3
title: Check for client names before a release without listing them in the repository
status: To Do
assignee: []
created_date: '2026-11-29T14:00:00Z'
labels:
  - area:security
milestone: m-0
dependencies: []
priority: high
type: task
ordinal: 3000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
forbid_patterns that name clients cannot live in this public layer, because the list would publish the names; an earlier version did exactly that, and the history was rewritten to remove it. agent-layerz TASK-103 makes alz read extra forbid patterns from a private file in the user's config. Until then, check by hand before each tag. Once TASK-103 ships, the maintainer keeps the patterns in that file and alz lint enforces them locally; CI cannot hold them, since a public repository's logs and secrets are not the place for a list of client names.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The release steps in CONTRIBUTING.md say to run alz lint with the private patterns file before tagging (diff)
- [ ] #2 A release made after agent-layerz TASK-103 shipped was linted with the private file (note with the alz version, no pattern text)
<!-- AC:END -->
