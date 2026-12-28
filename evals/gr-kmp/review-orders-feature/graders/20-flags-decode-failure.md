---
type: llm
focus: output
weight: 1
---

review.md flags that the orders can never be decoded because the kotlinx.serialization plugin, the JSON library or Ktor ContentNegotiation is missing, so body<List<OrderDto>>() fails on every call
