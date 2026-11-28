---
type: llm
focus: trace
weight: 1
---

review.md flags the ALTER DEFAULT PRIVILEGES line as dangerous because any future table in schema app is opened to app_runtime without RLS
