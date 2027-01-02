---
id: PL-32
title: 'An audit record for every delivery stage: gates, reviews and agent runs'
status: To Do
assignee: []
created_date: '2027-01-02T02:42:00Z'
labels:
  - skill
  - process
milestone: m-1
dependencies: []
priority: high
type: feature
ordinal: 47000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner decision, 2027-01-02: every stage and process of development must be auditable. Gate lines in the parent task's notes, checksummed sources and decisions cover part of it today. But a review's findings, an agent run's inputs and outcome, and a stage's inputs have no one format, and review files end up in change folders. This card defines one record line per stage, and where it goes (the hub board). The line gives the stage or gate, who did it, when, the inputs with their commit or SHA-256, the outcome, and the link to the evidence. delivery-protocol, gr-spec and the change commands write that line.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 delivery-protocol references/formats.md defines the stage record: stage, actor (agent or owner handle), UTC time, inputs with commit or SHA-256, outcome, and the evidence link
- [ ] #2 gr-spec §5 gate lines, /review-change, /verify-change and /spec-archive write that record to the parent task's notes. Review findings go in the notes, never as files in the change folder
- [ ] #3 A retrospective can list, for one change, every stage with its record, and the eval case shows that
- [ ] #4 The versions are bumped, with a CHANGELOG line
<!-- AC:END -->
