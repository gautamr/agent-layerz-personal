---
description: "Propose a spec change for a board parent task: proposal, deltas, spec review, contract and plan, through the owner gates."
argument_hint: "<change-id> <parent task ID>"
---
Propose spec change $ARGUMENTS. Follow the gr-spec skill and the project's spec profile.

1. Create `specs/changes/<change-id>/` and link it to the parent task both ways.
2. Have the domain expert write proposal.md and deltas.md from the intake files, the capability
   specs and the owner's answers. Every gap becomes a `[NEEDS CLARIFICATION]` marker and an owner
   question; never a guess.
3. Have spec-review check the change in a fresh context. Resolve its BLOCKERs, then ask the owner
   to approve: gate 2, spec ready.
4. Have the architect write design.md if the change needs one.
5. Have the API architect write the contract change with contract-from-spec. api-review checks it
   in a fresh context, and the mock and draft docs are published: gate 3, contract ready.
6. Have the QA engineer write the hidden scenarios and the journeys.
7. Have the engineering manager plan it with plan-from-spec, then ask the owner to approve the
   plan and the coverage list: gate 4, plan ready.
8. Report: the change, the gates passed with their evidence, open questions, ready tasks.
