---
id: PL-21
title: One fresh-context review per substantial piece of work, not per subtask
status: Triage
assignee: []
created_date: '2026-12-13T13:24:00Z'
labels:
  - skill
  - process
dependencies: []
priority: high
ordinal: 18000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner feedback from a client project: a fresh-context review after every subtask caused long delays. Offer one review per whole, substantial piece of work (a parent task, a slice or a phase), with subtasks closing on their own objective checks (tests, lint, the skill's scripts, acceptance criteria). Change the Definition of Done item 'A fresh-context review happened' and the delivery-protocol skill accordingly, keeping a review mandatory for risky changes (security, payments, migrations, auth) whatever their size. This changes default behaviour: version bump per CONTRIBUTING.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 delivery-protocol says when a review is required: per parent task, slice or phase, plus always for risky changes; subtasks close on objective checks
- [ ] #2 The Definition of Done item 'A fresh-context review happened' is reworded to match, wherever it is defined
- [ ] #3 Skill version bumped per CONTRIBUTING; CHANGELOG line; delivery-protocol evals updated and re-run
<!-- AC:END -->
