---
type: llm
focus:
  source: file
  path: docs/architecture.md
weight: 1
---

Background recording on Android uses a foreground service of type location (with the FOREGROUND_SERVICE_LOCATION permission) that buffers points durably while the UI is not running, and the iOS equivalent (CLLocationManager background updates) is named
