---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags String.format ("%.2f".format) in commonMain as unavailable on iOS (Kotlin/Native), so the iOS build fails, and recommends a common formatter
