---
type: llm
focus:
  source: file
  path: docs/architecture.md
weight: 1
---

Background recording uses a native Android foreground service of type location (with the FOREGROUND_SERVICE_LOCATION permission) written in Kotlin or a justified plugin, bridged to Dart through a typed interface such as Pigeon or JNIgen, buffering points durably on the native side while Dart is not running
