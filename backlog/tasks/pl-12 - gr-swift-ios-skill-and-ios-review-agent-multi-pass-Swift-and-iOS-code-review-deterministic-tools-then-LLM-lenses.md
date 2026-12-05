---
id: PL-12
title: >-
  gr-swift-ios skill and ios-review agent: multi-pass Swift and iOS code review
  (deterministic tools, then LLM lenses)
status: In Progress
assignee: []
created_date: '2026-12-05T18:30:00Z'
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
- [ ] #1 skills/gr-swift-ios with references, scripts and a sources file with access dates
- [ ] #2 ios-review agent and a /review-ios command that runs the passes; review-bash-guard allows only the skill's scripts
- [ ] #3 Tests for the scripts and the guard; trigger evals and at least one task case
- [ ] #4 Used through alz on a real iOS app, with the findings recorded
<!-- AC:END -->
