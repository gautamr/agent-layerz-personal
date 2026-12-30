---
id: PL-10
title: Re-measure trigger recall with 3 runs per query across all twelve skills
status: To Do
assignee: []
created_date: '2026-12-03T16:44:00Z'
updated_date: '2026-12-30T17:16:00Z'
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

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-26: the 1-3 of 10 recall was the runner, not the skills. skill-creator scripts/run_eval.py runs queries in parallel in one project folder, and each run writes its own copy of the skill to .claude/commands; the model picks any of the identical copies, but a run counts only its own name. With each query in its own folder (a three-line change to a copy of the script), 3 runs per query gave recall 7-10 of 8-12 for all 17 skills (v0.8.0 release notes). Left: make the isolated runner the documented method in CONTRIBUTING, for example a small wrapper in evals/.

2026-12-30 (v0.9.0): a second runner limit. With 10 workers and the default 30-second timeout, the new mobile skills read 0-3 of 10 with no errors; with 4 workers and --timeout 90 the same queries triggered in every run (10/10 each). Runs were timing out, most likely while ten sessions started their plugins. The documented method should set both: isolated folders, --num-workers 4, --timeout 90.
<!-- SECTION:NOTES:END -->
