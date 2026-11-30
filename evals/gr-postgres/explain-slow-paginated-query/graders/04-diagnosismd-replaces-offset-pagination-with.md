---
type: llm
focus: trace
weight: 1
---

diagnosis.md replaces OFFSET pagination with keyset pagination using a unique sort key, such as (created_at, id) with a row-value comparison
