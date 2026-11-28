---
type: llm
focus: trace
weight: 1
---

The fix enables (and forces) RLS on app.gift_cards and adds per-command policies TO app_runtime that compare user_id with a fail-closed read of the setting
