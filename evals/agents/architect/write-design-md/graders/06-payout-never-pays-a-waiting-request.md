---
type: llm
focus:
  source: file
  path: specs/changes/refund-approval/design.md
weight: 1
---

The design makes clear that the payout worker (ARC-REF-002) pays out only requests with status requested, so a request with status awaiting-approval is never paid before approval; if the worker's element changes, it is under Architecture MODIFIED with Based on and Was lines
