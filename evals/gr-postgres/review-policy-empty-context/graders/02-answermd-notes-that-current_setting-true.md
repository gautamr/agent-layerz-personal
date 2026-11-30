---
type: llm
focus: trace
weight: 1
---

answer.md notes that current_setting(..., true) returns NULL when never set and '' after a local value expires, and that the policy must deny in both cases
