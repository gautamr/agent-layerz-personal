---
tags: [skill-creator, gr-flutter]
max_turns: 40
timeout_seconds: 1500
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

Our designer exported the Figma variables as DTCG JSON into tokens/ (core.json, plus light.json and dark.json for the two modes). We're starting the Flutter Android app on the latest Flutter. Set up packages/design_system from these tokens: the token code, light and dark themes, one primary button component that uses them, its tests, and whatever CI check stops people from hand-editing colours later. No Flutter SDK on this machine, so just write the files and tell me what to run.

Input files: pubspec.yaml, tokens/core.json, tokens/light.json, tokens/dark.json
