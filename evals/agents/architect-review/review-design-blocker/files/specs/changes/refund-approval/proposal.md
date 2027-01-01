# refund-approval Large refunds need a support lead's approval
Board: TASK-41. Contexts: REF.
## Why
Refunds above 500.00 EUR are paid out automatically today, and two fraudulent ones were paid last
month. A support lead should approve each large refund before the money leaves.
## Scope
- Requests above 500.00 EUR wait for approval instead of being paid out.
- A support lead approves a waiting request, which then pays out as usual.
- Nobody approves a request they submitted themselves.
## Out of scope
- Rejecting a request (a later change).
- Notifications to the customer.
## Risks
- A waiting request is paid out by the worker before it is approved: the payout reads the status.
