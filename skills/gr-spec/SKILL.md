---
name: gr-spec
description: "Use this skill whenever work starts from, changes or checks a product specification: writing or changing a capability spec, writing requirements an agent must build from, proposing a change to existing behaviour, deciding whether a task from a spec change is ready to build, answering 'what does the spec say', or archiving a delivered change. It defines the spec store (living capability specs plus change folders with ADDED, MODIFIED and REMOVED deltas), stable requirement IDs, EARS requirements with Given/When/Then scenarios, the [NEEDS CLARIFICATION] marker, hidden acceptance scenarios, the fast lane for small changes, and the gates from design to release. Pairs with spec-from-design (screens to intake files), contract-from-spec (spec to API contract), plan-from-spec (spec to board tasks) and spec-verify (traceability and drift). Skip it for pure tooling or infrastructure work with no product behaviour, and for code-level design inside an approved spec."
metadata:
  owner: gautamr
  layer: personal
  version: "1.0.0"
  reviewed: "2026-12-25"
---

# Spec-driven delivery

A feature is built from a spec and a contract, not from a conversation. The spec says what the
system must do, in requirements an agent can test; the contract says how clients talk to it.
Agents build only what a requirement asks, ask when the spec is silent, and leave evidence that
ties every test and operation back to a requirement.

This is **spec-anchored** development: the spec lives on and changes with the product, the code
plus a deterministic CI pipeline stays the source of truth for what runs, and the spec never
restates what the contract already says.

## 0. Profiles override this skill

Read the project's spec profile first. It is a client-layer skill or `docs/standards/spec.md` in
the client hub, then in the repository; later entries win. A profile names:

- **where the spec store lives** (a client hub for multi-repository products, else the repository);
- **the context prefixes** for requirement IDs, one per bounded context;
- **the open-question register** a clarification marker points to;
- **how existing stories and invariants are linked**;
- **who owns the contract** and where it is published.

Without a profile, use the defaults here and say in the handoff that one would help.

## 1. The spec store

```text
specs/
  README.md                       the layout, the context list and prefixes
  <context>/
    spec.md                       the living capability spec (one per bounded context)
    screens/<screen>.md           design intake, one per screen (spec-from-design)
    screens/png/                  the exported screen images
  scenarios/<context>/<name>.md   hidden acceptance scenarios (QA and the verifier only)
  changes/
    <change-id>/                  one per board parent task, while it is open; the id is a
                                  short kebab-case slug the engineering manager picks when it
                                  creates the parent task
      proposal.md                 why, scope, out of scope, risks
      deltas.md                   requirements ADDED, MODIFIED, REMOVED
      design.md                   only when the change needs a design
  archive/<yyyy-mm-dd>-<change-id>/   a change after it is archived
```

Templates for every file: [references/formats.md](references/formats.md).

## 2. Requirements

- **ID:** `REQ-<PREFIX>-<nnn>`. The prefix belongs to one bounded context, and the number is
  three digits or more. An ID never changes and is never reused. A removed requirement keeps its
  ID in the archive.
- **The next number** is one above the highest number for that prefix across `spec.md`, the archive
  and the deltas of every open change, so two open changes never take the same ID.
- **Form:** one sentence in EARS ([references/ears.md](references/ears.md)), with "shall".
  Examples: "When an order is paid, the system shall …" or "If the upload is larger than
  25 MB, the system shall …".
- **Scenarios:** each requirement has at least one Given/When/Then scenario with concrete values.
  An error, limit or permission rule gets its own scenario.
- **Links:**
  - the stories and invariants it serves;
  - the decisions it depends on;
  - the contract operation IDs that implement it. For a requirement in the change, contract-from-spec
    writes them in `deltas.md`. For an unchanged requirement, the operation's `x-req` is the link,
    and nobody edits the living spec outside a change.
- **What a requirement leaves out:** field lists, types and status codes (the contract holds
  them), implementation, and UI layout (the screen intake holds that).
- **Numbers:** every number has a unit, every time a zone or clock, and every list an order and
  a limit. A displayed number says what it is, over which period, compared with what, and how
  reliable it is.

## 3. The clarification marker

When the spec cannot say something because nobody has decided it, write
`[NEEDS CLARIFICATION: <question>; <register ID>]` where the answer belongs, and add the
question to the profile's register. Never fill the gap with a plausible value. A requirement
carrying a marker is not ready, and no task covering it is ready. Ask the owner in small batches,
with two or three options and a recommendation each.

## 4. Changes

All behaviour changes go through a change folder, except the fast lane (§6).

1. **Propose.** Write proposal.md and deltas.md.
   - **ADDED:** new requirements with new IDs.
   - **MODIFIED:** an existing ID with its full new text and scenarios. Never a diff fragment.
   - **REMOVED:** an existing ID with the reason.

   MODIFIED and REMOVED entries record what they were based on: `Based on: <commit>`, the commit
   of `spec.md` the delta was written against. While a change is open, its delta wins over the old text in `spec.md`
   for everyone working on that change.

   Link the board parent task both ways.
2. **Design**, only when needed: data model, migrations, cross-context events, risks, and the
   options considered. Contract changes go in the contract, not here.
3. **Apply.** Build only what the deltas say. A builder who finds the spec wrong or silent stops
   and proposes a delta change; they never widen scope.

   **Any delta edit after gate 2 reopens the gates.** This covers a builder's proposal, the
   planner splitting a requirement, and a verify finding. The edit reopens gate 2 for the
   requirements it touches (spec-review, then the owner) and the gate 4 coverage check.
4. **Archive**, after release.
   - Merge the deltas into each `spec.md`: add new IDs, replace modified ones in place, delete
     removed ones.
   - Move the change folder to `archive/`.
   - Archiving is refused when the requirement's block in `spec.md` changed after the entry's
     `Based on` commit (`git diff <commit> -- spec.md` touches that ID), which happens when another
     change modified it first. Rebase the delta
     and take it through gate 2 again.

## 5. Gates

Each gate is a recorded check, run by a program where one exists and otherwise by a
fresh-context agent. The owner approves gates 2 and 4.

**Record** each gate as one line in the parent task's notes:

```text
Gate <n> <name>: passed <yyyy-mm-dd>; evidence <path, command or report>; owner <comment link or n/a>
```

Readiness and `/spec-status` read these lines and nothing else; `not applicable` counts as passed. A gate that does not apply, such as
gate 3 for a change with no contract change, is recorded as `not applicable` with the reason.

1. **Design ready.**
   - Every screen the change covers has an intake file with its states (spec-from-design).
   - Every field has a meaning and a source, and one of these: an existing requirement ID,
     `needs requirement`, or a clarification marker.
   - Full mapping to requirements is checked at gate 2.
2. **Spec ready.**
   - No clarification marker is left in the change.
   - Every requirement is EARS and has a scenario.
   - Every intake field is mapped.
   - The spec-review agent reports no blocker.
   - **The owner approves.**
3. **Contract ready** (contract-from-spec).
   - Every new or changed operation carries the IDs of the requirements it implements, a
     description, examples and its errors.
   - The breaking-change diff and the API review pass.
   - The mock and the draft documentation are published.
4. **Plan ready** (plan-from-spec).
   - Every ADDED, MODIFIED and REMOVED requirement is covered by at least one task.
   - Every task names the requirements it covers.
   - Dependencies have no cycle.
   - Milestones and sprints are set.
   - **The owner approves.**
5. **Build.**
   - Tests come first, and each test names the requirement ID it proves.
   - A builder reads the change, the spec sections its task covers, the contract excerpt, and the
     intake files and images of the screens its task covers. It reads nothing else from the spec
     store, and it searches only its context's `spec.md` and the change folder.
6. **Verified** (spec-verify).
   - The tests pass.
   - The executable journeys pass against the mock and then the deployed environment.
   - The hidden scenarios pass.
   - The traceability report has no gap.
   - The spec-against-code drift check is clean.
7. **Released.**
   - Release notes cite requirement and operation IDs.
   - The change is archived.

The review cadence follows the project's rule. The default is one fresh-context review per
change, never one per subtask.

## 6. The fast lane

A bug fix, or a change of one requirement with no new contract operation, skips the proposal and
the design. It still uses a change folder, holding only `deltas.md`:

- one EARS line, new or corrected;
- one scenario;
- a failing test that names the ID.

The owner approves the line unless the profile waives it for bug fixes that restore an existing
requirement. Ready applies as usual, with gates 1, 3 and 4 recorded as not applicable when they
are. The change is archived like any other, so the line reaches the living spec.

The fast lane never applies to these:

- a new screen;
- a new or changed operation;
- a data migration;
- a security or privacy rule;
- anything that touches more than one bounded context.

## 7. Hidden scenarios

`specs/scenarios/` holds end-to-end acceptance scenarios, written by the QA role from the spec
before the build. They run in the verify gate, against the deployed environment or a stand-in
for each third-party service. They exist because agents optimise for the tests they can see.

- **Builders must not open them.** This is a rule in the instructions only, until a hook denies
  builders the path. It lives under one top-level folder so that one path rule can enforce it
  later.
- **A builder who sees one in its context** says so in the task notes, and the scenario is
  rewritten.
- **A failed scenario becomes a fix task** worded by the requirement it breaks and the observed
  result, never by the scenario's steps.

## 8. Roles

One owner per step; every other file cites this table.

| Step | Owner |
| --- | --- |
| Screen intake | designer, with spec-from-design |
| Capability spec, deltas, clarification questions | domain-expert |
| Spec review | spec-review (read-only, fresh context) |
| Contract and its executable journeys | api-architect, with contract-from-spec |
| Change design (`design.md`) | architect |
| Plan: story map, slices, tasks, milestones, sprints | engineering-manager, with plan-from-spec (the architect advises) |
| Hidden scenarios | qa-engineer |
| Build | the builders, from the change, their spec sections, the contract and their screens' intake |
| Verify (gate 6): traceability, drift, running the tests and scenarios | qa-engineer, with spec-verify, through `/verify-change` |
| Code review of the change | architect-review and the other reviewers, who read the verify report |

## 9. Failure modes this skill guards against

- **Spec sprawl:** one living spec per context and small deltas, not a folder of files per
  feature.
- **One heavy flow for every change size:** the fast lane.
- **Restating the contract in prose:** link operation IDs instead.
- **Plausible guesses where the owner has not decided:** the marker.
- **Agents gaming visible tests:** hidden scenarios.
- **Drift between the spec and the code:** the verify gate, and archiving only after release.

Sources and the reasons for these choices: [references/sources.md](references/sources.md).
