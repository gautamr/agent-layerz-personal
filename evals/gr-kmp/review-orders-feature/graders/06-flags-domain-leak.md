---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags that the mutable OrderDto (var fields, stringly typed status, Double money) is used as the domain model in the UI, or that the cancel eligibility rule lives in the composable, and recommends domain types (a sealed status, a money type in minor units or a value class) with the rule in one tested place
