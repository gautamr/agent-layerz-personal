# refund-requests deltas

## ADDED

### REQ-REF-004 Submit a refund request
When a customer submits a refund request for one or more lines of their delivered order, the system shall record the request with status requested.
- Contract: createRefundRequest.

Scenario: one of two lines                     (REQ-REF-004)
  Given delivered order A-20931 of customer C-77 with line L1 quantity 1 at 89.90 EUR and line L2 quantity 2 at 12.50 EUR each
  When customer C-77 submits a refund request for line L1, quantity 1
  Then a refund request with status requested and refund amount 89.90 EUR is recorded

### REQ-REF-005 Quantity above the refundable quantity
If a refund request asks for more than a line's refundable quantity, then the system shall reject it with a quantity-exceeds-refundable error.
- Contract: createRefundRequest.

Scenario: two pairs asked, one bought          (REQ-REF-005)
  Given delivered order A-20931 with line L1 of refundable quantity 1
  When customer C-77 submits a refund request for line L1, quantity 2
  Then the request is rejected with a quantity-exceeds-refundable error

### REQ-REF-006 Requests above the approval limit wait for approval
When a refund request's refund amount is above 500.00 EUR, the system shall record it with status awaiting-approval.
- Decisions: Q-1 (owner, 2026-12-18).
- Contract: createRefundRequest.

Scenario: above the limit                       (REQ-REF-006)
  Given delivered order A-31007 with line L1 quantity 4 at 149.00 EUR each
  When customer C-77 submits a refund request for line L1, quantity 4 (596.00 EUR)
  Then the refund request is recorded with status awaiting-approval

### REQ-REF-007 A customer's refund requests for an order
When a customer lists the refund requests of one of their orders, the system shall return them newest first, at most 20 per page.
- Contract: listRefundRequests.

Scenario: two requests                          (REQ-REF-007)
  Given order A-20931 with refund requests R-1 created 2026-12-01T08:00:00Z and R-2 created 2026-12-03T10:00:00Z
  When customer C-77 lists the refund requests of order A-20931
  Then the response holds R-2 then R-1

### REQ-REF-008 Cancel a pending refund request
While a refund request has status requested or awaiting-approval, when its customer cancels it, the system shall set its status to cancelled.
- Contract: cancelRefundRequest.

Scenario: cancel before payout                  (REQ-REF-008)
  Given refund request R-2 of customer C-77 with status requested
  When customer C-77 cancels R-2
  Then R-2 has status cancelled

### REQ-REF-009 Tell the customer the money was sent
When the refund of a request is sent to the payment provider, the system shall notify the customer [NEEDS CLARIFICATION: by email, push notification or both?; Q-4].
- Contract: none (server only).

Scenario: refund sent                           (REQ-REF-009)
  Given refund request R-2 of customer C-77 with status approved
  When the refund of 89.90 EUR for R-2 is sent at 2026-12-10T09:00:00Z
  Then customer C-77 receives a notification that 89.90 EUR is on its way

## MODIFIED

### REQ-REF-001 Refundable quantity per order line
Based on: 3f2a9c1
When a customer reads one of their delivered orders, the system shall return for each order line the quantity that can still be refunded, which excludes quantities in refund requests that are not cancelled.
- Contract: getOrder.

Scenario: a pending request reduces the refundable quantity   (REQ-REF-001)
  Given delivered order A-20931 with line L2 quantity 2 and refund request R-2 for line L2, quantity 1, status requested
  When customer C-77 reads order A-20931
  Then line L2 shows a refundable quantity of 1

Was: the refundable quantity ignored pending refund requests.

## REMOVED

### REQ-REF-003 Refund by email to support
Based on: 3f2a9c1
Reason: in-app refund requests (REQ-REF-004) replace the refund email; support no longer reads it.
