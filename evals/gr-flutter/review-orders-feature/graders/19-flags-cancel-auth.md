---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags that the cancel request sends no Authorization header (or does not check the response status), so cancellation can silently fail or be unauthenticated
