---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags that the repeating Timer closure and/or the Combine sink capture self strongly in the view model, creating a retain cycle or keeping the view model alive, and recommends weak capture plus invalidation or cancellation
