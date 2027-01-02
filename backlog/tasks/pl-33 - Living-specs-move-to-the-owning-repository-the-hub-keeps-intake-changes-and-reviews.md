---
id: PL-33
title: >-
  Living specs move to the owning repository; the hub keeps intake, changes and
  reviews
status: To Do
assignee: []
created_date: '2027-01-02T02:42:00Z'
updated_date: '2027-01-02T02:43:00Z'
labels:
  - skill
  - command
milestone: m-1
dependencies:
  - PL-22
priority: high
type: feature
ordinal: 48000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner decision, 2027-01-02: individual repositories hold the final docs, and the hub holds the raw, audited material and the discussions. gr-spec §1 keeps the whole spec store in one place today: living spec.md and architecture.md, intake, changes and scenarios. The split: the hub keeps sources, intake (screens/ and sources/), changes/ with their proposals, deltas and designs, the hidden scenarios, and the review records. The repository that owns a context keeps that context's living spec.md and architecture.md, as final docs with created, updated and version front matter (PL-22's rule, extended). Archiving a change writes the living files into the owning repository. The profile maps each context to its repository. This card also settles the hidden-scenarios path: /spec-propose says specs/scenarios/, the profile example says specs/<context>/scenarios/. alz's archive change is on the agent-layerz board.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 gr-spec §1 and references/formats.md give the split layout, and the profile key that maps each context to its owning repository and folder
- [ ] #2 The living spec.md and architecture.md carry front matter with created, updated and version. Archive bumps version and updated
- [ ] #3 /spec-archive, /spec-design, /spec-propose and spec-verify read and write the living files in the owning repository
- [ ] #4 One hidden-scenarios path is used everywhere (gr-spec, /spec-propose, the architect's never-read rule, spec-verify)
- [ ] #5 Evals updated and passing. The versions are bumped, with a CHANGELOG line that says how a hub migrates
<!-- AC:END -->
