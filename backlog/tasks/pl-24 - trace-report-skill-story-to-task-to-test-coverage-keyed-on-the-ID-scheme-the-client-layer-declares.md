---
id: PL-24
title: >-
  trace-report skill: story to task to test coverage, keyed on the ID scheme the
  client layer declares
status: Done
assignee: []
created_date: '2026-12-21T14:15:00Z'
updated_date: '2026-12-25T17:29:00Z'
labels:
  - skill
dependencies:
  - PL-22
priority: medium
ordinal: 21000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner-approved handoff from a client-hub session (2026-12-21). With history kept on the hub and repositories holding only final-state docs and ID pointers, the hub needs a way to show which stories have tasks and which tasks have tests. The ID scheme (for example story and task prefixes) differs per client, so the skill reads it from the client layer instead of hard-coding one.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The skill reports, for each story, its tasks and the tests that cover them, and lists the gaps: a story with no task, a task with no test, a test that names an unknown ID
- [ ] #2 IDs are matched by the scheme the client layer declares, with a test or eval for two different schemes
- [ ] #3 The report only reads; trigger evals and any script tests pass; CHANGELOG line per CONTRIBUTING; no client names (PL-3 check)
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Closed as superseded by PL-26.5 (2026-12-25): the spec-verify skill reports requirement to task to test coverage, keyed on REQ-<PREFIX>-<nnn> IDs whose prefixes the spec profile declares, and builds on alz spec trace when the installed alz has it. No trace-report skill will be written.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Superseded by PL-26.5 (spec-verify). Nothing was built under this task.
<!-- SECTION:FINAL_SUMMARY:END -->
