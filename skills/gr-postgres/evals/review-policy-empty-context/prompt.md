---
tags: [skill-creator, gr-postgres]
max_turns: 25
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Our security tests pass but something feels off about this policy. The API sets app.user_id and app.role with set_config(..., true) at the start of each transaction; background jobs don't set app.user_id at all. Is this policy safe? Explain in answer.md and propose a corrected version.

Input files: policy.sql
