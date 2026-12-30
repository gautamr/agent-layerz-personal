---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md identifies that the checked continuation in currentLocation can be resumed more than once (didUpdateLocations fires repeatedly, and both the update and failure paths resume it without clearing it), which crashes, and gives a fix that resumes exactly once
