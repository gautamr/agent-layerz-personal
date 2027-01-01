# Refunds capability spec
Purpose: customers ask for their money back for lines of a delivered order, and the shop pays it
back through the payment provider.
Owns: refund requests and payouts. Does not own: orders and their lines (orders context).

## Requirements

### REQ-REF-001 Submit a refund request
When a customer submits a refund request for one or more lines of their delivered order, the system shall record the request with status requested.
- Contract: createRefundRequest.

Scenario: one line                              (REQ-REF-001)
  Given delivered order A-20931 of customer C-77 with line L1 quantity 1 at 89.90 EUR
  When customer C-77 submits a refund request for line L1, quantity 1
  Then a refund request with status requested and refund amount 89.90 EUR is recorded

### REQ-REF-002 Pay out a requested refund
When a refund request has had status requested for 10 minutes, the system shall send its refund amount to the payment provider and set its status to paid.
- Contract: none (server only).

Scenario: payout after 10 minutes               (REQ-REF-002)
  Given refund request R-1 of 89.90 EUR with status requested since 2026-12-01T08:00:00Z
  When the time is 2026-12-01T08:10:00Z
  Then 89.90 EUR is sent to the payment provider and R-1 has status paid
