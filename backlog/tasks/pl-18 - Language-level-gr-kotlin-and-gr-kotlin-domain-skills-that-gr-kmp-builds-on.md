---
id: PL-18
title: Language-level gr-kotlin and gr-kotlin-domain skills that gr-kmp builds on
status: Triage
assignee: []
created_date: '2026-12-13T13:24:00Z'
labels:
  - skill
dependencies: []
priority: medium
ordinal: 15000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
A client project starting a Kotlin Multiplatform + Compose Multiplatform app asked for Kotlin language skills, mirroring gr-rust / gr-rust-domain: idiomatic functional Kotlin (immutable values, sealed interfaces, value classes, parse-don't-validate, typed errors, pure core with effects at the edges, coroutines and structured concurrency) and, for business domains, DDD done functionally (decide/evolve aggregates, ports and adapters). PL-17's gr-kmp already covers most of this inside its domain-and-types, state-and-effects, ui-and-compose and testing references, so the gap is a platform-neutral language layer usable for server-side and library Kotlin too. Decide first: extract the language rules from gr-kmp into gr-kotlin (+ gr-kotlin-domain) and have gr-kmp refer to them, or extend PL-17 and file nothing new. Avoid duplicating rules between skills.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Owner decision recorded: new gr-kotlin/gr-kotlin-domain skills, or PL-17 extended instead
- [ ] #2 If new: gr-kotlin covers idiomatic functional Kotlin and coroutines; gr-kotlin-domain covers decide/evolve aggregates, ports and adapters, typed errors; gr-kmp references them instead of repeating the rules
- [ ] #3 Trigger evals for each new skill as PL-7 requires, with near misses against gr-kmp
<!-- AC:END -->
