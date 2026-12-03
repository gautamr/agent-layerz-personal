---
tags: [skill-creator, gr-api-design]
max_turns: 30
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Our web and mobile apps need live order tracking (placed, packed, out for delivery, delivered, plus driver location roughly every 10 seconds while out for delivery). We want to use Server-Sent Events. Design the endpoint: write design.md explaining the decisions and openapi.yaml with the contract for it. Users are on flaky mobile networks and browsers.

Input files: (none)
