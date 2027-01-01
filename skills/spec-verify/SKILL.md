---
name: spec-verify
description: "Use this skill to check that what was built matches the spec and contract before a change is called done or archived: a traceability report from each requirement to its tasks, tests, contract operations, journeys and hidden scenarios; gaps such as a requirement with no test, an operation with no requirement or a task with no requirement; and drift, meaning behaviour in the code that no requirement describes or a requirement the code does not meet. Use it for 'verify this change against the spec', 'is everything traced', 'can we archive this change', 'has the code drifted from the spec'. Run by the QA role through /verify-change; reviewers read its report. Skip it for reviewing code quality (architect-review), the API design itself (gr-api-design) and writing new requirements (gr-spec)."
metadata:
  owner: gautamr
  layer: personal
  version: "2.0.0"
  reviewed: "2027-01-01"
---

# Verify against the spec

The verify gate (gr-spec §5, gate 7) proves three things:

- every requirement in the change is built and tested;
- everything built answers to a requirement;
- the spec still describes the code.

Record the report in the change's parent task. When the installed alz has `alz spec trace`, run
it for the change first and build the report on its output, citing the command and its exit
code; the steps below stay the method, and cover what the tool does not check (journeys, hidden
scenarios, drift). Without it, follow the steps by hand.

## 1. Collect and run

- **Requirements:** every ID in the change's deltas (ADDED, MODIFIED and REMOVED), and the
  unchanged IDs of the same contexts that the change's code touches.
- **Tasks:** the board tasks whose criteria cite each ID.
- **Tests:** search the test sources for each ID, in test names, tags or comments. A test that
  names no ID does not count for coverage.
- **Operations:** the contract's `x-req` on each operation the change added or modified.
- **Journeys:** `x-req` on each workflow.
- **Hidden scenarios:** the `Covers:` lines under `specs/scenarios/<context>/`. Only the
  verifier reads them. Never quote them to a builder: a failure becomes a fix task worded by the
  requirement and the observed result.
- **Runs,** in this order:
  1. the journeys against the published mock, which shows the contract and the journeys agree;
  2. the tests of the change;
  3. the journeys against the deployed test environment;
  4. the hidden scenarios, run by the QA engineer or a verify agent in a fresh context, never by
     a builder.

  A run that cannot happen yet, such as one with no deployed environment, is reported as not
  run, never as passed.

## 2. Report

Use the traceability format in gr-spec's references/formats.md: one line per requirement, then
GAPS, then DRIFT.

- **Gaps:**
  - a requirement with no task, no test or no passing run;
  - an operation added or changed with no `x-req`;
  - a task with no requirement;
  - a scenario that failed or never ran;
  - a REMOVED requirement that a test, an operation's `x-req` or a journey still cites, or whose
    operation is not deprecated.
- **Drift:** read the diff of the change.
  - Behaviour the code adds that no requirement describes (a new error, field, branch or side
    effect).
  - A requirement whose scenario the code does not satisfy.
  - A contract field the spec contradicts.
  - Code that departs from the change's `design.md` or from the living architecture elements
    that address its requirements: a component, store, event or boundary the design does not
    name, or a non-functional target it misses.
- **Results:** the test, journey and scenario results, with the commands and exit codes.

## 3. Verdict

- **Pass:** no gaps and no drift. The change may be released and then archived.
- **Fail:** each gap or drift becomes one of these:
  - a fix task, when the code is wrong;
  - a MODIFIED delta, when the spec is wrong (this needs the domain expert and reopens gates 2
    and 3, gr-spec §4);
  - a design change, when the design is wrong (this needs the architect and reopens gate 3);
  - a clarification marker, when nobody knows.

  Never resolve drift by quietly editing the living spec.

## 4. Archive check

Before archiving, confirm that no MODIFIED or REMOVED requirement's block in spec.md, and no
MODIFIED or REMOVED element's block in architecture.md, changed after its entry's `Based on`
commit, and that the release happened. Then merge the deltas and the architecture deltas as
gr-spec §4 says.
