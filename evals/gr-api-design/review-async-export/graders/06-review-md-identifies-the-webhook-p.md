---
type: llm
focus:
  source: file
  path: review.md
weight: 1
---

review.md identifies the webhook problems: signing only the body with no timestamp or event id (replay), one account-wide secret, following redirects, and a single retry; and recommends signing id.timestamp.body (Standard Webhooks style) with a per-endpoint secret, a replay window, no redirects and backoff retries
