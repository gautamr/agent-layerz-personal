# refund-requests design

## Context
Customers submit refund requests for lines of a delivered order, and see them per order. The
refunds context owns requests; orders stay in the orders service, which refunds reads by ID.
Addresses: REQ-REF-004, REQ-REF-005, REQ-REF-006, REQ-REF-007, REQ-REF-008

## Options considered
- A refund request table in the refunds store, keyed by order ID: chosen, because refunds owns
  the request's life cycle and reads the order only to check refundable quantities.
- Refund fields on the order line: rejected, because it couples two contexts and loses the
  request history.

## Non-functional targets
- Submitting a request answers within 300 ms at the 95th percentile.
- A repeated submission with the same idempotency key within 24 hours records nothing new.

## Test strategy
- Service tests prove the status rules and the refundable quantity check.
- Contract tests and one journey prove submission, listing and idempotent retry.
Addresses: REQ-REF-004, REQ-REF-005, REQ-REF-006, REQ-REF-007, REQ-REF-008

## Architecture ADDED

### ARC-REF-001 Refund request store
Each refund request keeps its order ID, customer ID, lines with quantities, the refund amount in
minor units with its currency, its status and the idempotency key of its first submission, kept
for 24 hours.
Addresses: REQ-REF-004, REQ-REF-006, REQ-REF-007, REQ-REF-008
