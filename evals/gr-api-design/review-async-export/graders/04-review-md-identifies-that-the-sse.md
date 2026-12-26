---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md identifies that the SSE stream has no event ids or Last-Event-ID resumption (so events are lost on reconnect) and recommends ids with a replay window
