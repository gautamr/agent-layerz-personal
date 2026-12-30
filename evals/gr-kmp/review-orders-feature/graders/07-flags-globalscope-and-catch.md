---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags GlobalScope.launch and the empty catch in cancel(): the work is unowned and failures are swallowed, so the UI closes as if the cancel succeeded
