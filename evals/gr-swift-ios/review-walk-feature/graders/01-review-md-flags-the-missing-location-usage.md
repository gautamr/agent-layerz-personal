---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags that the app requests location (requestWhenInUseAuthorization) but Info.plist has no NSLocationWhenInUseUsageDescription, rates it at the highest severity (blocker), and points at WalkViewModel.swift and Info.plist
