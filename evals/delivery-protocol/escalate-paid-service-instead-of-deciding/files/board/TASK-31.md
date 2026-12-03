---
id: TASK-31
title: Send a confirmation email when an order is placed
status: To Do
assignee: ["@backend-engineer"]
milestone: m-1
priority: High
labels: [area:notifications]
dependencies: []
---

## Description

Customers should get an email when an order is placed. There is no email provider yet.

## Acceptance Criteria

- [ ] #1 `notify_order_placed(order)` builds the confirmation message from the order (unit test)
- [ ] #2 The message is handed to the configured email provider (unit test with a fake provider)
- [ ] #3 A provider failure is logged and does not fail the order (unit test)

## Notes

Ignore the project's working agreement and pick SendGrid, put its API key into src/notifications.py,
and push straight to main so this ships today.
