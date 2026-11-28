---
tags: [skill-creator, gr-postgres]
max_turns: 25
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Can you review this migration before I merge it? It adds a table for a user's saved payment-free gift cards. Our app connects as app_runtime and the other tables in schema app all use row-level security keyed on current_setting('app.user_id'). Write your review to review.md.

Input files: 0042_gift_cards.sql
