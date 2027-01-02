---
id: PL-22
title: >-
  Documentation skill: final-state docs in repositories, the audit trail on the
  hub board
status: To Do
assignee: []
created_date: '2026-12-21T14:15:00Z'
updated_date: '2027-01-02T02:43:00Z'
labels:
  - skill
dependencies: []
priority: high
ordinal: 19000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner-approved handoff from a client-hub session (2026-12-21). The rule: a hub repository holds the board and the full audit trail of its docs (history, moves, review evidence, reasoning); any other repository holds only final-state docs, whose audit trail is front matter only (created and last-reviewed dates, an owner role or board handle). A doc may point to a decision or story by one ID but never narrates task history. Agents today write history and evidence into whatever repository they work in. alz enforces the rule with alz check docs (agent-layerz TASK-180); this skill teaches it and must use the same rule IDs, which agent-layerz TASK-180.1 fixes in the spec. The layer is public: generic wording only.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A documentation skill (named per CONTRIBUTING) covers final-state docs in repositories, the audit trail on the hub board, ID pointers instead of narration, one fact in one home, the front matter rules, and how to move existing history from a repository to the hub
- [ ] #2 Every rule the skill states cites the matching alz docs rule ID from the agent-layerz spec table (TASK-180.1), one to one
- [ ] #3 Trigger evals and any script tests pass; skill version and CHANGELOG line per CONTRIBUTING; no client names (PL-3 check)
- [ ] #4 Owner, 2027-01-02: a final-state doc's front matter carries created, updated and version (semver of the doc), as well as the owner role and last-reviewed
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Owner, 2027-01-02: final docs in repositories carry created, updated and version. PL-33 applies the same rule to the living specs, and agent-layerz checks it in alz check docs.
<!-- SECTION:NOTES:END -->
