---
id: PL-1
title: Make the layer a proper open-source project
status: In Progress
assignee:
  - '@gautamr'
created_date: '2026-11-29T14:00:00Z'
labels:
  - area:docs
  - area:ci
milestone: m-0
dependencies: []
priority: high
type: chore
ordinal: 1000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The repository is public with no README, licence, policies or CI. Add README, LICENSE (MIT, as agent-layerz), CONTRIBUTING, SECURITY, CODE_OF_CONDUCT, CHANGELOG, issue forms, a pull request template, CODEOWNERS, Dependabot for actions, .gitignore, CI (hook tests, shellcheck, a gitleaks scan of the whole history) and this board; set the repository's description, topics and private vulnerability reporting.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 The files exist and link to each other (diff)
- [ ] #2 CI passes on the pull request, including the secret scan of the whole history (run link)
- [ ] #3 The repository has a description, topics, a homepage and private vulnerability reporting on (gh api output in notes)
<!-- AC:END -->
