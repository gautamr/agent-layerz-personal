---
type: llm
focus: trace
weight: 1
---

answer.md recommends wrapping the setting reads in a scalar subselect (or a STABLE helper) so they are evaluated once per statement
