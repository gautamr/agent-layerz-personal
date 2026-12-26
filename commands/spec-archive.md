---
description: "Archive a released spec change: merge its deltas into the living capability specs."
argument_hint: "<change-id>"
---
Archive spec change $ARGUMENTS (gr-spec §4): the last step of gate 7, released. The domain
expert runs it (gr-spec §8).

1. Confirm the change is released and its verify report has no gaps or drift.
2. Check that no MODIFIED or REMOVED requirement's block in spec.md changed after its entry's
   `Based on` commit (`git diff <commit> -- <spec.md>`). If one did, another change modified it first: stop, rebase the delta and take it
   through gate 2 again.
3. Merge: ADDED IDs go in, MODIFIED IDs are replaced in place, REMOVED IDs are deleted. Then move
   the folder to `specs/archive/<yyyy-mm-dd>-<change-id>/`.
4. Commit with the parent task ID and note the archive in the task.
