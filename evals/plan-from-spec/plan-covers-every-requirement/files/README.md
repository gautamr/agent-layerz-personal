# Shoe shop hub

This hub holds the specs, the open-question register and the board for the shoe shop.

## Repositories

| Repository | Kind | Owns | Roles that work in it |
| --- | --- | --- | --- |
| shop-api | server | the HTTP API and its contract (api/openapi.yaml, copied here for reading) | backend-engineer, api-architect |
| shop-app | client (mobile app) | the customer app; builds against the published contract and its mock | mobile-engineer |

QA work (hidden scenarios) is done by the qa-engineer role in the hub.

## Board

- Milestones: M3 "Refunds in the app" (release 2027-01-29), M4 "Refund approvals" (later).
- Sprints are two weeks; the next two are sprint-14 (2027-01-04 to 2027-01-15) and sprint-15
  (2027-01-18 to 2027-01-29). Capacity per sprint: shop-api about 8 task-days, shop-app about
  8 task-days, QA and API architecture about 3 task-days each.
- The board CLI is not installed in this checkout. Write planned tasks to plan.md in this
  folder; someone files them on the board afterwards.

## Contract and mock

The contract change for refund-requests is published as 1.3.0-draft, with its mock and draft
documentation (gate 3 passed 2026-12-22, see TASK-40). The app builds against the mock.
