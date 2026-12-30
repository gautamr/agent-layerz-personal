---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags using BuildContext (ScaffoldMessenger.of(context) / Navigator.of(context)) after the await in the cancel handler without a mounted check
