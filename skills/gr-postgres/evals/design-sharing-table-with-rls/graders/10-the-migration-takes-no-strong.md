---
type: llm
focus: trace
weight: 1
---

The migration takes no strong lock on an existing table (for example it does not add a constraint or plain index to app.pets inside the migration), or design.md names the lock and how to avoid it
