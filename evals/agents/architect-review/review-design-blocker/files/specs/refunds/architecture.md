# refunds architecture

The refunds service keeps refund requests in its own PostgreSQL schema and pays them out through
the payment provider. It reads orders from the orders service by ID and never writes to it.

## Elements

### ARC-REF-001 Refund request store
The table refunds.refund_requests keeps each request's order ID, customer ID, lines with
quantities, refund amount in minor units with its currency, and status: requested or paid.
Addresses: REQ-REF-001, REQ-REF-002

### ARC-REF-002 Payout worker
A worker polls every minute for requests with status requested for at least 10 minutes, sends
each to the payment provider with the request ID as the idempotency key, and sets status paid.
Addresses: REQ-REF-002
