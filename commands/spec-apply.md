---
description: "Build one task of an approved spec change, test first, from the change, its spec sections and the contract only."
argument_hint: "<task-id>"
---
Build task $ARGUMENTS of an approved spec change.

1. Follow /next-task's routine and the delivery-protocol skill. The task must be ready: its change
   has passed gates 2 to 4, and no requirement it covers carries a clarification marker.
2. Brief the builder with only these: the task, its change folder, the spec sections and the
   contract operations its criteria cite. Never pass the hidden scenarios.
3. Tests come first and each one names the requirement ID it proves. Build only what the
   requirements say. If the spec is wrong or silent, stop, propose a delta in the task notes and
   escalate; never widen scope.
4. Verify every criterion, commit with the task ID, hand over to `In Review`, stop.
