---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags OrdersRepository as a global object (singleton) that creates its own HttpClient and settings instead of being injected, which blocks testing and account scoping
