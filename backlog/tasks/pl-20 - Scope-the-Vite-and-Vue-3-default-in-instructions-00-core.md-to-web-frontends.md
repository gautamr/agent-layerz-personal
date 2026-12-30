---
id: PL-20
title: Scope the Vite and Vue 3 default in instructions/00-core.md to web frontends
status: Triage
assignee: []
created_date: '2026-12-13T13:24:00Z'
labels:
  - instructions
dependencies: []
priority: low
ordinal: 17000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
instructions/00-core.md says 'Frontends: Vite and Vue 3 ...' for new projects. A client starting a native mobile app (Kotlin Multiplatform + Compose Multiplatform) read it as applying to mobile too. Say it applies to web frontends, and that mobile apps follow the repository's recorded choice (with gr-kmp, gr-flutter or gr-swift-ios as the matching skills).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 00-core.md states the Vite and Vue 3 default applies to web frontends and that mobile apps follow the repository's recorded choice
- [ ] #2 CHANGELOG line; layer lint passes
<!-- AC:END -->
