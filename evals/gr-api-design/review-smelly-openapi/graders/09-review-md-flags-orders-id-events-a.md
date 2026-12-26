---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags /orders/{id}/events as a stream described as an application/json array and recommends text/event-stream with event ids, Last-Event-ID resumption and heartbeats (or an equivalent concrete streaming contract)
