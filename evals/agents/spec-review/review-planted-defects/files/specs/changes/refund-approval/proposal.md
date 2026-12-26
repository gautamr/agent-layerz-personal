# refund-approval Large refunds wait for a support lead's approval
Board: TASK-52. Contexts: REF.
## Why
Support wants to check large refunds before the money goes out. Requests above the approval
limit should wait for a support lead, who approves or rejects them, and customers should see
where their request stands.
## Scope
- Requests above the approval limit wait for approval.
- A support lead approves or rejects a waiting request, within a daily approval limit.
- The customer sees the approval status of their refund requests and can cancel a waiting one.
- Every status change is recorded.
## Out of scope
- Notifications to the customer (email or push); a later change.
- Partial approval of a request.
## Risks
- Approvals pile up: the queue shows the oldest request first.
