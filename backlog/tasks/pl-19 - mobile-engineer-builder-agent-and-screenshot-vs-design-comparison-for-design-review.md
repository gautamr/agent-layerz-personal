---
id: PL-19
title: >-
  mobile-engineer builder agent and screenshot-vs-design comparison for
  design-review
status: Triage
assignee: []
created_date: '2026-12-13T13:24:00Z'
labels:
  - agent
  - skill
dependencies: []
priority: medium
ordinal: 16000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
kmp-architect (PL-17) plans and builds the foundation; projects also need a builder role that implements planned mobile tasks test first, like frontend-engineer does for the web: Gradle tasks, Android SDK and emulator/device commands, screenshot testing, and store-compliance basics (account deletion, privacy declarations, permission rationale). Separately, design-review needs a capability to compare screenshot-test images with exported design frames at a stated tolerance, so design fidelity is checked with evidence rather than by eye.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Agent mobile-engineer: implements planned mobile tasks test first with gr-kmp (and gr-flutter where a project uses it), own path line, never edits contracts, tokens or decision records
- [ ] #2 Its checklist covers Gradle and device commands, screenshot tests, and store-compliance basics (account deletion, privacy declarations, permissions)
- [ ] #3 design-review gains a script or method that compares screenshot-test images with exported design frames at a stated tolerance and reports per-frame differences
- [ ] #4 Tests for any script; the agent's tools and paths reviewed against the role path guard
<!-- AC:END -->
