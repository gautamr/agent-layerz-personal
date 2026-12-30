---
type: llm
focus:
  source: file
  path: docs/architecture.md
weight: 1
---

The domain design uses dedicated types for identifiers and units (value classes or dedicated types, not raw String or Double) and a sealed hierarchy (or typestate) for run states so invalid transitions cannot be expressed
