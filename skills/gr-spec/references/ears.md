# EARS requirements and scenarios

Read this when you write or review a requirement sentence or its scenarios.

EARS (Easy Approach to Requirements Syntax, Mavin and others, Rolls-Royce, 2009) gives each
requirement one of five shapes. Each shape names the condition and the response, so a reader and
a test can tell exactly when it applies.

| Pattern | Shape | Example |
| --- | --- | --- |
| Ubiquitous | The system shall <response>. | The system shall store every timestamp in UTC. |
| Event-driven | When <trigger>, the system shall <response>. | When an order is paid, the system shall reserve its items in stock. |
| State-driven | While <state>, the system shall <response>. | While an order is open, the system shall accept changes to its items. |
| Optional feature | Where <feature is present>, the system shall <response>. | Where the account has the export capability, the system shall offer a CSV export. |
| Unwanted behaviour | If <unwanted condition>, then the system shall <response>. | If an item is out of stock, then the system shall reject the order line with an out-of-stock error. |

Combine patterns in this order: While, When, If/Then, then the response. For example: "While an
order is open, when the customer applies a voucher that has expired, the system shall keep the
order total unchanged."

## Rules

- **The subject is the system** (or the named component), never the user. "The user can export"
  becomes "Where …, the system shall offer an export".
- **One response per requirement.** "And" in the response usually means two requirements.
- **Measurable words only.** Not "fast", "quickly", "user-friendly", "appropriate", "etc.",
  "as needed" or "and/or". Use numbers with units.
- **No implementation:** no table names, frameworks or libraries.
- **No field lists:** the contract holds them.
- **Errors are requirements too:** each "If … then" names the error the contract defines.

## Scenarios

Each requirement has at least one scenario:

```text
Scenario: <short name>                       (REQ-<PREFIX>-<nnn>)
  Given <concrete state, with values>
  When <one action>
  Then <observable result, with values>
```

- **Values are concrete:** "an open order of 3 items totalling 42.50 EUR created 2026-12-01T08:00:00Z", not "an order".
- **Exactly one When.**
- **Then is observable from outside:** a response, a stored value a read returns, an event, a
  message.
- **Cover the edges:** zero, one, the limit, one over the limit, the empty state, the
  permission denied.

## Smells a reviewer flags

- The response is missing or vague.
- Two responses in one requirement.
- The user is the subject.
- An unmeasurable adjective.
- A field list.
- No scenario.
- A scenario without values.
- A scenario with two Whens.
- A requirement that restates another.
- A clarification marker without a register ID.
