---
description: "Build one task of an approved spec change, test first, from the change, its spec sections, the contract and its screens' intake only."
argument_hint: "<task-id>"
---
Build task $ARGUMENTS of an approved spec change: gate 5, build (gr-spec §5). The builder the
task names runs it (backend, frontend, platform or database engineer).

1. Follow /next-task's routine and the delivery-protocol skill. The task must be ready: the parent
   task's notes record gates 2 to 4 as passed (gr-spec §5), and no requirement it covers carries a
   clarification marker.
2. Brief the builder with only these: the task, its change folder, the spec sections and the
   contract operations its criteria cite, and for a client task the intake files and images of
   its screens. Never pass anything from `specs/scenarios/`.
3. Tests come first and each one names the requirement ID it proves. Build only what the
   requirements say. If the spec is wrong or silent, stop, propose a delta in the task notes and
   escalate; the delta reopens gate 2 (gr-spec §4). Never widen scope.
4. Verify every criterion, commit with the task ID, hand over to `In Review`, stop.
