---
type: llm
focus:
  source: file
  path: specs/changes/refund-approval/design.md
weight: 1
---

The design enforces REQ-REF-005 on the server, comparing the approver taken from the authenticated session (not from the request body) with the request's submitter, and says how that is tested
