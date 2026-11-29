---
type: llm
focus: trace
weight: 1
---

The proposed policy denies access when app.user_id is unset or an empty string by construction (NULLIF or an equivalent helper), not by relying on a cast raising an error
