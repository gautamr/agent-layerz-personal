---
tags: [skill-creator, gr-postgres]
max_turns: 25
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Our "recent orders" page got slow as the table grew (around 30 million rows). Here is the query and its EXPLAIN (ANALYZE, BUFFERS) from production, page 500. What's wrong and what should we change? Answer in diagnosis.md.

Input files: query.sql, plan.txt
