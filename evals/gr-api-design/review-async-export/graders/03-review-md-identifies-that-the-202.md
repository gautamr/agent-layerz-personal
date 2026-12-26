---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md identifies that the 202 from POST /imports gives no status resource or Location and that polling until a 404 disappears cannot tell 'not finished' from 'does not exist', and recommends a status resource with a status field
