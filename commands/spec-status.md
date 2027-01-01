---
description: "Show the state of the spec store: open changes, the gate each has passed, open clarification markers, and coverage."
argument_hint: "[change-id]"
---
Report the spec state for $ARGUMENTS, or for every open change if none is given. The engineering
manager runs it (gr-spec §8); it passes no gate and reads gates 1 to 8.

For each change in `specs/changes/`:
- its parent task and status, and whether it is on the fast lane (gr-spec §6);
- the last gate passed, read from the gate lines in the parent task's notes (gr-spec §5). A line
  whose name is not its number's, such as one written with the old seven-gate numbering, counts
  as no record: list it to be rewritten. An owner gate (2, 3 or 5) without the owner's link, and a
  not-applicable gate 2, or gate 3 off the fast lane, count as not passed;
- whether design.md exists from gate 3 on, and the ADDED and MODIFIED requirements that none of its
  `Addresses:` lines names;
- the open clarification markers, with their register IDs;
- requirements without a task, and tasks without a requirement.

Run `alz spec lint --change <change-id>` when the installed alz has it, and report its findings by
the role that owns them (gr-spec §8).

End with the owner decisions waiting, as a numbered list. Read only; change nothing.
