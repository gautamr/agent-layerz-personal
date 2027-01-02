---
id: PL-31
title: >-
  Feature-flag development by default: each new feature ships dark with an owner
  and a removal date
status: To Do
assignee: []
created_date: '2027-01-02T02:42:00Z'
updated_date: '2027-01-02T02:43:00Z'
labels:
  - skill
milestone: m-1
dependencies:
  - PL-29
priority: high
type: feature
ordinal: 46000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner decision, 2027-01-02: development is feature-flag enabled. Today only gr-kmp asks for a flag, and only on risky changes. Nothing in delivery-protocol, gr-spec or plan-from-spec makes a flag the default, and nothing plans its removal. This card makes it the default. Each new user-facing feature or behaviour change merges dark behind a rollout flag that has an owner, a removal date and a kill switch. The flag controls rollout only: it never grants a paid capability or gates an invariant. plan-from-spec adds the tasks to turn the flag on and to remove it. A client profile may add its own boundary rules.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 delivery-protocol (or the code-quality reference) states the default: a flag, its owner, its removal date and its kill switch for every new user-facing feature, and when no flag is needed (docs, internal refactors, fast-lane bug fixes)
- [ ] #2 plan-from-spec creates the rollout task and the flag-removal task for each flagged slice, and the plan-ready gate fails without them
- [ ] #3 The Rollout and flags section of design.md (the design-sections card) is what plan-from-spec reads
- [ ] #4 The language skills' existing flag guidance (gr-kmp, gr-flutter) points to the one default rather than repeating it
- [ ] #5 An eval case passes. The versions are bumped, with a CHANGELOG line
<!-- AC:END -->
