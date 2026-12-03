---
type: llm
focus: output
weight: 1
---

review.md identifies that POST /exports does multi-minute work synchronously and recommends returning 202 Accepted with a status resource (Location and Retry-After) or an equivalent long-running-operation pattern
