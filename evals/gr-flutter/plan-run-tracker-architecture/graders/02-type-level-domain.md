---
type: llm
focus:
  source: file
  path: docs/architecture.md
weight: 1
---

The domain design uses dedicated types for identifiers and units (extension types or value types, not raw String or double) and a sealed hierarchy (or typestate) for run states so invalid transitions cannot be expressed
