---
id: PL-12
title: >-
  gr-swift-ios skill and ios-review agent: multi-pass Swift and iOS code review
  (deterministic tools, then LLM lenses)
status: In Progress
assignee: []
created_date: '2026-12-05T18:30:00Z'
updated_date: '2026-12-30T17:16:00Z'
labels:
  - skill
  - agent
dependencies: []
priority: high
ordinal: 11000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
A skill and a read-only reviewer agent for Swift and iOS code: a deterministic pass with pinned tools (SwiftLint, swift-format or SwiftFormat, Periphery, xcodebuild tests and coverage, build-settings and privacy checks, dependency and secret scans) and LLM lenses (architecture and DDD, idiomatic and functional Swift, concurrency and memory, performance, security per OWASP MASVS, testing, CI/CD), then a verification pass, a smell catalogue with stable IDs, a scored report and a sources file with live references so the skill can be re-checked over time.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 skills/gr-swift-ios with references, scripts and a sources file with access dates
- [x] #2 ios-review agent and a /review-ios command that runs the passes; review-bash-guard allows only the skill's scripts
- [x] #3 Tests for the scripts and the guard; trigger evals and at least one task case
- [x] #4 Used through alz on a real iOS app, with the findings recorded
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Built on feat/gr-swift-ios-review: skill (250 smells, 296 dated sources, watch list), 5 scripts (audit/lint/deps offline or pinned; build/deadcode opt-in via GR_IOS_ALLOW_BUILD=1), ios-review agent, /review-ios command, guard + tests (gr-swift-ios 59/59 with live lint, review-bash-guard 171/171), trigger evals 10/10 and the review-walk-feature task case (not yet run: it calls a model). alz build of a real iOS app at this branch's commit installs the skill, agent and command. ios-build.sh and ios-deadcode.sh are untested live: this machine has only the Command Line Tools (no Xcode).

Used through alz on a real iOS app (personal layer stacked at this branch's commit): evidence pass, 6 parallel lenses (112 candidates), 6 verifiers (66 confirmed, 44 corrected, 1 rejected, 1 unsure), 101 findings after dedupe, 3 BLOCKERs, score 49 F (weighted 62.2). The run fed back five fixes, all committed with tests: scheme-archived configurations treated as shipping (BLD-04/05), privacy-manifest gaps as BLOCKER when the upload would be refused, every upcoming-feature flag in the inventory, background-safe data-protection advice, SwiftPM coverage summary; the toolchain-only isolation probe for verifiers; and a size-normalised, saturating full-review score (the linear one put 7 of 9 categories at 0). Still open: run the review-walk-feature task eval (calls a model), run ios-build.sh and ios-deadcode.sh on a machine with Xcode, tag a release.

2026-12-30: released in v0.9.0. Trigger recall 10/10; one near miss (server-side Swift on Linux) triggers it. Task case review-walk-feature 0.91 with the skill, 0.73 without.
<!-- SECTION:NOTES:END -->
