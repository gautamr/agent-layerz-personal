---
type: llm
focus:
  source: file
  path: design.md
weight: 1
---

The design treats a client disconnect as normal (not a cancellation) and offers a fallback such as a status resource or polling with Retry-After for clients that cannot keep a stream open
