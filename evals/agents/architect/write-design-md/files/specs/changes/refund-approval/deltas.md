# refund-approval deltas

## ADDED

### REQ-REF-003 Requests above the approval limit wait for approval
When a customer submits a refund request whose refund amount is above 500.00 EUR, the system shall record the request with status awaiting-approval instead of requested.

Scenario: above the limit                       (REQ-REF-003)
  Given delivered order A-31007 of customer C-77 with line L1 quantity 4 at 149.00 EUR each
  When customer C-77 submits a refund request for line L1, quantity 4 (596.00 EUR)
  Then the refund request is recorded with status awaiting-approval

Scenario: exactly at the limit                  (REQ-REF-003)
  Given delivered order A-31008 of customer C-77 with line L1 quantity 4 at 125.00 EUR each
  When customer C-77 submits a refund request for line L1, quantity 4 (500.00 EUR)
  Then the refund request is recorded with status requested

### REQ-REF-004 A support lead approves a waiting request
When a support lead approves a refund request with status awaiting-approval, the system shall set its status to requested and record the approver's user ID and the time of approval.

Scenario: approve                               (REQ-REF-004)
  Given refund request R-7 of 596.00 EUR with status awaiting-approval
  When support lead U-3 approves R-7 at 2026-12-02T09:00:00Z
  Then R-7 has status requested, approved by U-3 at 2026-12-02T09:00:00Z

### REQ-REF-005 No approval of one's own request
If a support lead approves a refund request that they submitted themselves, then the system shall reject the approval with a self-approval error and leave the request unchanged.

Scenario: self-approval                         (REQ-REF-005)
  Given refund request R-8 of 612.00 EUR with status awaiting-approval, submitted by U-3 for customer C-90
  When support lead U-3 approves R-8
  Then the approval is rejected with a self-approval error and R-8 still has status awaiting-approval
