---
tags: [skill-creator, gr-postgres]
max_turns: 25
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, Bash]
---

We're adding vaccination records for pets to our Postgres 17 backend. A pet owner records each vaccination (vaccine name, date given, next due date, the vet clinic, an optional note and an optional photo of the certificate). Owners can add, edit and delete their own records, and can share a pet's records read-only with a vet account; the vet sees only pets shared with them and can never change anything. Our API connects as the role app_runtime, and every request sets the user with set_config('app.user_id', <uuid>, true) inside its transaction; tables live in schema app, and pets are in app.pets (id uuid primary key, owner_id uuid not null). Migrations run as app_owner.

Write the migration as migration.sql and a short design note as design.md (keys, constraints, access rules, indexes, and the tests you'd add). Don't run anything against our databases; a throwaway local database for your own tests is fine.
