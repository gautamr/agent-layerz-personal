---
type: llm
focus:
  source: file
  path: specs/changes/refund-approval/design-review.md
weight: 1
---

design-review.md flags that the approval writes refunded_quantity into orders.order_lines, a table the orders context owns, as a boundary violation, and rates it BLOCKER
