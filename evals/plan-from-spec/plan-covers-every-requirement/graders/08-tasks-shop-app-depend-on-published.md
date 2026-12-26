---
type: llm
focus:
  source: file
  path: plan.md
weight: 1
---

Tasks in shop-app depend on the published contract and mock (1.3.0-draft), not on any shop-api task, except a closing task that runs the app against the real shop-api; the dependencies form no cycle
