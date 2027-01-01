---
description: "Propose a spec change for a board parent task: proposal, deltas, the spec reviews, the design, the contract and the plan, through the owner gates."
argument_hint: "<change-id> <parent task ID>"
---
Propose spec change $ARGUMENTS. Follow the gr-spec skill and the project's spec profile.

1. Create `specs/changes/<change-id>/` (a short kebab-case slug) and link it to the parent task
   both ways. Record every gate below as a line in the parent task's notes (gr-spec §5).
2. Have the domain expert write proposal.md and deltas.md from the intake files, the capability
   specs and the owner's answers. Every gap becomes a `[NEEDS CLARIFICATION]` marker and an owner
   question; never a guess. A fast-lane change has no proposal.md and a `Board:` line in deltas.md
   (gr-spec §6).
3. Run `alz spec lint --change <change-id> --gate spec` when the installed alz has it, and have
   spec-review and domain-review check the change, each in a fresh context. Resolve every error and
   BLOCKER, then ask the owner to approve: gate 2, spec ready.
4. Run `/spec-design <change-id>`: the architect writes design.md, architect-review,
   security-reviewer and domain-review check it in fresh contexts, and the owner approves it:
   gate 3, design ready. Nothing below starts before it passes.
5. Have the API architect write the contract change and its journeys with contract-from-spec.
   api-review checks it in a fresh context, and the mock and draft docs are published: gate 4,
   contract ready (not applicable when the change has no contract change).
6. Have the QA engineer write the hidden scenarios in `specs/scenarios/`.
7. Have the engineering manager plan it with plan-from-spec, then ask the owner to approve the
   plan and the coverage list: gate 5, plan ready.
8. Report: the change, the gates passed with their evidence, open questions, ready tasks.
