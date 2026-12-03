---
id: PL-8
title: >-
  Document the versioning, deprecation, freshness and intake policy for skills
  and agents
status: To Do
assignee: []
created_date: '2026-12-03T14:34:00Z'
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
- [ ] #1 CONTRIBUTING.md has a section on versioning and deprecation of skills and agents, with an example of each bump (diff)
- [ ] #2 CONTRIBUTING.md release steps include running all evals and summarising them in the release notes, and listing items whose reviewed date is older than 90 days (diff)
- [ ] #3 CONTRIBUTING.md has an intake checklist for third-party skills: license, NOTICE, pin by commit, script review (diff)
<!-- AC:END -->
