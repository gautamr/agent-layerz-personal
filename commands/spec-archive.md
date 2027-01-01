---
description: "Archive a released spec change: merge its deltas into the living capability specs and its architecture deltas into the living architectures."
argument_hint: "<change-id>"
---
Archive spec change $ARGUMENTS (gr-spec §4): the last step of gate 8, released. The domain
expert runs it (gr-spec §8).

1. Confirm the change is released and its verify report has no gaps or drift.
2. When the installed alz has `alz spec archive`, run `alz spec archive $ARGUMENTS --dry-run`,
   read the diff, then run it without `--dry-run`; it does steps 3 and 4 and writes nothing on any
   finding. Route each finding by its rule (gr-spec §8): SPEC301 to the domain expert, SPEC304 to
   the architect.
3. Without it, check that no MODIFIED or REMOVED block changed after its entry's `Based on` commit:
   each requirement in spec.md and each element in the context's architecture.md
   (`git diff <commit> -- <file>`). If a requirement did, another change modified it first: stop,
   rebase the delta and take it through gates 2 and 3 again. If an element did, the architect
   rebases the design and takes it through gate 3 again.
4. Merge: ADDED requirements go at the end of `## Requirements`, MODIFIED ones are replaced in
   place without their `Based on:` and `Was:` lines, REMOVED ones are deleted. Merge the
   architecture deltas of design.md into each context's architecture.md the same way under
   `## Elements`, creating the file for a context's first element. Then move the folder to
   `specs/archive/<yyyy-mm-dd>-<change-id>/`.
5. Commit with the parent task ID and note the archive in the task.
