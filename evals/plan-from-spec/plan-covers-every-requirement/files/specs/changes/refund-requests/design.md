# refund-requests design

## Context
Customers submit, list and cancel refund requests for lines of a delivered order, and hear when
the money is sent. The refunds context owns requests; orders stay in the orders service, which
refunds reads by ID. The support refund email goes away.
Addresses: REQ-REF-004, REQ-REF-005, REQ-REF-006, REQ-REF-007, REQ-REF-008, REQ-REF-001, REQ-REF-003

## Options considered
- A refund request table in the refunds store, keyed by order ID: chosen, because refunds owns
  the request's life cycle and reads the order only to check refundable quantities.
- Refund fields on the order line: rejected, because it couples two contexts and loses the
  request history.

## Events between contexts
- RefundRequestChanged, published by refunds when a request is recorded or cancelled; orders
  uses it to compute the refundable quantity of each line (REQ-REF-001).

## Test strategy
- Service tests prove the status rules, the approval limit and the refundable quantity check.
- Contract tests and one journey prove submission, listing and cancelling.
- The notification (REQ-REF-009) waits on Q-4 and is designed once the channel is decided.
Addresses: REQ-REF-001, REQ-REF-004, REQ-REF-005, REQ-REF-006, REQ-REF-007, REQ-REF-008, REQ-REF-009

## Architecture ADDED

### ARC-REF-001 Refund request store
Each refund request keeps its order ID, customer ID, lines with quantities, the refund amount in
minor units with its currency, and its status: requested, awaiting-approval or cancelled.
Addresses: REQ-REF-004, REQ-REF-006, REQ-REF-007, REQ-REF-008

### ARC-REF-002 RefundRequestChanged event
Published by refunds when a request is recorded or cancelled, with the order ID, line IDs and
quantities; orders subtracts the quantities of requests that are not cancelled.
Addresses: REQ-REF-001
