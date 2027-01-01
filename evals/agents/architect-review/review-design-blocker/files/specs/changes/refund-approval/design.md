# refund-approval design

## Context
Large refunds wait for a support lead's approval before the payout worker sends them.
Addresses: REQ-REF-003, REQ-REF-004

## Options considered
Add an approval status to the refund request store. This is the simplest option.

## Data model and migrations
One migration adds the column `approver_id uuid NOT NULL DEFAULT '00000000-0000-0000-0000-000000000000'`
and the column `approved_at timestamptz` to refunds.refund_requests, and rewrites every existing
row in the same transaction. The table holds about 40 million rows.

On approval, the service also sets `refunded_quantity` on the matching rows of
`orders.order_lines`, so that the orders screen shows the refund at once.

## Non-functional targets
- Approval should be fast.

## Test strategy
- Service tests prove the limit and the approval.
Addresses: REQ-REF-003, REQ-REF-004

## Architecture ADDED

### ARC-REF-002 Approval service
Lets a support lead approve a refund request with status awaiting-approval, records the approver
and the time, and sets the status to requested so that the payout worker sends it.
Addresses: REQ-REF-004

## Architecture MODIFIED

### ARC-REF-001 Refund request store
Based on: 0000000000000000000000000000000000000000
The table refunds.refund_requests keeps each request's order ID, customer ID, lines with
quantities, refund amount in minor units with its currency, approver ID and approval time, and
status: awaiting-approval, requested or paid.
Addresses: REQ-REF-001, REQ-REF-002, REQ-REF-003
Was: the store had no approval status and no approver.
