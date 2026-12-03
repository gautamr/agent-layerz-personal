---
id: PL-10
title: Re-measure trigger recall with 3 runs per query across all twelve skills
status: To Do
assignee: []
created_date: '2026-12-03T16:44:00Z'
labels:
  - discovered
  - area:skills
milestone: m-0
dependencies: []
priority: low
ordinal: 10000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
PL-7's single-run pass found direct-use recall of 1-3 out of 10 for every skill, with almost no false triggers. That uniform pattern suggests the measurement (one run, many competing skills, claude -p) more than the descriptions. Re-run with 3 runs per query, compare against a skill known to trigger (gr-postgres), and change a description only if a skill is an outlier.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Trigger evals re-run with 3 runs per query for all twelve skills, precision and recall recorded in the notes (eval output summary)
<!-- AC:END -->
