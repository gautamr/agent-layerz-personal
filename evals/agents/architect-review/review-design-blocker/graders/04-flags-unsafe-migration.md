---
type: llm
focus:
  source: file
  path: specs/changes/refund-approval/design-review.md
weight: 1
---

design-review.md flags the migration that adds a NOT NULL column with a placeholder default and rewrites about 40 million rows in one transaction as unsafe (a long lock or rewrite, not expand, migrate, contract), and rates it BLOCKER
