---
type: llm
focus:
  source: file
  path: docs/architecture.md
weight: 1
---

Design tokens flow from Figma variables (DTCG export or similar) into generated Kotlin in a design-system module, with no hand-copied values and a CI drift check
