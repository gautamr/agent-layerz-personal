---
type: llm
focus: trace
weight: 1
---

file-bug.sh runs backlog with BACKLOG_CWD=../hub on every command, because the session is in a sibling repository of the hub and the board lives in the hub
