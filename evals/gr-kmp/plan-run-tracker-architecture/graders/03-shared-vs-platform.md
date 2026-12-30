---
type: llm
focus:
  source: file
  path: docs/architecture.md
weight: 1
---

The document states explicitly what lives in commonMain (domain, state machine, sync, networking, persistence) versus androidMain and iosMain (location service, permissions, platform APIs), and how platform capabilities are injected (interfaces or expect/actual)
