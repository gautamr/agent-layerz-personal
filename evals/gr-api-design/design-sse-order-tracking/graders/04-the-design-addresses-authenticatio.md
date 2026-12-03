---
type: llm
focus: output
weight: 1
---

The design addresses authentication for browser clients given that EventSource cannot set an Authorization header (cookies with CSRF/Origin checks, a short-lived stream ticket, or a fetch-based client), and avoids long-lived tokens in the URL
