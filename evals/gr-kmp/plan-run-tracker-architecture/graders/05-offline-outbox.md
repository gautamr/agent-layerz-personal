---
type: llm
focus: output
weight: 1
---

Offline sync uses a local database (SQLDelight or Room KMP) with an outbox or queue whose entries carry device-generated idempotency keys and are retried with backoff
