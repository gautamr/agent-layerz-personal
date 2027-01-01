---
name: gr-spec
description: "Use this skill whenever work starts from, changes or checks a product specification: writing or changing a capability spec, writing requirements an agent must build from, proposing a change to existing behaviour, writing or reviewing a change's architecture design before it is planned, deciding whether a task from a spec change is ready to build, answering 'what does the spec say', or archiving a delivered change. It defines the spec store (living capability specs plus change folders with ADDED, MODIFIED and REMOVED deltas), stable requirement IDs, EARS requirements with Given/When/Then scenarios, the [NEEDS CLARIFICATION] marker, hidden acceptance scenarios, the fast lane for small changes, the architecture design document (design.md) every other change gets and has reviewed before its contract, plan or code, the living architecture of each context, and the eight gates from sources to release. Pairs with spec-from-sources (designs, documents and discussions to intake files), contract-from-spec (spec to API contract), plan-from-spec (spec to board tasks) and spec-verify (traceability and drift). Skip it for pure tooling or infrastructure work with no product behaviour, and for code-level design inside an approved design."
metadata:
  owner: gautamr
  layer: personal
  version: "2.0.0"
  reviewed: "2027-01-01"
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
    architecture.md               the living architecture of the context (§4)
    screens/<screen>.md           screen intake, one per screen (spec-from-sources)
    screens/png/                  the exported screen images
    sources/<source-id>.md        intake of one document or discussion (spec-from-sources)
  scenarios/<context>/<name>.md   hidden acceptance scenarios (QA and the verifier only)
  changes/
    <change-id>/                  one per board parent task, while it is open; the id is a
                                  short kebab-case slug the engineering manager picks when it
                                  creates the parent task
      proposal.md                 why, scope, out of scope, risks; absent on the fast lane
      deltas.md                   requirements ADDED, MODIFIED, REMOVED
      design.md                   the change's architecture design, from gate 3 on; on the
                                  fast lane only when the architect writes one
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

All behaviour changes go through a change folder, except a bug fix that restores an existing
requirement (§6).

1. **Propose.** Write proposal.md and deltas.md.
   - **ADDED:** new requirements with new IDs.
   - **MODIFIED:** an existing ID with its full new text and scenarios. Never a diff fragment.
   - **REMOVED:** an existing ID with the reason.

   MODIFIED and REMOVED entries record what they were based on: `Based on: <commit>`, the commit
   of `spec.md` the delta was written against. While a change is open, its delta wins over the old text in `spec.md`
   for everyone working on that change.

   Link the board parent task both ways. The change names it in one place: the `Board:` line of
   `proposal.md`, or on the fast lane (§6) the `Board:` line of `deltas.md`.
2. **Design**, for every change except one on the fast lane (§6). After gate 2, the architect
   writes `design.md` ([references/formats.md](references/formats.md)), and gate 3 reviews it
   before the contract, the plan or any code. It holds two kinds of text:
   - **Prose sections** that explain this change only: the options considered, the data model and
     migration steps (expand, migrate, contract), events between contexts, non-functional
     targets, risks and decisions, and the test strategy (which levels prove which requirements).
     They stay with the change and move with it to the archive.
   - **Architecture deltas**, its lasting parts: element blocks under `## Architecture ADDED`,
     `## Architecture MODIFIED` and `## Architecture REMOVED`, which archive merges into the
     context's living `specs/<context>/architecture.md`. An *element* is a component, a store and
     its data model, an event between contexts, a non-functional target, or a decision that holds
     beyond the change, linked to its decision record. Its ID is `ARC-<PREFIX>-<nnn>`, with the
     prefix of its context and the numbering rules of requirement IDs (§2): never changed, never
     reused, the next number one above the highest for that prefix across the living
     architecture, the archive and every open change's `design.md`. MODIFIED and REMOVED elements
     carry `Based on: <commit>` of the context's `architecture.md`; MODIFIED gives the full new
     text and a `Was:` line, REMOVED only a `Reason:` line. A change that leaves the architecture
     as it is has no architecture section, and still has its prose.

   **Citations.** Only `Addresses: <REQ id>, <REQ id>` lines cite requirements; an ID in prose is
   not a citation. Every ADDED and MODIFIED requirement of the change is named by at least one
   `Addresses:` line; the test strategy usually names them all. A prose `Addresses:` line names
   only requirements the change adds, modifies or removes. An element's `Addresses:` line names
   requirements a living spec defines or the change adds, and never one the change removes,
   because the element outlives the change. An element need not address a requirement. When the
   change removes a requirement that a living element addresses, `design.md` modifies or removes
   that element.

   Contract changes go in the contract (contract-from-spec), not in `design.md`, and code-level
   design inside an approved design is the builder's.
3. **Apply.** Build only what the deltas and the design say. A builder who finds the spec or the
   design wrong or silent stops and proposes a change to it; they never widen scope.

   **Any delta edit after gate 2 reopens gates 2 and 3.** This covers a builder's proposal, the
   planner splitting a requirement, and a verify finding. The edit reopens gate 2 for the
   requirements it touches (the spec reviews, then the owner), gate 3 for the design that
   addresses them (the design reviews, then the owner), and the gate 5 coverage check. An edit of
   `design.md` after gate 3 reopens gate 3.
4. **Archive**, after release.
   - Merge the deltas into each `spec.md`: add new IDs at the end of `## Requirements`, replace
     modified ones in place, delete removed ones.
   - Merge the architecture deltas into each context's `architecture.md` the same way, under its
     `## Elements` heading; a context's first element creates the file.
   - Move the change folder to `archive/`.
   - Archiving is refused when a block changed after its entry's `Based on` commit
     (`git diff <commit> -- <file>` touches that ID), which happens when another change modified
     it first. For a requirement, rebase the delta and take it through gates 2 and 3 again; for an
     element, the architect rebases the design and takes it through gate 3 again.

   When the installed alz has `alz spec archive`, it does all of this: it checks the change, prints
   the diff of every file it changes and writes nothing on any finding (`--dry-run` stops after the
   diff).

## 5. Gates

Each gate is a recorded check, run by a program where one exists and otherwise by a
fresh-context agent. The owner approves gates 2, 3 and 5.

When `AGENTS.md` has a generated Workflow section, it is this stack's version of the list below:
each gate's agents, the checks that must report no blocker, whether the owner approves it, and the
coverage thresholds. Follow it where it asks for more than this list. The checks of gates 2 and 3
and the owner approval of gates 2, 3 and 5 below are this layer's, and where its workflow locks
them, a stack may add a reviewer and may never remove one or waive the owner.

**Record** each gate as one line in the parent task's notes:

```text
Gate <n> <name>: passed <yyyy-mm-dd>; evidence <path, command or report>; owner <comment link or n/a>
Gate <n> <name>: not applicable; <reason>
Gate <n> <name>: not applicable; <reason>; owner <comment link>
```

Readiness and `/spec-status` read these lines and nothing else.

- `<n>` and `<name>` are exactly as numbered below, such as `Gate 3 Design ready`. A line whose
  name is not its number's counts as no record, so a record of an open change written with the
  old seven-gate numbering (when gate 3 was Contract ready) is rewritten before the change moves
  on.
- A gate the owner approves (2, 3 and 5) counts only with the owner's approval: a passed record
  whose `owner` is a comment link, not `n/a`, or a not-applicable record that ends with
  `; owner <comment link>`.
- Gate 2 always applies, because every change has deltas: a not-applicable record of it never
  counts. Gate 3 may be not applicable only on the fast lane (§6).
- Any other gate that does not apply, such as gate 4 for a change with no contract change, is
  recorded as not applicable with the reason.

When the installed alz has `alz spec lint`, gates 2 and 3 run it. Until then, whoever prepares the
gate checks the same rules by reading the files, and the evidence says the lint did not run.

1. **Sources ready.**
   - Every source the change uses has an intake file: each screen with its states, each
     document or discussion with its items (spec-from-sources).
   - Every item has a meaning and a citation, every screen field a source, and each one of
     these: an existing requirement ID, `needs requirement`, or a clarification marker.
   - Conflicts between sources each have a clarification marker.
   - Full mapping to requirements is checked at gate 2.
2. **Spec ready.**
   - `alz spec lint --change <change-id> --gate spec` reports no error.
   - No clarification marker is left in the change.
   - Every requirement is EARS and has a scenario.
   - Every intake item is mapped to a requirement or a marker; no `needs requirement` is left.
   - spec-review and domain-review, each in a fresh context, report no blocker.
   - **The owner approves.**
3. **Design ready.**
   - The architect's `design.md` is written (§4), or, on the fast lane only, the gate is recorded
     as not applicable with the owner's approval.
   - `alz spec lint --change <change-id> --gate design` reports no error: every ADDED and MODIFIED
     requirement is addressed, and no living element still addresses a requirement the change
     removes.
   - architect-review, security-reviewer and domain-review, each in a fresh context, review the
     design with their design-review checklists and report no blocker.
   - **The owner approves.**
4. **Contract ready** (contract-from-spec).
   - Every new or changed operation carries the IDs of the requirements it implements, a
     description, examples and its errors.
   - Lint, the breaking-change diff and the API review pass.
   - The mock and the draft documentation are published.
5. **Plan ready** (plan-from-spec).
   - Every ADDED, MODIFIED and REMOVED requirement is covered by at least one task.
   - Every task names the requirements it covers.
   - Dependencies have no cycle.
   - Milestones and sprints are set.
   - When the installed alz has `alz spec trace`, `alz spec trace --change <change-id> --gate plan`
     meets the gate's thresholds.
   - **The owner approves.**
6. **Build.**
   - No code is written for a change before its gates 2 and 3 count as passed.
   - Tests come first, and each test names the requirement ID it proves.
   - A builder reads the change (its deltas and `design.md`), the spec sections its task covers,
     the elements of the living architecture that address those requirements, the contract
     excerpt, and the intake files and images of the screens its task covers (never a text
     source's intake). It reads nothing else from the spec store, and it searches only its
     context's `spec.md` and `architecture.md` and the change folder.
7. **Verified** (spec-verify).
   - The tests pass.
   - The executable journeys pass against the mock and then the deployed environment.
   - The hidden scenarios pass.
   - The traceability report has no gap.
   - The spec-against-code drift check is clean.
8. **Released.**
   - The change ships, and the release notes cite requirement and operation IDs.
   - Then the change is archived (§4), which closes it.

The review cadence follows the project's rule. The default is one fresh-context review of the code
per change, never one per subtask. The checks of gates 2 and 3 review the spec and the design, not
the code.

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
  `deltas.md`: a `Board:` line naming the change's parent task, and exactly one requirement,
  under ADDED or MODIFIED, with one EARS line and one scenario; then a failing test that names
  the ID.

A change is on the fast lane only in that shape: no `proposal.md`, exactly one ADDED or MODIFIED
requirement, and the `Board:` line in `deltas.md`. A change without `proposal.md` that breaks the
shape is not on the fast lane (alz spec lint reports SPEC136 from gate 2 on): it gets a proposal
and a `design.md` like any other, so leaving out the proposal never takes a change past gate 3.

The owner approves the new or corrected line at gate 2. Gate 3 may be recorded as not applicable,
with a reason the owner approves, and the record counts only with the owner's link:

```text
Gate 3 Design ready: not applicable; one corrected requirement, no change to the architecture; owner <comment link>
```

Gates 1 and 4 are recorded as not applicable when they are, and gate 5 too, with the owner's link.
A fast-lane change that has a `design.md` gets it checked like any other. The change is archived
like any other, so the line reaches the living spec.

The fast lane never applies to these:

- a removed requirement;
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
| Spec review (gate 2) | spec-review and domain-review (read-only, fresh contexts) |
| Change design (`design.md`) and its architecture deltas (gate 3) | architect, through `/spec-design`; the app side with the project's mobile architect |
| Design review (gate 3) | architect-review, security-reviewer and domain-review (read-only, fresh contexts) |
| Contract and its executable journeys | api-architect, with contract-from-spec |
| Plan: story map, slices, tasks, milestones, sprints | engineering-manager, with plan-from-spec (the architect advises) |
| Hidden scenarios | qa-engineer |
| Build | the builders, from the change, their spec sections and architecture elements, the contract and their screens' intake |
| Verify (gate 7): traceability, drift, running the tests and scenarios | qa-engineer, with spec-verify, through `/verify-change` |
| Code review of the change | architect-review and the other reviewers, who read the verify report |
| Archive after release: merge the deltas into `spec.md` and the architecture deltas into `architecture.md` | domain-expert, through `/spec-archive`; the architect rebases a conflicting element |
| Spec status report (read-only) | engineering-manager, through `/spec-status` |

**Findings of the alz spec commands** name a rule, and the fix goes to the role that writes the
file it names:

- the designer for screen intake; the domain expert for `specs/README.md`, the specs, the deltas,
  the proposals and text-source intake, including SPEC136 (a change without a proposal that is
  not on the fast lane);
- the architect for `design.md` and `architecture.md`: SPEC170 to SPEC175, SPEC180 to SPEC185, and
  SPEC304 (an element that changed after its `Based on` commit);
- the QA engineer for hidden scenarios;
- the engineering manager for plan coverage, and the QA engineer for verify coverage.

alz's spec (LAYERING-SPEC §9.6, the rule catalogue) gives the role of every rule.

## 9. Failure modes this skill guards against

- **Spec sprawl:** one living spec per context and small deltas, not a folder of files per
  feature.
- **One heavy flow for every change size:** the fast lane.
- **Restating the contract in prose:** link operation IDs instead.
- **Plausible guesses where the owner has not decided:** the marker.
- **Agents gaming visible tests:** hidden scenarios.
- **Building before the architecture is agreed:** gate 3, reviewed by three fresh reviewers and
  approved by the owner before the contract, the plan or any code.
- **An architecture nobody keeps current:** one living architecture per context, changed only
  through a change's architecture deltas.
- **Drift between the spec and the code:** the verify gate, and archiving only after release.

Sources and the reasons for these choices: [references/sources.md](references/sources.md).
