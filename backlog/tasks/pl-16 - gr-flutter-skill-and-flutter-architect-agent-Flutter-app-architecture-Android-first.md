---
id: PL-16
title: >-
  gr-flutter skill and flutter-architect agent: Flutter app architecture,
  Android first
status: Done
assignee: []
created_date: '2026-12-06T18:51:00Z'
updated_date: '2026-12-28T15:17:00Z'
labels:
  - skill
  - agent
dependencies: []
priority: high
ordinal: 13000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
A skill and an architect agent for building Flutter apps at staff level, Android first: DDD and type-level Dart, functional core with effects at the edge, design system generated from Figma DTCG tokens; server-driven UI, CMS and flags within store policy, native Kotlin bridges when measured, performance budgets, Play and Android 16/17 requirements, MASVS security, testing and CI. Evidence scripts (offline audit, token generator, osv scan, freshness, opt-in analyze/test), a smell catalogue with stable IDs, a dated source registry and a learning loop so the skill improves from recorded evidence.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 skills/gr-flutter with references, scripts, assets and a sources file with access dates
- [x] #2 flutter-architect agent using gr-flutter, delivery-protocol, board-conventions and record-decision
- [x] #3 Tests for the scripts (tests/gr-flutter.test.sh), trigger evals and at least one task case
- [ ] #4 Skill-creator eval loop run with and without the skill, results reviewed by the owner
- [ ] #5 Generated Dart (tokens) and the reference examples compiled with a real Flutter SDK
- [ ] #6 Used through alz on a real Flutter app, with lessons recorded
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-28: the owner chose Kotlin Multiplatform for the app (PL-17), so Flutter is not required. What was built is kept and committed (gr-flutter PR); #4 to #6 are dropped, not deferred.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
Kept as built: the gr-flutter skill (1.0.0), the flutter-architect agent, trigger queries, three task cases and tests/gr-flutter.test.sh (94 checks). Not done, by the owner decision of 2026-12-28: the with-and-without eval loop, compiling generated Dart with a Flutter SDK, and use on a real Flutter app. Reopen as a new task if a Flutter app comes up.
<!-- SECTION:FINAL_SUMMARY:END -->
