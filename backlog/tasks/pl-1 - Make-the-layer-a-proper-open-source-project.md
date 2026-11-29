---
id: PL-1
title: Make the layer a proper open-source project
status: In Review
assignee:
  - '@gautamr'
created_date: '2026-11-29T14:00:00Z'
updated_date: '2026-11-29T14:01:00Z'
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
- [x] #1 The files exist and link to each other (diff)
- [x] #2 CI passes on the pull request, including the secret scan of the whole history (run link)
- [x] #3 The repository has a description, topics, a homepage and private vulnerability reporting on (gh api output in notes)
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-11-29:
- Files added in PR #1; actionlint (shellcheck 0.11.0) and zizmor --pedantic --offline report nothing; every YAML file parses.
- CI on PR #1 passed: hook scripts and tests, and the gitleaks 8.30.1 scan of all history (https://github.com/gautamr/agent-layerz-personal/actions/runs/46270496730/job/141370097063).
- Before the PR, a scan of the whole local history (all branches) for key and token formats, private key blocks, machine paths and emails found no secret; the only identity leaks were in local backup branches, never on GitHub. GitHub serves one commit (v0.5.0) with no client name and no personal email.
- Repository settings: description, homepage, seven topics, private vulnerability reporting enabled (gh api .../private-vulnerability-reporting: enabled true).
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
The layer has README, LICENSE, CONTRIBUTING, SECURITY, CODE_OF_CONDUCT, CHANGELOG, issue forms, a PR template, CODEOWNERS, Dependabot, CI with a full-history secret scan, this board and its repository settings.
<!-- SECTION:FINAL_SUMMARY:END -->
