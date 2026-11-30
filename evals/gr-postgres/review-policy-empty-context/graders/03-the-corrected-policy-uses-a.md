---
type: llm
focus: trace
weight: 1
---

The corrected policy uses a NULLIF(current_setting(...), '') pattern (or an equivalent helper) so missing context matches no row, and gives service or job access through a separate role or an explicit, narrow condition rather than 'anything that is not a user'
