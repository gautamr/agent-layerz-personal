---
id: PL-30
title: >-
  Code-quality standard: no duplication, bounded complexity, Clean Code and
  design for flexibility, within the functional style
status: To Do
assignee: []
created_date: '2027-01-02T02:42:00Z'
labels:
  - skill
milestone: m-1
dependencies: []
priority: high
type: feature
ordinal: 45000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner decision, 2027-01-02: code follows a combination of four things. 1) Little duplicate code (DRY). 2) Bounded cyclomatic complexity. 3) Robert C. Martin's Clean Code: names, small functions, one level of abstraction, no side effects hidden in a query. 4) Hanson and Sussman's Software Design for Flexibility: additive design, combinators, generic dispatch, and layering, so code never programs itself into a corner. All of this sits on top of the functional, immutable default in instructions/00-core.md. Where Clean Code's object-oriented advice conflicts with the functional style, the card proposes how to settle it and the owner approves. Cite the books by title. Never copy their text or commit them (no PDFs in git).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A shared reference (for example skills/delivery-protocol/references/code-quality.md, or a new gr-code-quality skill, as the plan decides) states the four rules with checks a reviewer can apply
- [ ] #2 Complexity and duplication thresholds are proposed with their sources (tool defaults and published guidance, with access dates) and approved by the owner before they go in. No number is invented
- [ ] #3 The rules name the tools that enforce them per language skill: gr-rust (clippy cognitive_complexity, for example), gr-typescript-domain, gr-kmp, gr-flutter and gr-swift-ios. Each language skill links the reference
- [ ] #4 Each place where Clean Code and the functional style disagree is settled in writing, with the owner's approval recorded in the notes
- [ ] #5 architect-review and the language review agents check the rules. An eval case passes. The versions are bumped, with a CHANGELOG line
<!-- AC:END -->
