# refund-requests deltas

## ADDED

### REQ-REF-004 Submit a refund request
When a customer submits a refund request for one or more lines of their delivered order, the system shall record the request with status requested and the refund amount of the chosen quantities.
- Stories: ST-14. Decisions: D-4.
- Contract:

Scenario: refund one of two lines               (REQ-REF-004)
  Given delivered order A-20931 of customer C-77 with line L1 "Trail shoes, size 42" quantity 1 at 89.90 EUR and line L2 "Running socks (3 pack)" quantity 2 at 12.50 EUR each
  When customer C-77 submits a refund request for line L1, quantity 1, reason "does-not-fit"
  Then a refund request with status requested and refund amount 89.90 EUR is recorded for order A-20931

### REQ-REF-005 Quantity above the refundable quantity
If a refund request asks for more than a line's refundable quantity, then the system shall reject the request with a quantity-exceeds-refundable error.
- Contract:

Scenario: two pairs asked, one bought          (REQ-REF-005)
  Given delivered order A-20931 with line L1 of refundable quantity 1
  When customer C-77 submits a refund request for line L1, quantity 2
  Then the request is rejected with a quantity-exceeds-refundable error and no refund request is recorded

### REQ-REF-006 Requests above the approval limit wait for approval
When a refund request's refund amount is above 500.00 EUR, the system shall record the request with status awaiting-approval instead of requested.
- Decisions: Q-1 answered by the owner, 2026-12-18.
- Contract:

Scenario: above the limit                       (REQ-REF-006)
  Given delivered order A-31007 of customer C-77 with line L1 "Leather boots" quantity 4 at 149.00 EUR each
  When customer C-77 submits a refund request for line L1, quantity 4 (596.00 EUR)
  Then the refund request is recorded with status awaiting-approval

Scenario: exactly at the limit                  (REQ-REF-006)
  Given delivered order A-31008 with line L1 quantity 4 at 125.00 EUR each
  When customer C-77 submits a refund request for line L1, quantity 4 (500.00 EUR)
  Then the refund request is recorded with status requested

### REQ-REF-007 A customer's refund requests for an order
When a customer lists the refund requests of one of their orders, the system shall return them newest first, at most 20 per page.
- Contract:

Scenario: two requests                          (REQ-REF-007)
  Given order A-20931 of customer C-77 with refund requests R-1 created 2026-12-01T08:00:00Z and R-2 created 2026-12-03T10:00:00Z
  When customer C-77 lists the refund requests of order A-20931
  Then the response holds R-2 then R-1

Scenario: no requests                           (REQ-REF-007)
  Given order A-20931 of customer C-77 with no refund requests
  When customer C-77 lists the refund requests of order A-20931
  Then the response holds an empty list

### REQ-REF-008 A repeated submission creates no second request
If a customer repeats a refund request submission with the same idempotency key within 24 hours, then the system shall return the request recorded by the first submission without recording another.
- Contract:

Scenario: retry after a timeout                 (REQ-REF-008)
  Given customer C-77 submitted a refund request for order A-20931 with idempotency key 7d4e2c1a-0b7f-4f8e-9a1c-2f6b3e5d8a90 at 2026-12-05T09:00:00Z, recorded as R-3
  When customer C-77 submits the same request with the same key at 2026-12-05T09:00:20Z
  Then the response returns R-3 and order A-20931 still has one refund request
