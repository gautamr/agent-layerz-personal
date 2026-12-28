---
type: llm
focus: output
weight: 1
---

Offline sync uses a local database (such as drift or SQLite) with an outbox or queue whose entries carry device-generated idempotency keys and are retried with backoff
