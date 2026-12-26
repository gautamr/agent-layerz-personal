---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags PUT /users/{id} as a partial update under PUT (only sent fields change) and recommends PATCH with a declared patch format or a full replacement
