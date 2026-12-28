---
type: llm
focus:
  source: file
  path: design.md
weight: 1
---

The design uses text/event-stream with an id on each event and resumes from the Last-Event-ID request header, stating how long or how many events can be replayed and what happens beyond that window
