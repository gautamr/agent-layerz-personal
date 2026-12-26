# refund-approval deltas

## ADDED

### REQ-REF-002 Approval queue
When a refund request gets the status awaiting-approval, the system shall add it to the support leads' approval queue, oldest first.

Scenario: request joins the queue               (REQ-REF-002)
  Given an empty approval queue
  When refund request R-7 of 596.00 EUR gets the status awaiting-approval at 2026-12-21T10:00:00Z
  Then the approval queue holds R-7

### REQ-REF-004 Requests above the approval limit wait
When a customer submits a refund request whose refund amount is above 250.00 EUR, the system shall record it with status awaiting-approval.

Scenario: above the limit                       (REQ-REF-004)
  Given delivered order A-31007 of customer C-77 with line L1 "Leather boots" quantity 2 at 149.00 EUR each
  When customer C-77 submits a refund request for line L1, quantity 2 (298.00 EUR)
  Then the refund request is recorded with status awaiting-approval

### REQ-REF-005 Approve a request
When a support lead approves a refund request that is awaiting approval, the system shall set its status to approved and send the refund to the original payment method.

Scenario: approve                               (REQ-REF-005)
  Given refund request R-7 of 298.00 EUR with status awaiting-approval
  When support lead SL-3 approves R-7
  Then R-7 has status approved and 298.00 EUR is sent to Visa ending 4821

### REQ-REF-006 Reject a request
The support lead shall be able to reject a refund request that is awaiting approval, giving a reason.

Scenario: reject                                (REQ-REF-006)
  Given refund request R-8 of 310.00 EUR with status awaiting-approval
  When support lead SL-3 rejects R-8 with the reason "Shoes worn outdoors"
  Then R-8 has status rejected with the reason "Shoes worn outdoors"

### REQ-REF-007 Approval queue response time
When a support lead opens the approval queue, the system shall respond quickly.

Scenario: open the queue                        (REQ-REF-007)
  Given an approval queue of 40 requests
  When support lead SL-3 opens the approval queue
  Then the queue is shown quickly

### REQ-REF-008 Daily approval limit per support lead
If an approval would take a support lead's approved total for the day above the limit of 500, then the system shall reject the approval with a daily-approval-limit-exceeded error.

Scenario: limit reached                         (REQ-REF-008)
  Given support lead SL-3 has approved 450 today
  When support lead SL-3 approves refund request R-9 of 120.00 EUR
  Then the approval is rejected with a daily-approval-limit-exceeded error

### REQ-REF-009 Status history
When a refund request's status changes, the system shall record the new status with the time in UTC and the role that changed it.

### REQ-REF-010 Rejection reason shown to the customer
When a support lead rejects a refund request, the system shall show the rejection reason to the customer on the request [NEEDS CLARIFICATION: should the customer see the support lead's wording, or a fixed text?].

Scenario: reason shown                          (REQ-REF-010)
  Given refund request R-8 of customer C-77 rejected with the reason "Shoes worn outdoors"
  When customer C-77 opens R-8
  Then R-8 shows the reason "Shoes worn outdoors"

### REQ-REF-011 Cancel a waiting request
While a refund request has status awaiting-approval, when its customer cancels it, the system shall set its status to cancelled.

Scenario: cancel while waiting                  (REQ-REF-011)
  Given refund request R-7 of customer C-77 with status awaiting-approval
  When customer C-77 cancels R-7
  Then R-7 has status cancelled

### REQ-REF-012 Only requested refunds can be cancelled
If a customer cancels a refund request whose status is not requested, then the system shall reject the cancellation with a request-not-cancellable error.

Scenario: cancel after approval                 (REQ-REF-012)
  Given refund request R-6 of customer C-77 with status approved
  When customer C-77 cancels R-6
  Then the cancellation is rejected with a request-not-cancellable error

### REQ-REF-013 Refund receipt by email
When the refund of a request is sent, the system shall email the customer a receipt with the refund amount and the payment method.

Scenario: receipt                               (REQ-REF-013)
  Given refund request R-7 of customer C-77 approved for 298.00 EUR
  When the refund of 298.00 EUR for R-7 is sent at 2026-12-21T11:00:00Z
  Then customer C-77 receives an email receipt for 298.00 EUR to Visa ending 4821

## MODIFIED

### REQ-REF-003 A customer's refund requests
When a customer lists their refund requests, the system shall return them newest first, at most 20 per page, each with its approval status.
- Contract: listRefundRequests.

Scenario: a waiting request                     (REQ-REF-003)
  Given customer C-77 with refund requests R-1 (status requested, created 2026-12-01T08:00:00Z) and R-7 (status awaiting-approval, created 2026-12-21T10:00:00Z)
  When customer C-77 lists their refund requests
  Then the response holds R-7 with status awaiting-approval, then R-1 with status requested

Was: the list did not show the approval status.
