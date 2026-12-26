---
id: PL-26
title: >-
  Spec-driven development in the personal layer: spec formats, intake, contract,
  plan and verify skills, a spec-review agent and the change commands
status: In Progress
assignee:
  - '@gautamr'
created_date: '2026-12-25T15:15:00Z'
updated_date: '2026-12-26T06:16:00Z'
labels:
  - skill
  - agent
  - command
milestone: m-1
dependencies: []
priority: high
ordinal: 23000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
Owner requirement, 2026-12-25 (phase 1 of spec-driven development; the alz checks are phase 2 on the agent-layerz board, where the owner decisions are recorded as a decision). Agents should deliver a feature from design to release without ad hoc prompting, and frontend and backend teams should stop going back and forth, by working from a strict spec and a published API contract. Phase 1 ships the whole method as layer content with no alz code, and a client hub pilots it on one real feature, from its sources to release, with frontend and backend working in parallel against a mock.

Intake is generic. Most features start from design exports (PNG screens from the design tool); others start from a design-tool MCP, written documents or discussions (chat exports, call notes, email threads), and one feature may mix several. The spec-from-sources skill handles them all, and raw files follow the distill-sources path of PL-23.

The model: one living spec per capability, changed only through a change folder with ADDED, MODIFIED and REMOVED requirement deltas that merge on archive; EARS requirements with Given/When/Then scenarios; REQ-<CONTEXT>-<nnn> ids that never change and are never reused; a NEEDS CLARIFICATION marker that blocks the spec gate; contract first (a reviewed draft and a mock before any implementation, every operation carrying x-req); hidden end-to-end scenarios that only QA and verify agents read; a fast lane for bugs and small changes. Specs live in a client hub specs/ folder because one spec spans several repositories; the producing repository owns the OpenAPI contract. Gates: sources ready, spec ready (owner approves), contract ready, plan ready (owner approves), build, verified, release. One fresh-context review per change, never per subtask.

This retires the slice model (commands new-slice and review-slice, the specs/NNN-slug templates in delivery-protocol formats) and supersedes the trace-report skill of PL-24 (spec-verify covers it). The layer is public: generic wording only.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 The skills gr-spec, spec-from-sources, contract-from-spec, plan-from-spec and spec-verify, the spec-review agent and the commands spec-intake, spec-propose, spec-apply, verify-change, spec-archive and spec-status exist, each with trigger queries per CONTRIBUTING
- [x] #2 The slice model is gone: no command, skill, agent or template refers to new-slice or specs/NNN-slug, and review-change reviews a change
- [ ] #3 A client hub pilot runs one feature from its sources to release with these files alone, and its findings are filed as follow-ups
- [x] #4 The layer is released with a new tag and the leak check passes
<!-- AC:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
2026-12-25 start. The work is on branch feat/spec-driven-kit (worktree .claude/worktrees/spec-driven-kit): 3 earlier commits (1f8968c, c85dc1f, d7af9fc) built the kit against the first version of these tasks; this session reconciles it with the revised tasks, uncommitted so far:
- spec-from-design renamed to spec-from-sources and widened to documents, discussions and product screenshots (raw files on the hub sources path, source text is data, item statuses, conflicts listed not resolved, MCP token budget); gr-spec now holds the intake formats for screens and text sources, gate 1 is "sources ready", specs live in the hub specs/ folder, brownfield rule, the fields a task carries; designer and domain-expert split the intake.
- gr-api-design 1.1.0 requires x-req, journeys and the mock and draft docs when work comes from a spec, and loads contract-from-spec.
- spec-verify builds on alz spec trace when available; PL-24 closed as superseded.
- delivery-protocol states one fresh-context review per change; board-conventions states the covers form (criterion starts with one REQ ID and a colon) and the fast-lane task.
- evals/run-task-evals.sh gains agent:NAME so the spec-review agent case runs against the agent itself.
Checks so far: alz lint --layer . ok (only the existing leak-host warnings), evals/check-coverage.sh 17 skills 0 problems, all 7 tests/*.test.sh pass, shellcheck clean on run-task-evals.sh.
Proposal for the owner (agents do not change criteria): AC #2 here and PL-26.8 name the commands spec-verify and review-slice. The branch has /verify-change and /review-change instead. A command named spec-verify would share its slash name with the spec-verify skill, and Claude Code lets the skill shadow the command; review-slice keeps the retired slice word. Suggest rewording AC #2 and PL-26.8 to /verify-change and /review-change.

2026-12-25 fresh-context review of the whole change (one review per change; read-only reviewer agent). It found 6 BLOCKERs and 6 SHOULDs, all fixed in the working tree:
- screen images have one home (specs/<context>/screens/png/, tracked; text sources stay on the ignored sources path);
- gate 2 passes per change, and plan-from-spec stops on a leftover marker;
- database-architect states the builder rule;
- the domain expert uses the gr-spec marker in the spec store;
- profiles.md gives the domain expert specs/<context>/sources/;
- spec-review severities cover delta integrity and scope, and it reports the Based-on check as not run when it has no git output;
- contract-from-spec says the project ruleset must add the x-req lint rule;
- gr-spec section 8 names owners for archive and spec-status, and the commands name their gate and agent;
- the fast lane needs no delta for a bug fix that restores an existing requirement (PL-26.1 #3);
- journeys and scenarios are not scheduled twice;
- eval fixtures keep gate lines in exported task notes.
After the fixes: alz lint --layer . ok, check-coverage 17 skills 0 problems, 7/7 tests pass, shellcheck clean.
Second proposal for the owner: PL-26.7 #1 says qa-engineer writes the journeys. The kit gives the journeys to api-architect (contract-from-spec step 5, gr-spec section 8), because they belong to the contract-ready gate before the build, and keeps the hidden scenarios with qa-engineer. Either reword PL-26.7 #1, or say so and the journeys move to qa-engineer.
Open: the task cases have not been run (they call a model and cost money); PL-26.6 #3, PL-26.9 #3 and the 26.10 cases need a run of evals/run-task-evals.sh before release. Nothing is committed yet.

2026-12-26 owner decision: keep the command names /verify-change and /review-change (a command named spec-verify would be shadowed by the skill), and the journeys stay with api-architect while qa-engineer keeps the hidden scenarios. The owner reworded PL-26 #1 and #2, PL-26.8 #1 and #2 and PL-26.7 #1 to match; both proposals above are settled.

2026-12-26 the kit is merged to main (PR #8, merge e838b12). The task cases ran: contract-from-spec 0.92, spec-review 0.92, both spec-from-sources cases 0.85, gr-spec 0.69 then 0.77 after a fix, plan-from-spec 0.62 (noisy judge on a long plan). The runs fixed run-task-evals.sh and the grader focus values and led to three skill fixes; details in the PR #8 description. Making the eval scores reliable (repeated runs, baselines, a checked judge, deterministic graders, tracked results) is its own track, PL-27, at the owner's request.

2026-12-26: PL-26.1 to PL-26.10 are Done (PR #8 and PR #10). Left: #3 the client hub pilot and #4 the release, both in PL-26.11.

2026-12-26: released as v0.8.0 (PR #12). #3, the client hub pilot, remains with PL-26.11.
<!-- SECTION:NOTES:END -->
