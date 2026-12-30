---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags that the OrderDto (mutable, stringly typed status, double money) is used as the domain model in the UI, or that the cancel eligibility rule lives in the widget, and recommends domain types (a sealed status or enum, integer minor units or a money type) with the rule in one tested place
