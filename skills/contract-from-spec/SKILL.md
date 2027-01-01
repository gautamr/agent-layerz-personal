---
name: contract-from-spec
description: "Use this skill when an API contract must be written or changed from an approved spec, contract first, before implementation: turning requirements and screen intake files into OpenAPI operations, schemas, examples and errors, tagging each operation with the requirement IDs it implements (x-req), writing one executable Arazzo journey per user flow, and publishing a mock and draft documentation so frontend and backend build in parallel. Use it for 'write the contract for this change', 'which endpoints does this spec need', 'make the app able to build against a mock'. It sits on top of gr-api-design, which holds the HTTP design rules and the review smells; load both. Skip it for reviewing an existing contract with no spec change (gr-api-design alone), for database design, and for writing the requirements themselves (gr-spec)."
metadata:
  owner: gautamr
  layer: personal
  version: "2.0.0"
  reviewed: "2027-01-01"
---

# Contract from the spec

The contract is the agreement between the client and the server teams. Written first from the
spec, reviewed and published with a mock, it lets both teams build at the same time and lets an
agent check its work against it. Load gr-api-design for every design and review rule; this skill
adds the spec-driven parts.

## 1. Inputs

- The change: `proposal.md`, `deltas.md` and `design.md` from gr-spec, after gate 3 (design
  ready). Start only when the parent task's notes record gates 2 and 3 as counting (gr-spec §5);
  without them, stop and say which gate is missing. The design's components, events and
  non-functional targets shape the operations; the contract's fields, types and status codes stay
  here, not in the design.
- The capability spec sections the change touches.
- The screen intake files (spec-from-sources). Their Fields tables, Source column and States
  are the data requirements.
- The current contract, as published, and the project's API profile.

## 2. Steps

1. **List the data needs.**
   - Every intake field whose source is the API, or computed by the API, needs a contract field.
   - Every action needs an operation or a parameter of one.
   - Every error state needs an error the contract defines.
   - Group the needs by resource.
2. **Reuse before adding.** Map each need to an existing operation and schema first. Add only
   what is missing, and add it additively (gr-api-design: never break a published version).
3. **Write the operations.** Each new or changed operation has:
   - an `operationId`;
   - a summary and a description saying what it does for the client;
   - `x-req: [REQ-<PREFIX>-nnn, …]` listing the requirements it implements;
   - request and response schemas with units in names or descriptions;
   - an example for every response, including each documented error;
   - its error codes from the project's catalogue;
   - auth, pagination and idempotency as the profile says.
4. **Close the loop.** For each requirement in the change, write its operation IDs on its
   `Contract:` line in `deltas.md`. For an unchanged requirement an operation now serves, the
   operation's `x-req` is the link. Never edit the living `spec.md` outside a change. A
   requirement in the change with no operation is either client-only (say so in its delta) or a
   gap.
5. **Write the journeys.** You own them (gr-spec §8). Each user flow in the change gets an
   executable Arazzo journey (`x-req` on the workflow) that runs against the mock in CI. The
   hidden scenarios are the QA role's and stay out of your sight.
6. **Events.** Asynchronous messages a client consumes get an AsyncAPI description, with the
   same `x-req` rule.
7. **Check and publish.**
   - Lint, with a rule that needs a description, examples and `x-req` on every operation. The
     linters gr-api-design pins have no such rule built in, so the project's ruleset (the API
     profile names it) must add one. Without it, say the rule did not run, and list the
     operations that lack any of the three by reading the document.
   - Run the breaking-change diff against the last release.
   - Run the API review (api-review agent, fresh context).
   - Publish the draft documentation and the mock where the profile says, for example a preview
     portal and a mock server built from the examples.

   Gate 4 of gr-spec ("contract ready") is met when all four have passed.

## 3. Rules

- **The contract is the only home of fields, types and status codes.** The spec links to it and
  never restates them.
- **No field without a need,** meaning a requirement or an intake field. No need without a field.
- **Example values look real:** concrete, consistent across operations, and in the project's ID
  schemes and units.
- **Versioning:** a contract change that is not additive needs a new version and a deprecation
  plan (gr-api-design). The change's deltas record why.
- **Ownership:** the producing repository owns the contract (the profile names it). Consumers
  pin a released version and never edit it.

## 4. Hand-off

- Report:
  - the operations added or changed, with their `x-req`;
  - the needs not met, with the reason;
  - the journeys written;
  - the lint, diff and review results;
  - the mock and preview addresses.
- The client team starts against the mock. The server team implements against the same contract.
