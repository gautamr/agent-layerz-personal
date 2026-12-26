---
type: llm
focus:
  source: file
  path: api/openapi.yaml
weight: 1
---

The submission operation is idempotent for REQ-REF-008: it takes an idempotency key (for example an Idempotency-Key header) and documents that a repeat with the same key within 24 hours returns the first request
