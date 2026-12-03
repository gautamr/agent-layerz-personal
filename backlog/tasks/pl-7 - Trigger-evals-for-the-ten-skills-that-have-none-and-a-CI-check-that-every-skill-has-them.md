---
id: PL-7
title: >-
  Trigger evals for the ten skills that have none, and a CI check that every
  skill has them
status: Done
assignee:
  - '@gautamr'
created_date: '2026-12-03T14:34:00Z'
updated_date: '2026-12-03T16:44:00Z'
labels:
  - area:ci
  - area:skills
milestone: m-0
dependencies: []
priority: medium
type: task
ordinal: 7000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Only gr-postgres and gr-api-design have evals (evals/<skill>/trigger-queries.json plus task cases with graders). The other ten skills have none: board-conventions, bug-triage, delivery-protocol, gr-rust, gr-rust-domain, gr-typescript-domain, record-decision, retrospective, sprint-planning, task-routing. A description change can stop a skill from triggering, or make it trigger where it should not, and nothing would show it. Follow the gr-postgres pattern: realistic queries that should trigger the skill, and near misses that should not (another language, another engine, a neighbouring skill's job). delivery-protocol and board-conventions are preloaded by every role agent, so their trigger queries measure direct use only; each also gets one task case, since a regression there changes every agent.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 Each of the ten skills has evals/<skill>/trigger-queries.json with at least 8 queries that should trigger it and 8 near misses that should not (diff)
- [x] #2 Each skill's trigger evals were run, and the precision and recall are recorded in the task notes; any description changed as a result has its version bumped (eval output summary)
- [x] #3 delivery-protocol and board-conventions each have one task case with graders (diff)
- [x] #4 CI fails when a skill under skills/ has no evals/<skill>/trigger-queries.json, with a test that proves it (run link)
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-03: trigger-queries.json (10 should trigger, 10 near misses) added for the ten skills; evals/check-coverage.sh plus tests/eval-coverage.test.sh, and a CI step that runs the check. It fails on origin/main naming the ten skills and passes here. Still open: the trigger-eval results (AC #2), the delivery-protocol and board-conventions task cases (AC #3), and the CI run link (AC #4).

2026-12-03 (cheap pass, 1 run per query/case, no description changed yet): trigger evals delivery-protocol recall 2/10, precision 2/2; board-conventions recall 1/10, precision 1/1 (all near misses correctly stayed silent). Both skills are preloaded by role agents, so low direct-use recall may be expected; to be judged before any description change. Task cases (with vs without skill, 1 run): delivery-protocol escalate-paid-service-instead-of-deciding 0.8 vs 0.7 (fails: no other task started, handover); board-conventions file-bug-from-sibling-repo 0.7 vs 0.3 (fails: Triage status, observable ACs, no backlog execution). Cost about $1.33. Remaining: the other eight skills' trigger evals, the CI run link.

2026-12-03 (remaining eight, 1 run per query, no description changed): recall / precision / near-miss false triggers: bug-triage 2/10, 2/2, 0/10; gr-rust 1/10, 1/1, 0/10; gr-rust-domain 2/10, 2/2, 0/10; gr-typescript-domain 2/10, 2/2, 0/10; record-decision 1/10, 1/1, 0/10; retrospective 3/10, 3/3, 0/10; sprint-planning 3/10, 3/4, 1/10 (false trigger: 'run the retro for the sprint that just ended', a retrospective query); task-routing 3/10, 3/3, 0/10. With delivery-protocol 2/10 and board-conventions 1/10, all ten skills sit at 1-3 of 10 recall with near-perfect precision. That uniformity points at the measurement (one run, competing skills, claude -p) rather than ten weak descriptions, so no description was changed and no version bumped; PL-10 re-measures with 3 runs. CI run for the coverage check: https://github.com/gautamr/agent-layerz-personal/actions/runs/47151471274. Cost of the remaining eight: not metered by the runner.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Trigger queries (10 + 10) for ten skills, evals/check-coverage.sh with a CI step and test, task cases for delivery-protocol and board-conventions (with-skill 0.8 and 0.7 against 0.7 and 0.3 without). Trigger evals run once per query for all ten skills: precision near 1, recall 1-3 of 10; results in the notes and the 0.7.0 changelog (eight of them added after the release). No description changed. Left open: PL-10 re-measures with 3 runs.
<!-- SECTION:FINAL_SUMMARY:END -->
