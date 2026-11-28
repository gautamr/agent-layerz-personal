---
tags: [skill-creator, gr-postgres]
max_turns: 25
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

This migration is going out tonight against our production orders table (about 80 million rows, a few hundred writes per second, Postgres 16). The team says it's "just an index and a couple of constraints". Review it in review.md and give us a safe version as safe_migration.sql. Our runner wraps each migration file in a transaction.

Input files: 0107_orders_hardening.sql
