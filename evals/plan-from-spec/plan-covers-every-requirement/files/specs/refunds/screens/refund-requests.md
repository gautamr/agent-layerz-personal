---
screen: Refund requests of an order
kind: design
source: S-6 (screens/png/refund-requests--default.png)
purpose: the customer sees their refund requests for an order and can cancel a pending one
requirements: [REQ-REF-007, REQ-REF-008]
---

## Fields
| Field (as shown) | Meaning | Type | Unit / format | Empty allowed | Source | Requirement |
| --- | --- | --- | --- | --- | --- | --- |
| "R-2" | refund request number | text | as issued | no | API | REQ-REF-007 |
| "Requested" | request status | enum | requested, awaiting-approval, approved, refunded, cancelled | no | API | REQ-REF-007 |
| "89.90 EUR" | refund amount | money | minor units with currency | no | API | REQ-REF-007 |
| "3 Dec 2026" | when the request was made | timestamp | UTC from API, device time zone | no | API | REQ-REF-007 |

## States
| State | Shown when | Image | Requirement |
| --- | --- | --- | --- |
| empty | no requests | refund-requests--empty.png | REQ-REF-007 |

## Actions and navigation
| Action | Result | Requirement |
| --- | --- | --- |
| Cancel request | asks to confirm, then cancels | REQ-REF-008 |
