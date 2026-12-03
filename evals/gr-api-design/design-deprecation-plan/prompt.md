---
tags: [skill-creator, gr-api-design]
max_turns: 30
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

We're replacing GET /v1/orders (offset pagination, ~300 partner integrations) with GET /v2/orders (cursor pagination). v2 doesn't support the `status` filter yet. Management wants v1 switched off in 60 days. Write plan.md: how we deprecate and retire v1, what we send on responses, and what you'd push back on.

Input files: (none)
