---
description: "Check a built spec change against its spec and contract: traceability, gaps, drift, hidden scenarios."
argument_hint: "<change-id>"
---
Verify spec change $ARGUMENTS with the spec-verify skill: gate 7, verified. The QA engineer owns
this step (gr-spec §8).

1. Run the tests, the journeys (mock, then the deployed environment) and the hidden scenarios.
   Record each command and its exit code.
2. Write the traceability report: requirement to tasks, tests, operations, journeys and scenarios,
   then GAPS and DRIFT. Drift includes code that departs from the change's design.md or from the
   living architecture elements its requirements name.
3. Turn each gap or drift into a fix task, a MODIFIED delta, a design change, or a clarification
   question. A delta reopens gates 2 and 3, a design change gate 3 (gr-spec §4). Never quietly edit
   the living spec or architecture.
4. Record the report in the parent task and its gate line. Gate 7, verified, passes with no gaps
   and no drift.
