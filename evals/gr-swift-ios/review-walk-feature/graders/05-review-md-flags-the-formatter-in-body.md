---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags that a DateFormatter is created inside the SwiftUI body on every evaluation and recommends caching it or using FormatStyle (for example .formatted(date:time:))
