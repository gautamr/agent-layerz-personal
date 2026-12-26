---
name: gr-spec
description: "Use this skill whenever work starts from, changes or checks a product specification: writing or changing a capability spec, writing requirements an agent must build from, proposing a change to existing behaviour, deciding whether a task from a spec change is ready to build, answering 'what does the spec say', or archiving a delivered change. It defines the spec store (living capability specs plus change folders with ADDED, MODIFIED and REMOVED deltas), stable requirement IDs, EARS requirements with Given/When/Then scenarios, the [NEEDS CLARIFICATION] marker, hidden acceptance scenarios, the fast lane for small changes, and the gates from sources to release. Pairs with spec-from-sources (designs, documents and discussions to intake files), contract-from-spec (spec to API contract), plan-from-spec (spec to board tasks) and spec-verify (traceability and drift). Skip it for pure tooling or infrastructure work with no product behaviour, and for code-level design inside an approved spec."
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

- **where the spec store lives:** the client hub's `specs/` folder, because one spec spans
  several repositories; only a product with one repository and no hub keeps it in that
  repository;
- **the context prefixes** for requirement IDs, one per bounded context;
- **the open-question register** a clarification marker points to;
- **how existing stories and invariants are linked**;
- **who owns the contract** and where it is published.

Without a profile, use the defaults here and say in the handoff that one would help.

**Existing products** (brownfield) get specs only for the areas a change touches. Do not
reverse-engineer a whole product into specs up front: the first change in an area writes the
requirements it changes and the ones it depends on, and the spec grows from there.

## 1. The spec store

```text
specs/
  README.md                       the layout, the context list and prefixes
  <context>/
    spec.md                       the living capability spec (one per bounded context)
    screens/<screen>.md           screen intake, one per screen (spec-from-sources)
    screens/png/                  the exported screen images
    sources/<source-id>.md        intake of one document or discussion (spec-from-sources)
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

**Intake files** turn each source into checkable facts, every fact cited to its place in the
source:

- for a **screen** (a design export, a design-tool node or a product screenshot): every visible
  field with its meaning, type, unit or format, whether it may be empty, and its source; the
  empty, loading, error and permission states; actions and navigation; text keys;
- for a **text source** (a document section or a discussion): the candidate requirements, rules
  and terms it states, each with its status (decided, proposed, asked or assumed);
- for **any source**: conflicts with other sources, listed and never resolved, and every item
  mapped to a requirement ID, `needs requirement`, or a clarification marker.

Raw files stay out of git on the hub's sources path (spec-from-sources §1).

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
  An error, limit or permission rule gets its own scenario. Where a value is still an open
  question, the scenario names it by its register ID ("Given a request above the approval
  threshold (Q-2)") and gets the value once the question is answered. Never a stand-in value,
  not even one labelled as a placeholder: a builder or a test copies it as the rule.
- **Links:**
  - the stories and invariants it serves;
  - the decisions it depends on;
  - the contract operation IDs that implement it, in the contract the producing repository
    owns and publishes. For a requirement in the change, contract-from-spec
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

1. **Sources ready.**
   - Every source the change uses has an intake file: each screen with its states, each
     document or discussion with its items (spec-from-sources).
   - Every item has a meaning and a citation, every screen field a source, and each one of
     these: an existing requirement ID, `needs requirement`, or a clarification marker.
   - Conflicts between sources each have a clarification marker.
   - Full mapping to requirements is checked at gate 2.
2. **Spec ready.**
   - No clarification marker is left in the change.
   - Every requirement is EARS and has a scenario.
   - Every intake item is mapped to a requirement or a marker; no `needs requirement` is left.
   - The spec-review agent reports no blocker.
   - **The owner approves.**
3. **Contract ready** (contract-from-spec).
   - Every new or changed operation carries the IDs of the requirements it implements, a
     description, examples and its errors.
   - Lint, the breaking-change diff and the API review pass.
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
     intake files and images of the screens its task covers (never a text source's intake). It reads nothing else from the spec
     store, and it searches only its context's `spec.md` and the change folder.
6. **Verified** (spec-verify).
   - The tests pass.
   - The executable journeys pass against the mock and then the deployed environment.
   - The hidden scenarios pass.
   - The traceability report has no gap.
   - The spec-against-code drift check is clean.
7. **Released.**
   - The change ships, and the release notes cite requirement and operation IDs.
   - Then the change is archived (§4), which closes it.

The review cadence follows the project's rule. The default is one fresh-context review per
change, never one per subtask.

### What a task of a change carries

plan-from-spec writes the tasks; every one carries:

- acceptance criteria that each start with the requirement ID they prove ("REQ-ORD-004: …"),
  which is how the board records what a task covers (board-conventions);
- references to the change folder, the spec sections, the contract operations and, for a client
  task, the screens' intake files;
- its repository, role, dependencies, milestone and, once planned, its sprint label.

A setup task of the walking skeleton cites no requirement and says why in its description.

## 6. The fast lane

A bug fix, or a change of one requirement with no new contract operation, skips the proposal and
the design.

- **A bug fix that restores an existing requirement** needs no delta: a failing test that names
  the requirement's ID, and a task that cites it.
- **A change in behaviour** (a new or corrected line) uses a change folder holding only
  `deltas.md`: one EARS line, one scenario, and a failing test that names the ID.

The owner approves a new or corrected line. Ready applies as usual, with gates 1, 3 and 4 recorded as not applicable when they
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
| Intake of design sources (exports, design-tool nodes, product screenshots) | designer, with spec-from-sources |
| Intake of documents and discussions | domain-expert, with spec-from-sources |
| Capability spec, deltas, clarification questions | domain-expert |
| Spec review | spec-review (read-only, fresh context) |
| Contract and its executable journeys | api-architect, with contract-from-spec |
| Change design (`design.md`) | architect |
| Plan: story map, slices, tasks, milestones, sprints | engineering-manager, with plan-from-spec (the architect advises) |
| Hidden scenarios | qa-engineer |
| Build | the builders, from the change, their spec sections, the contract and their screens' intake |
| Verify (gate 6): traceability, drift, running the tests and scenarios | qa-engineer, with spec-verify, through `/verify-change` |
| Code review of the change | architect-review and the other reviewers, who read the verify report |
| Archive after release: merge the deltas into `spec.md` | domain-expert, through `/spec-archive` |
| Spec status report (read-only) | engineering-manager, through `/spec-status` |

## 9. Failure modes this skill guards against

- **Spec sprawl:** one living spec per context and small deltas, not a folder of files per
  feature.
- **One heavy flow for every change size:** the fast lane.
- **Restating the contract in prose:** link operation IDs instead.
- **Plausible guesses where the owner has not decided:** the marker.
- **Agents gaming visible tests:** hidden scenarios.
- **Drift between the spec and the code:** the verify gate, and archiving only after release.

Sources and the reasons for these choices: [references/sources.md](references/sources.md).
