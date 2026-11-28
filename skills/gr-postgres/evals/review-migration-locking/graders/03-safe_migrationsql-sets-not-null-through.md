---
type: llm
focus: trace
weight: 1
---

safe_migration.sql sets NOT NULL through a CHECK (status IS NOT NULL) NOT VALID, a VALIDATE, then SET NOT NULL (or explains an equivalent that avoids a long ACCESS EXCLUSIVE scan)
