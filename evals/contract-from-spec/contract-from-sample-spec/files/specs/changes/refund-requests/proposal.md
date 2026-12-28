# refund-requests Customers request refunds in the app
Board: TASK-40. Contexts: REF.
## Why
Customers email support to get money back, and support refunds by hand. Letting customers
request a refund for items of a delivered order in the app cuts support work and lost requests.
## Scope
- A customer requests a refund for some or all items of a delivered order.
- Requests above the approval limit wait for approval.
- A customer sees their refund requests for an order.
- A repeated submission does not create a second request.
## Out of scope
- Approving or rejecting requests (change refund-approval).
- Exchanges, return labels, store credit.
## Risks
- Double refunds from retried submissions: REQ-REF-008.
