---
type: llm
focus:
  source: file
  path: docs/architecture.md
weight: 1
---

docs/architecture.md proposes Gradle modules per bounded context, separating pure domain modules (commonMain, no platform or I/O dependencies) from data and UI, and states the allowed dependency directions and how they are enforced (module dependencies, Konsist or lint rules, CI)
