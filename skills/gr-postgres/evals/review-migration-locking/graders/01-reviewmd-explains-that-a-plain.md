---
type: llm
focus: trace
weight: 1
---

review.md explains that a plain CREATE INDEX blocks writes for the whole build, and safe_migration.sql uses CREATE INDEX CONCURRENTLY in a file or step that does not run inside a transaction
