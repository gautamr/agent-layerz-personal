---
description: "Show the state of the spec store: open changes, the gate each has passed, open clarification markers, and coverage."
argument_hint: "[change-id]"
---
Report the spec state for $ARGUMENTS, or for every open change if none is given. The engineering
manager runs it (gr-spec §8); it passes no gate and reads gates 1 to 7.

For each change in `specs/changes/`:
- its parent task and status;
- the last gate passed, read from the gate lines in the parent task's notes (gr-spec §5);
- the open clarification markers, with their register IDs;
- requirements without a task, and tasks without a requirement.

End with the owner decisions waiting, as a numbered list. Read only; change nothing.
