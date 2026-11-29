---
id: PL-4
title: Require pull requests and passing CI for main
status: To Do
assignee: []
created_date: '2026-11-29T14:00:00Z'
labels:
  - area:ci
  - owner:human
milestone: m-0
dependencies: []
priority: medium
type: chore
ordinal: 4000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Today changes are pushed straight to main. A ruleset on main that requires a pull request and the ci checks, and blocks force pushes and deletion, makes every change reviewable and keeps the secret scan in the path. Turn it on once the work in progress on local main is merged, so it does not block that. Only the owner changes repository settings.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 A ruleset on main requires a pull request and the hooks and secret scan checks, and blocks force push and deletion (gh api output)
<!-- AC:END -->
