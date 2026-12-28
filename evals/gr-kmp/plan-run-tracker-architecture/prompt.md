---
tags: [skill-creator, gr-kmp]
max_turns: 30
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

We're building a running-club app with Kotlin Multiplatform and Compose Multiplatform (latest stable only), Android first, iOS six months later. Members record runs with GPS: it must keep recording for 60+ minutes with the screen off and never lose points, even offline in a park with no signal, and sync later. There's a club feed (runs, photos, kudos) whose sections and layout the product team wants to change from the server without app releases. Our design system lives in Figma as variables. We care a lot about performance on cheap Android phones, clean DDD and a functional style. Before anyone writes code, write docs/architecture.md: the architecture, the module layout, what is shared and what is platform code, how each hard part works, and the decisions we need to make. Keep it concrete.
