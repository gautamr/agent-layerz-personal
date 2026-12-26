---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md identifies that retrying POST /exports on timeout creates duplicate exports and recommends an Idempotency-Key header (or a client-chosen ID) for the create request
