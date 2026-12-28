# Refunds capability spec
Purpose: lets customers of the shoe shop get money back for items of delivered orders.
Owns: refund requests. Does not own: orders and payments (checkout context).

## Requirements

### REQ-REF-001 Submit a refund request
When a customer submits a refund request for one or more lines of their delivered order, the system shall record the request with status requested.
- Contract: createRefundRequest.

Scenario: one line                              (REQ-REF-001)
  Given delivered order A-20931 of customer C-77 with line L1 "Trail shoes, size 42" quantity 1 at 89.90 EUR
  When customer C-77 submits a refund request for line L1, quantity 1
  Then a refund request with status requested and refund amount 89.90 EUR is recorded

### REQ-REF-002 Quantity above the refundable quantity
If a refund request asks for more than a line's refundable quantity, then the system shall reject it with a quantity-exceeds-refundable error.
- Contract: createRefundRequest.

Scenario: two pairs asked, one bought          (REQ-REF-002)
  Given delivered order A-20931 with line L1 of refundable quantity 1
  When customer C-77 submits a refund request for line L1, quantity 2
  Then the request is rejected with a quantity-exceeds-refundable error

### REQ-REF-003 A customer's refund requests
When a customer lists their refund requests, the system shall return them newest first, at most 20 per page.
- Contract: listRefundRequests.

Scenario: two requests                          (REQ-REF-003)
  Given customer C-77 with refund requests R-1 created 2026-12-01T08:00:00Z and R-2 created 2026-12-03T10:00:00Z
  When customer C-77 lists their refund requests
  Then the response holds R-2 then R-1

## Out of scope
- Exchanges, return labels, store credit.
