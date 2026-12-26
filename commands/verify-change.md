---
description: "Check a built spec change against its spec and contract: traceability, gaps, drift, hidden scenarios."
argument_hint: "<change-id>"
---
Verify spec change $ARGUMENTS with the spec-verify skill. The QA engineer owns this step (gr-spec §8).

1. Run the tests, the journeys (mock, then the deployed environment) and the hidden scenarios.
   Record each command and its exit code.
2. Write the traceability report: requirement to tasks, tests, operations, journeys and scenarios,
   then GAPS and DRIFT.
3. Turn each gap or drift into a fix task, a MODIFIED delta, or a clarification question. Never
   quietly edit the living spec.
4. Record the report in the parent task and its gate line. Gate 6, verified, passes with no gaps
   and no drift.
