---
name: plan-from-spec
description: "Use this skill to turn an approved spec change and its contract into a delivery plan an agent team can run without further prompting: a story map, a walking skeleton, vertical slices, board tasks that each cite the requirement IDs they cover, dependencies with no cycles, client and server work in parallel against the mock, milestones and sprint labels, and the plan-ready gate. Use it for 'plan this change', 'break the spec into tasks', 'what goes in the next sprint from this spec', 'is every requirement covered by a task'. Pairs with sprint-planning (capacity and sprint mechanics), board-conventions (task shape) and task-routing (who takes it). Skip it for planning work that has no spec (use sprint-planning alone), for one-task bug fixes on the fast lane, and for writing the requirements (gr-spec)."
metadata:
  owner: gautamr
  layer: personal
  version: "2.0.0"
  reviewed: "2027-01-01"
---

# Plan from the spec

A plan is good when every requirement is covered by a task, every task says which requirements
it covers, and an agent can take any ready task and finish it from the task, the change, its
spec sections and the contract, without asking anyone.

## 1. Inputs

- The change (`proposal.md`, `deltas.md` and `design.md`), after gate 2 (spec ready) and gate 3
  (design ready). A fast-lane change has no proposal and may have no design (gr-spec §6).
- The contract change, after gate 4 (contract ready), with the mock published, or gate 4 recorded
  as not applicable.
- The living `architecture.md` of each context the change touches.

Plan nothing before gates 2 and 3 count in the parent task's notes, each with the owner's link
(gr-spec §5). Without them, stop, say which gate is missing, and route its step (gr-spec §8).
- The board profile: projects, milestones, labels, sprint rules.

## 2. Steps

1. **Story map.** Lay out the user activities of the change left to right, in the order a user
   does them. Under each, put the requirements that serve it, most essential at the top.
2. **Walking skeleton.** The top row is the thinnest version that works end to end. It runs
   through every layer: screen, client, contract, server, storage, along the components that the
   design names. It becomes the first slice.
3. **Vertical slices.** Each further row is a slice that adds behaviour across the layers, not
   a layer across features. A slice is releasable alone.
4. **Tasks.** One task per repository per slice, smaller where a task would take more than about
   a day. Each task has:
   - a title (verb plus outcome) and a goal;
   - acceptance criteria that each start with the requirement ID they prove, for example
     "REQ-ORD-004: the total includes tax, proved by …";
   - the repository (project), role and dependencies;
   - references: the change folder, the spec sections, the design elements (`ARC-` IDs) it
     builds, the contract operations and, for a client task, the intake files and images of the
     screens it builds. Write them on each
     task, not once for the whole plan: tasks are filed and picked up one by one.

   Client tasks build against the mock and depend only on the contract being published, not on
   the server tasks. The one exception is a closing task that runs the client against the real
   server, which depends on the server tasks it exercises.
5. **Journeys and scenarios first.** The api-architect writes the journeys before gate 4, and the
   QA engineer writes the hidden scenarios before gate 5 (gr-spec §8). The plan does not schedule
   them again. If either is missing, the plan is not ready: add their tasks ahead of the build
   tasks they check.
6. **Milestones and sprints.** Slices map to the project's milestones. Sprint labels follow
   sprint-planning, by capacity, dependencies and the walking skeleton first.

## 3. Coverage check (gate 5, plan ready)

- Every ADDED and MODIFIED requirement is cited by at least one task's criterion.
- Every REMOVED requirement has a task that removes the behaviour, its tests and any
  operation's `x-req`, and deprecates an operation that only it needed.
- Every task cites at least one requirement, except setup tasks of the walking skeleton, which
  say why in their description.
- Every task has its milestone, and the tasks of the next sprint have their sprint label.
- The dependency graph has no cycle, and no client task waits on a server task when the mock
  covers it.
- No requirement still has a clarification marker. Gate 2 is passed for a whole change or not at
  all, so a marker left in the change means gate 2 has not passed. Plan no task for that
  requirement, mark nothing Ready, and report it to the owner. The owner either answers the
  question or moves the requirement out of the change through a delta (gr-spec §4). Gates 2 and 3
  then run again before this gate.
- When the installed alz has `alz spec trace`, `alz spec trace --change <change-id> --gate plan`
  meets the gate's thresholds.
- The owner approves the plan.

Record the coverage as a list (requirement → tasks) in the parent task's notes.

## 4. Rules

- **Never write a task from memory of a conversation.** Everything a task needs is in its text
  or the files it references.
- **Do not add an implementation plan at creation** (board-conventions): the builder writes it
  when they start.
- **A requirement that turns out too large** becomes two requirements through a MODIFIED delta,
  not a task with hidden scope. That delta reopens gates 2 and 3 for them, and the coverage check
  above (gr-spec §4).
