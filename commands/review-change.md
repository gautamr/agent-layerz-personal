---
description: "Run the independent reviews for a finished task or spec change and prepare the pull request summary."
argument_hint: "<task-id | change-id>"
---
Review $ARGUMENTS.

1. Confirm the full check, the end-to-end tests and the journeys pass. If not, send the failing
   task back to `In Progress` with a comment.
2. Run the reviewers in fresh contexts, giving each the criteria, the change's deltas and design,
   the spec sections they cite, and the diff:
   - architect-review, always;
   - domain-review, when business rules changed;
   - api-review, when the contract changed;
   - design-review, when UI changed (with screenshots);
   - security-reviewer, when auth, tokens, payments, personal data, uploads, webhooks,
     dependencies, MCP servers or plugins changed.

   For a spec change, the reviewers also read the verify report from `/verify-change`, and the
   review waits for it.
3. Write the findings in the parent task's notes. BLOCKERs go back to their owners. SHOULD and
   NOTE become follow-up tasks.
4. With no BLOCKERs left, write the pull request summary: what changed, the requirement IDs
   covered, how it was verified, the findings and their status, and screenshots. Then move the
   tasks to `Done`.
5. Ask each agent that worked on it to record its lessons in its memory.
