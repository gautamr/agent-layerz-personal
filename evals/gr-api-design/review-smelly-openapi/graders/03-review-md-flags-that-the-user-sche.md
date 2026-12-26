---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags that the User schema used as the request body for create and update lets clients write server-owned or privileged fields such as id, role or balance (mass assignment / property-level authorisation), and recommends separate input and output schemas or readOnly
