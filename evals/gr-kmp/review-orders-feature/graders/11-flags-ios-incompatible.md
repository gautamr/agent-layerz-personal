---
type: llm
focus: output
weight: 1
---

review.md flags String.format ("%.2f".format) in commonMain as unavailable on iOS (Kotlin/Native), so the iOS build fails, and recommends a common formatter
