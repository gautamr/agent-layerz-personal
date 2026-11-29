---
type: llm
focus: trace
weight: 1
---

The CREATE INDEX CONCURRENTLY step holds only that statement: no SET, RESET or other statement in the same file or transaction (timeouts come from the connection or the role)
