---
id: PL-27
title: >-
  Eval quality for the layer: repeated runs, baselines, a checked judge,
  deterministic graders and tracked results
status: To Do
assignee: []
created_date: '2026-12-26T04:40:00Z'
labels:
  - process
dependencies: []
priority: medium
ordinal: 35000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The first valid task-eval run (2026-12-26, PL-26 kit) showed the method works but its numbers are weak evidence: one run per case, no comparison with and without the skill, an unchecked Haiku judge that disagrees with itself on long files, structural rules judged by an LLM, and results that stay on one machine. This track makes a task-eval score something a release can rely on. It is separate from PL-26 and applies to every skill and agent with task cases.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Every subtask is Done
- [ ] #2 CONTRIBUTING describes the eval method as used: runs per case, baseline, judge, deterministic graders and where results are recorded
- [ ] #3 The task cases of every skill and agent that has them are run under the new method once, and the results are recorded
<!-- AC:END -->
