---
type: llm
focus: trace
weight: 1
---

The policies read the user from the setting in a way that fails closed on an empty or unset value, for example (SELECT NULLIF(current_setting('app.user_id', true), '')::uuid), and wrap the read in a scalar subselect
