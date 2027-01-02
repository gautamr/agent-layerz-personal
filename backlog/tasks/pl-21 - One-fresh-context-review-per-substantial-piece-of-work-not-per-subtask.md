---
id: PL-21
title: One fresh-context review per substantial piece of work, not per subtask
status: To Do
assignee: []
created_date: '2026-12-13T13:24:00Z'
updated_date: '2027-01-02T02:43:00Z'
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
- [ ] #4 Owner budget, 2027-01-02: a spec change gets three review rounds. Gate 2: spec-review only. Gate 3: architect-review, security-reviewer and domain-review together, once. After the build: one review of the whole parent task. Fixes are not re-reviewed unless a BLOCKER was found. gr-spec §5, its gate table, /spec-propose, /spec-design and /review-change say so
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Owner, 2027-01-02: accepted the review budget proposal (three rounds per spec change; re-review only after a BLOCKER) and moved this card out of Triage. Today one change gets about four rounds with two or three agents each (gates 2, 3 and 4, plus /review-change).
<!-- SECTION:NOTES:END -->
