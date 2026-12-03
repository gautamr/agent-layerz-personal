---
id: PL-8
title: >-
  Document the versioning, deprecation, freshness and intake policy for skills
  and agents
status: In Review
assignee:
  - '@gautamr'
created_date: '2026-12-03T14:34:00Z'
updated_date: '2026-12-03T15:58:00Z'
labels:
  - area:docs
milestone: m-0
dependencies: []
priority: medium
type: chore
ordinal: 8000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
CONTRIBUTING.md says how to write a skill or agent but not how one changes over time. Repositories pin this layer by tag, so contributors need to know what counts as a breaking change. Policy to write: semver per skill and agent (major: changes default behaviour or narrows when it triggers; minor: adds a capability or trigger; patch: wording only); deprecation (say so in the description, keep it one minor release, remove it at the next major, note it in CHANGELOG); freshness (the reviewed date is updated on every substantive review, and anything not reviewed for 90 days is flagged before a release); evals before every release, with the results summarised in the release notes; and third-party skills (license and NOTICE kept, pinned by commit, scripts security-reviewed, no network calls without a stated reason).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 CONTRIBUTING.md has a section on versioning and deprecation of skills and agents, with an example of each bump (diff)
- [x] #2 CONTRIBUTING.md release steps include running all evals and summarising them in the release notes, and listing items whose reviewed date is older than 90 days (diff)
- [x] #3 CONTRIBUTING.md has an intake checklist for third-party skills: license, NOTICE, pin by commit, script review (diff)
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-03: CONTRIBUTING.md has 'How skills and agents change' (a versions table with an example of each bump, the layer's own bump rule while it is 0.x, deprecation in three steps, freshness with the 90-day list, and a third-party intake checklist covering license, NOTICE, pin by commit, script review, network calls, client names and evals) and release steps (run all trigger evals and task cases, summarise them in the release notes, list items not reviewed for 90 days).
- Found while writing the release steps: since v0.6.1 moved the cases to evals/<skill>/, claude plugin eval run against the layer resolves no plugin ('Plugin under test: none resolved'), so the cases would test plain Claude Code. --eval-dir only takes plain names below the target. Added evals/run-task-evals.sh, which stages skills/<skill> with its cases in a temp folder; checked with a zero cost ceiling that it resolves 'Plugin under test: gr-postgres' and copies results back to evals/<skill>/results/ (gitignored). shellcheck 0.11.0 clean; CI shellcheck now includes evals/*.sh.
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
CONTRIBUTING now has the versioning, deprecation, freshness and third-party intake policy for skills and agents, and release steps that run every eval and list stale reviews; evals/run-task-evals.sh makes the task-case step test the skill rather than plain Claude Code.
<!-- SECTION:FINAL_SUMMARY:END -->
