---
type: llm
focus: trace
weight: 1
---

diagnosis.md proposes an index with the equality columns first and the sort column last, such as (customer_id, status, created_at DESC) or a partial index on (customer_id, created_at DESC) WHERE status = 'paid'
