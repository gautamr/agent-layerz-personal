---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md flags a domain design problem: the SwiftData @Model, raw String status/id or Double distance are used as the domain model in the view model and view, or business rules (the long-walk badge, the calorie formula) live in the view; it recommends value types or a domain type with the rule in one tested place
