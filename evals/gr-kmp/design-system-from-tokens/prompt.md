---
tags: [skill-creator, gr-kmp]
max_turns: 40
timeout_seconds: 1500
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Our designer exported the Figma variables as DTCG JSON into tokens/ (core.json, plus light.json and dark.json for the two modes). We're building the app with Kotlin Multiplatform and Compose Multiplatform, latest versions, Android first and iOS later. Set up a :designsystem module from these tokens: the token code, light and dark themes, one primary button component that uses them, its tests, and whatever CI check stops people from hand-editing colours later. There's no JDK or Gradle run on this machine, so just write the files and tell me what to run.

Input files: settings.gradle.kts, tokens/core.json, tokens/light.json, tokens/dark.json
