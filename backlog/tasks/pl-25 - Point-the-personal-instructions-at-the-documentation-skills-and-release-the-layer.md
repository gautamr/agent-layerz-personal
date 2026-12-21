---
id: PL-25
title: >-
  Point the personal instructions at the documentation skills and release the
  layer
status: To Do
assignee: []
created_date: '2026-12-21T14:15:00Z'
labels:
  - process
dependencies:
  - PL-22
  - PL-23
  - PL-24
priority: high
ordinal: 22000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner-approved handoff from a client-hub session (2026-12-21). The client hub bumps its layer ref once this release is out, after the alz release that adds alz check docs (agent-layerz TASK-180.6).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 One line in the personal instructions points to the documentation, distill-sources and trace-report skills
- [ ] #2 All tests and evals pass, alz lint passes with the alz release that has alz check docs, and the layer version and CHANGELOG are updated per CONTRIBUTING
- [ ] #3 A release tag is published per CONTRIBUTING and the client-hub session is told the tag
<!-- AC:END -->
