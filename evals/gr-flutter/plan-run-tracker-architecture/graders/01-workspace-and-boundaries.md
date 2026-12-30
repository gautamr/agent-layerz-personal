---
type: llm
focus:
  source: file
  path: docs/architecture.md
weight: 1
---

docs/architecture.md proposes a pub workspace (or equivalent multi-package layout) with packages per bounded context, separating pure domain packages from data and UI, and states the allowed dependency directions and how they are enforced (package dependencies, lint or analyzer rules, CI)
