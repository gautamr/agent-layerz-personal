# Spec store formats

Read this when you create any file in the spec store. Keep every file short: a reviewer should
read a change in minutes.

## specs/README.md

```markdown
# Specs
Layout: see the gr-spec skill §1.
| Context | Prefix | Spec | Owner role |
| --- | --- | --- | --- |
| <name> | <PREFIX> | <context>/spec.md | domain-expert |
Open questions go to: <register path>.
Contract: <where it is published, and who owns it>.
```

## <context>/spec.md

A new context's spec.md starts with its purpose, what it owns and an empty Requirements
section. Requirements reach it only when a change is archived; until then they live in the
change's `deltas.md` under ADDED.

```markdown
# <Context> capability spec
Purpose: <two sentences: what this context does for whom>.
Owns: <aggregates or concepts>. Does not own: <neighbours and what they own>.

## Requirements

### REQ-<PREFIX>-001 <short title>
When <trigger>, the system shall <response>.
- Stories: <story IDs>. Invariants: <invariant IDs>. Decisions: <decision IDs>.
- Contract: <operationId>, <operationId>.

Scenario: <name>                              (REQ-<PREFIX>-001)
  Given …
  When …
  Then …

## Out of scope
- …

## Open questions
- [NEEDS CLARIFICATION: <question>; <register ID>]
```

## <context>/architecture.md

The living architecture of a context: the elements that serve its requirements as of the last
archived change. It changes only through the architecture deltas of a change's `design.md`, which
archive merges; a context's first element creates it. Everything outside `## Elements` is prose
for people, such as an overview or a diagram, and archive leaves it as it is.

```markdown
# <context> architecture

<overview for people: what the parts are and how they connect; a diagram in a fenced block>

## Elements

### ARC-<PREFIX>-001 <short title>
<what the element is and the rule it keeps: a component, a store and its data model, an event
between contexts, a non-functional target, or a decision with its link>
Addresses: REQ-<PREFIX>-001, REQ-<PREFIX>-004
```

- Element IDs follow the requirement ID rules (gr-spec §2), with `ARC-` in place of `REQ-` and
  the prefix of the context whose file holds them.
- `Addresses:` lines are optional; an element need not address a requirement. Each one that is
  there names at least one requirement a living spec defines.
- `## Elements` appears once. Every fenced block closes before the next heading.

## <context>/screens/<screen>.md

```markdown
---
screen: <screen name>
kind: design | product            (product: a screenshot of what exists today)
source: <source ID with image paths, or design node IDs>
purpose: <one sentence: what the user achieves here>
requirements: [REQ-<PREFIX>-nnn, …]
---

## Fields
| Field (as shown) | Meaning | Type | Unit / format | Empty allowed | Source | Requirement |
| --- | --- | --- | --- | --- | --- | --- |
| "Total" | order total incl. tax | decimal | EUR, 2 dp, locale format | no | computed by API | REQ-ORD-004 |

## States
| State | Shown when | Image | Requirement |
| --- | --- | --- | --- |
| loading | first load | order-detail--loading.png | REQ-ORD-010 |
| empty | no items | order-detail--empty.png | [NEEDS CLARIFICATION: …; Q-12] |
| error | network or server error | — not drawn — | [NEEDS CLARIFICATION: …; Q-13] |

## Actions and navigation
| Action | Result | Requirement |
| --- | --- | --- |

## Text keys
| Key | Text shown | Notes (plural, variables, max length) |
| --- | --- | --- |

## Conflicts
- <this screen says X; source S-4 §2 says Y> → [NEEDS CLARIFICATION: …; Q-14]

## Questions
- [NEEDS CLARIFICATION: <question>; <register ID>]
```

The Source column takes `API`, `computed by API`, `app` or `static` (spec-from-sources §3).

## <context>/sources/<source-id>.md

One per document or discussion. The raw file stays on the hub's sources path; this file cites it.

```markdown
---
source: <source ID from the manifest>
kind: document | discussion
title: <document title, or the channel or meeting and its date>
covers: <sections, pages, or the time or message range read>
requirements: [REQ-<PREFIX>-nnn, …]
---

## Candidate requirements
| # | As the source states it | Cited at | Status | Requirement |
| --- | --- | --- | --- | --- |
| C1 | "refunds over 500 need a second approver" | §4.2 | decided (owner, §4.2 sign-off) | needs requirement |
| C2 | "maybe show the refund reason to the customer?" | 14:32, product lead | asked | [NEEDS CLARIFICATION: …; Q-21] |

Status is one of: decided (with who and where), proposed, asked, assumed.

## Rules
| Rule | Cited at | Status | Requirement |
| --- | --- | --- | --- |

## Terms
| Term | Meaning as the source uses it | Cited at |
| --- | --- | --- |

## Conflicts
- <C1 here says 500; the brief S-2 §3 says 1,000> → [NEEDS CLARIFICATION: …; Q-22]

## Questions
- [NEEDS CLARIFICATION: <question>; <register ID>]
```

## changes/<change-id>/proposal.md

```markdown
# <change-id> <title>
Board: <parent task ID>. Contexts: <prefixes>.
## Why
<the user or business need, in two or three sentences>
## Scope
- <what changes, as outcomes>
## Out of scope
- …
## Risks
- <risk, and how the change contains it>
```

## changes/<change-id>/deltas.md

```markdown
# <change-id> deltas

## ADDED
### REQ-<PREFIX>-nnn <title>
<EARS sentence>
<links and scenarios as in spec.md>

## MODIFIED
### REQ-<PREFIX>-nnn <title>
Based on: <the commit of spec.md this delta was written against>
<the full new text and scenarios, replacing the old ones>
Was: <one line saying what changed and why>

## REMOVED
### REQ-<PREFIX>-nnn <title>
Based on: <the commit of spec.md this delta was written against>
Reason: <why>
```

On the fast lane (gr-spec §6), `deltas.md` is the whole change: no `proposal.md`, a `Board:` line
between the heading and the section, and exactly one requirement under ADDED or MODIFIED. A
change with a `proposal.md` never has a `Board:` line here.

```markdown
# <change-id> deltas
Board: <parent task ID>

## MODIFIED
### REQ-<PREFIX>-nnn <title>
Based on: <the commit of spec.md this delta was written against>
<the full new text and its scenario>
Was: <one line saying what changed and why>
```

## changes/<change-id>/design.md

Every change has one from gate 3 on, except a change on the fast lane (gr-spec §6). The architect
writes it after gate 2. Prose sections come first and explain this change only; the architecture
sections hold its lasting parts, which archive merges into each context's `architecture.md`.

```markdown
# <change-id> design

## Context
<what the change needs from the architecture, in two or three sentences>
Addresses: REQ-<PREFIX>-nnn, REQ-<PREFIX>-nnn

## Options considered
<two or three options, what each costs, and which one is chosen and why>

## Data model and migrations (expand, migrate, contract)
## Events between contexts
## Non-functional targets (performance, errors, logging, security, cost)
## Risks and decisions (links)

## Test strategy (which levels prove which requirements)
- <level>: <what it proves>
Addresses: REQ-<PREFIX>-nnn, REQ-<PREFIX>-nnn

## Architecture ADDED

### ARC-<PREFIX>-nnn <title>
<the element, as it will stand in architecture.md>
Addresses: REQ-<PREFIX>-nnn

## Architecture MODIFIED

### ARC-<PREFIX>-nnn <title>
Based on: <the commit of the context's architecture.md this delta was written against>
<the full new text, replacing the old one>
Addresses: REQ-<PREFIX>-nnn
Was: <one line saying what changed and why>

## Architecture REMOVED

### ARC-<PREFIX>-nnn <title>
Based on: <the commit of the context's architecture.md this delta was written against>
Reason: <why>
```

- The first heading is `# <change-id> design`, with the folder's name.
- Leave out a prose section that has nothing to say, and an architecture section with no element.
  A change that leaves the architecture as it is has no architecture section.
- The three architecture sections come in this order, each at most once, and hold only element
  blocks. No other level-2 heading starts with "Architecture", so name an overview section
  "Context" or "Overview", never "Architecture overview".
- `Addresses:` lines are the only citations: every ADDED and MODIFIED requirement of the change
  is named by at least one of them. A prose line names only requirements of this change; an
  element's line never names one the change removes.
- An element's text may hold lists, tables, headings of level 4 to 6 and a fenced diagram; every
  fence closes inside its block.
- A REMOVED element holds only `Based on:` and `Reason:`. Contract fields and operations stay in
  the contract.

## scenarios/<context>/<scenario>.md (hidden from builders)

```markdown
# <scenario name>
Covers: REQ-<PREFIX>-nnn, …
Runs against: <environment or stand-ins>
## Steps
1. <actor does X with concrete values>
## Expected
- <observable outcome with values>
## Judge
<what counts as satisfied; what a pass looks like when judged by a person or a model>
```

## Traceability report (spec-verify)

```text
REQ-<PREFIX>-nnn  tasks: <IDs>  tests: <files or names>  operations: <operationIds>  journeys: <names>  scenarios: <names>
GAPS: <requirement without a test | operation without a requirement | task without a requirement>
DRIFT: <behaviour in code no requirement describes | requirement the code does not meet>
```
