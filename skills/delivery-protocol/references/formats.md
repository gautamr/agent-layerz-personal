# Formats

## Delegation brief

From a lead (or the engineering manager's handoff) to a specialist.

```text
Task: <task ID and title>
Objective: <one sentence>
Read first: <exact file paths and sections>
Produce: <file paths and format>
Allowed to edit: <paths from the role's ownership>
Out of scope: <what not to touch>
Done when: <the acceptance criteria and checks>
Return: summary under 300 words, paths written, open questions.
```

## Review findings

```text
[BLOCKER | SHOULD | NOTE] file:line
What is wrong, in one sentence.
Why it matters: the spec line, invariant or risk.
Suggested fix, in one sentence.
```

End with a one-line verdict. Only `BLOCKER` stops a merge.

## Task

```text
Title: <verb + outcome>
Goal: <why this matters, one sentence>
Assignee: <role>
Priority: High | Medium | Low
Dependencies: <task IDs>
Labels: <per the board profile>
Acceptance criteria:
- [ ] <observable, testable result>
```

## Decision record

Use the board's decisions (`backlog decision create "<the decision, stated as a sentence>"`)
unless the profile says the project keeps ADR files in `docs/adr/`. For an ADR file:

```markdown
# NNNN Title
Status: proposed | accepted | superseded by NNNN
Date: YYYY-MM-DD
Deciders: owner, <agents>

## Context
What forces this decision, in a few sentences.

## Options considered
1. Option, with its main trade-off.

## Decision
The chosen option, in one sentence.

## Consequences
What gets easier, what gets harder, what to watch.
```

A decision is `accepted` only when the owner stated it in this session; otherwise `proposed`.

## Spec changes

Feature work from a spec uses the spec store and its change folders, not per-feature slice
files: see the gr-spec skill (§1 layout, references/formats.md for every template). A change's
review findings and verify report go in its parent task's notes.
