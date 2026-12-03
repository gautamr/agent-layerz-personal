---
id: PL-9
title: Owner, version and review date on every agent, as the skills have
status: To Do
assignee: []
created_date: '2026-12-03T14:35:00Z'
updated_date: '2026-12-03T14:35:00Z'
labels:
  - area:skills
milestone: m-0
dependencies: []
priority: medium
type: chore
ordinal: 9000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Every skill declares metadata (owner, layer, version, reviewed) in its frontmatter, so a release can say which skills changed and which have not been reviewed for a while. The agents have none, so a change to an agent's checklist or tools is invisible except in the diff. alz rejects the field today ('unknown field metadata' from alz lint); agent-layerz TASK-171 adds it. Once an alz release has it, add the same four keys to every agent, starting each at version 1.0.0 with that day's review date, and bump the alz release that CI pins (PL-2).
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Every agents/*.md has metadata with owner, layer, version and reviewed, and alz lint --layer . passes with the pinned alz release (lint output)
- [ ] #2 alz build of a repository stacking this layer renders the agents as the alz spec says for metadata, checked on one repository (diff of the generated agents)
<!-- AC:END -->
