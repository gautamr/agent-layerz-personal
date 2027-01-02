---
id: PL-29
title: >-
  Design doc sections for research, scale, rollout and open problems, with no
  invented figures
status: To Do
assignee: []
created_date: '2027-01-02T02:42:00Z'
labels:
  - skill
  - agent
milestone: m-1
dependencies: []
priority: high
type: feature
ordinal: 44000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner decision, 2027-01-02: every design must read the research that already exists, search for recent work, plan for scale from one user to planet scale, ship behind feature flags, and name the hard and unsolved parts. Today the design.md format in gr-spec references/formats.md has none of these sections. It also asks for "non-functional targets with numbers" without saying where a number comes from, so an architect can invent one. This card adds four sections to design.md: Prior art and research, Scale path, Rollout and flags, and Hard parts and open problems. It also adds the rule that every figure in a design cites a source or is marked proposed and raised as a question. The architect agent and architect-review check all of this. agent-layerz lints the new sections at the design gate through its own card. Generic wording only: the layer is public.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 gr-spec references/formats.md design.md has four new sections: Prior art and research (the project's research docs read, plus recent external sources with links and access dates), Scale path (the tier served now and what breaks at each next tier, up to planet scale, with the seam that lets it grow), Rollout and flags (the flag, its owner, its removal date and the kill switch), and Hard parts and open problems (what is unsolved, in the project and in the field)
- [ ] #2 gr-spec and the architect agent say that every number in a design (targets, limits, tiers, costs) cites a source, or is marked proposed and added as a question to the profile's register, never invented
- [ ] #3 The architect agent reads the research folder the client or repository profile names before designing, and searches for current external sources. The delivery profile names that folder (profiles.md documents the key)
- [ ] #4 The architect-review checklist reports a missing section, a research section with no access dates, and an uncited figure as a BLOCKER
- [ ] #5 An eval case per new rule (architect write-design-md and architect-review) passes. The skill and agent versions are bumped per CONTRIBUTING, with a CHANGELOG line
<!-- AC:END -->
