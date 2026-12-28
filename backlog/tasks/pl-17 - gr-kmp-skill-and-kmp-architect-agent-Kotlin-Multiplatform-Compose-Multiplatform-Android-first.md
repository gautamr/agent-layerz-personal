---
id: PL-17
title: >-
  gr-kmp skill and kmp-architect agent: Kotlin Multiplatform + Compose
  Multiplatform, Android first
status: In Progress
assignee: []
created_date: '2026-12-10T21:04:00Z'
updated_date: '2026-12-28T14:44:00Z'
labels:
  - skill
  - agent
dependencies: []
priority: high
ordinal: 14000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The same depth as gr-flutter for Kotlin Multiplatform with Compose Multiplatform, which the owner chose on 2026-12-11: references for architecture, domain types, state and effects, Compose UI, design system, SDUI/CMS/flags, performance, Android, iOS, build, security, testing and delivery; a smell catalogue with stable IDs; scripts (offline audit, DTCG-to-Compose tokens, osv scan, freshness against Maven, opt-in Gradle checks); a dated source registry and a learning loop.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 skills/gr-kmp with references, scripts, assets and a sources file with access dates
- [x] #2 kmp-architect agent using gr-kmp, delivery-protocol, board-conventions and record-decision
- [x] #3 Tests for the scripts (tests/gr-kmp.test.sh), trigger evals and task cases
- [ ] #4 Skill-creator eval loop run with and without the skill, results reviewed by the owner
- [ ] #5 Generated Kotlin (tokens) and reference examples compiled with a real JDK, Gradle and Xcode
- [ ] #6 Used through alz on a real KMP app, with lessons recorded
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-28: the skill, agent, tests (107 checks), trigger queries and task cases are committed for review in the gr-kmp PR. Left: #4 the with-and-without eval loop reviewed by the owner, #5 compiling generated Kotlin with a JDK, Gradle and Xcode, #6 use on a real KMP app (the spec-driven pilot under PL-26.11).
<!-- SECTION:NOTES:END -->
