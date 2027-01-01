---
description: "Build one task of an approved spec change, test first, from the change, its design, its spec sections and architecture elements, the contract and its screens' intake only."
argument_hint: "<task-id>"
---
Build task $ARGUMENTS of an approved spec change: gate 6, build (gr-spec §5). The builder the
task names runs it (backend, frontend, platform or database engineer).

1. Follow /next-task's routine and the delivery-protocol skill. The task must be ready: the parent
   task's notes record gates 2 to 5 as passed or, where gr-spec §5 allows, not applicable, each
   owner gate with the owner's link, and no requirement it covers carries a clarification marker.
   Gate 3 counts as not applicable only on the fast lane. Without gates 2 and 3, write no code.
2. Brief the builder with only these: the task, its change folder (deltas.md and design.md), the
   spec sections and the contract operations its criteria cite, the elements of each context's
   living `architecture.md` whose `Addresses:` lines name those requirements, and for a client
   task the intake files and images of its screens. Never pass anything from `specs/scenarios/`.
3. Tests come first and each one names the requirement ID it proves. Build only what the
   requirements and the design say. If the spec or the design is wrong or silent, stop, propose a
   change in the task notes and escalate: a delta reopens gates 2 and 3, a design change gate 3
   (gr-spec §4). Never widen scope.
4. Verify every criterion, commit with the task ID, hand over to `In Review`, stop.
