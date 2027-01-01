---
id: PL-28
title: >-
  Design gate in the personal layer: a reviewed architecture design doc per
  change and a living architecture per context
status: Done
assignee: []
created_date: '2026-12-31T10:20:00Z'
updated_date: '2027-01-01T22:15:00Z'
labels:
  - skill
  - agent
  - command
milestone: m-1
dependencies: []
priority: high
type: feature
ordinal: 41000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner decision, 2026-12-31: the spec and the architecture design doc are the most vital pieces of spec-driven delivery and get the most time. After sources and spec, the architect writes a design doc for the change, and it is reviewed and approved before the contract, the plan or any code. The alz side is decision-59 and TASK-185.13 to 185.15 on the agent-layerz board (spec sections 7.15 and 9.6); this card brings the personal layer's method in line with it.

The method gets eight gates: sources, spec, design (new, gate 3), contract, plan, build, verify, release. The owner approves gates 2, 3 and 5. Gate 2 needs a clean alz spec lint plus spec-review and domain-review with no blocker in fresh contexts; gate 3 needs the architect's design.md, a clean alz spec lint --gate design, and architect-review, security-reviewer and domain-review with no blocker in fresh contexts. Each change writes specs/changes/<id>/design.md: prose sections, then element blocks (ARC-<PREFIX>-<nnn>) under Architecture ADDED, MODIFIED and REMOVED, which merge on archive into a living specs/<context>/architecture.md. Only the fast lane (no proposal, exactly one ADDED or MODIFIED requirement, a Board line in deltas.md) may record gate 3 as not applicable, with the owner's approval; a removal is never fast lane. The spec gate is never not applicable, and a not-applicable record of an owner gate counts only with the owner's link. The personal layer, not alz, names and locks the reviewer lists. Generic wording only: the layer is public.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 gr-spec and its references describe eight gates with design as gate 3, the design.md and architecture.md formats, and the fast-lane and not-applicable rules exactly as alz spec section 7.15 and 9.6 state them
- [x] #2 The architect writes design.md in that format; architect-review, security-reviewer and domain-review each have a design-review checklist, and domain-review a spec-review checklist
- [x] #3 A /spec-design command runs gate 3 end to end; spec-propose, spec-apply, spec-status, verify-change and spec-archive use the eight-gate numbering
- [x] #4 The layer.yaml workflow sets and locks the spec and design reviewer lists and the owner gates once an alz release has the design gate
- [x] #5 Trigger queries and task evals cover writing a design, reviewing it, and refusing to plan or build before gate 3 passes
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2027-01-01: PL-28.1 done (PR #24 and the eval results in its notes). Criterion 4 is PL-28.2: the lock is on branch feat/workflow-lock as a draft pull request, checked with the agent-layerz main build of alz (lint ok; a repository layer that adds a reviewer builds, one that removes a check or waives the design owner fails with the lock error; alz doctor shows the keys locked by personal). It merges once an alz release has the design gate (agent-layerz TASK-185.12), with the CI pin moved to that release and its checksum.

2027-01-02: PL-28.2 done (PR #26); all criteria met. Released in layer 0.10.0 (the design gate) and 0.11.0 (the workflow lock, needs alz 0.7.0).
<!-- SECTION:NOTES:END -->
