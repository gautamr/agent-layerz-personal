# approval-limit
Covers: REQ-REF-003, REQ-REF-004
Runs against: the staging environment with the payment provider's sandbox
## Steps
1. Customer C-501 submits a refund request for 500.01 EUR.
2. Wait 15 minutes.
## Expected
- No payout is sent, and the request has status awaiting-approval.
## Judge
Passes when the sandbox shows no payout for the request.
