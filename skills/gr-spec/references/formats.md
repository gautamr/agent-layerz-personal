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

## <context>/screens/<screen>.md

See the spec-from-design skill for the full format. Its front matter names the source image (or
design node ID), the screen's purpose and the requirement IDs it maps to.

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
Based on: <the first line of the requirement as it stands in spec.md>
<the full new text and scenarios, replacing the old ones>
Was: <one line saying what changed and why>

## REMOVED
### REQ-<PREFIX>-nnn <title>
Based on: <the first line of the requirement as it stands in spec.md>
Reason: <why>
```

## changes/<change-id>/design.md (only when needed)

```markdown
# <change-id> design
## Options considered
## Data model and migrations (expand, migrate, contract)
## Events between contexts
## Non-functional targets (performance, errors, logging, security, cost)
## Risks and decisions (links)
## Test strategy (which levels prove which requirements)
```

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
