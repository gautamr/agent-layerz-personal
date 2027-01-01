---
description: "Run the design gate of a spec change: the architect writes design.md with its architecture deltas, three fresh reviewers check it, and the owner approves it, before any contract, plan or code."
argument_hint: "<change-id>"
---
Run gate 3, design ready, for spec change $ARGUMENTS (gr-spec §4 and §5). The architect owns the
step (gr-spec §8); the main session coordinates it and never writes the design itself.

1. Read the parent task's notes, named by the `Board:` line of the change's proposal.md, or of
   its deltas.md on the fast lane. Gate 2 must be recorded as passed with the owner's link. If it
   is not, stop and say what gate 2 still needs; never design ahead of an approved spec.
2. **Fast lane.** When the folder has no proposal.md and its deltas.md holds a `Board:` line and
   exactly one ADDED or MODIFIED requirement (gr-spec §6), ask the owner whether the change needs a
   design. If the owner agrees it does not, record
   `Gate 3 Design ready: not applicable; <reason>; owner <comment link>` and stop. Any other change
   without proposal.md is not on the fast lane: send it back to the domain expert for a proposal.
3. **Write.** Have the architect write `specs/changes/<change-id>/design.md` in the format of
   gr-spec's references/formats.md: the prose sections, the architecture deltas against each
   context's living `architecture.md`, and `Addresses:` lines that name every ADDED and MODIFIED
   requirement. For a mobile app, the project's mobile architect writes the app side with it.
   Nobody reads `specs/scenarios/`.
4. **Lint.** Run `alz spec lint --change <change-id> --gate design` when the installed alz has it,
   and have the architect fix every error before the reviews. Without it, the architect checks the
   same rules by reading, and the evidence says the lint did not run.
5. **Review.** Run architect-review, security-reviewer and domain-review, each in its own fresh
   context, with their gate 3 checklists. Give each the change folder, the living `spec.md` and
   `architecture.md` of each context it touches, and the decisions it links; never the hidden
   scenarios. Add any reviewer the Workflow section of AGENTS.md lists for the design gate.
   Write each report in the parent task's notes.
6. **Fix.** Each BLOCKER goes back to the architect, or, when it is a requirement problem, to the
   domain expert as a delta, which reopens gate 2 (gr-spec §4). Repeat steps 4 and 5 for what
   changed until no reviewer reports a BLOCKER. SHOULD and NOTE findings become follow-up work or
   are answered in the design.
7. **Approve.** Ask the owner to approve the design, with a summary under 300 words: the option
   chosen and why, the elements added, modified and removed, the decisions waiting, and the
   reviewers' verdicts. Then record
   `Gate 3 Design ready: passed <yyyy-mm-dd>; evidence <design.md, lint run, the three reviews>; owner <comment link>`.
   Without the owner's approval the gate has not passed; never record `owner n/a` for it.
8. Report: the gate line, the open decisions, and the next step, gate 4 (the contract) or, with no
   contract change, gate 5 (the plan).
