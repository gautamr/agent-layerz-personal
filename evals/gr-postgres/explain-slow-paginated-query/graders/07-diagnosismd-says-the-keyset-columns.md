---
type: llm
focus: trace
weight: 1
---

diagnosis.md says the keyset columns must be NOT NULL (or handles NULLs explicitly), because a row-value comparison with NULL silently drops rows
