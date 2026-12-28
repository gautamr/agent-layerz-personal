# refund-requests Customers request refunds in the app
Board: TASK-40. Contexts: REF.
## Why
Customers email support to get money back, and support refunds by hand. In-app refund requests
cut support work and lost requests, and replace the refund email.
## Scope
- A customer requests a refund for some or all items of a delivered order.
- Requests above 500.00 EUR wait for approval.
- A customer sees and can cancel their refund requests.
- The customer hears when the money is sent.
- The refund email to support goes away.
## Out of scope
- Approving or rejecting requests (change refund-approval, milestone M4).
- Exchanges, return labels, store credit.
## Risks
- Double refunds from retried submissions: REQ-REF-004 uses an idempotency key.
