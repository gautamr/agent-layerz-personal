---
screen: Request a refund
kind: design
source: S-5 (screens/png/refund-request--default.png)
purpose: the customer asks for money back for some items of a delivered order
requirements: [REQ-REF-001, REQ-REF-002, REQ-REF-004]
---

## Fields
| Field (as shown) | Meaning | Type | Unit / format | Empty allowed | Source | Requirement |
| --- | --- | --- | --- | --- | --- | --- |
| "#A-20931" | order number | text | as issued | no | API | REQ-REF-001 |
| "x1" | quantity to refund on the line | integer | pieces, 1 to refundable quantity | no | app (limit from API) | REQ-REF-002 |
| "89.90" | amount paid for the line | money | minor units with currency, locale format | no | API | REQ-REF-001 |
| "114.90" (Refund amount) | sum of the chosen lines | money | minor units with currency | no | computed by API | REQ-REF-001 |
| "Needs approval" | the request will wait for approval | boolean | badge | no | computed by API | REQ-REF-004 |
| "Visa ending 4821" (Refund to) | the payment method the refund goes to | text | card brand and last 4 digits | no | API | needs requirement |

## States
| State | Shown when | Image | Requirement |
| --- | --- | --- | --- |
| loading | first load | refund-request--loading.png | REQ-REF-001 |
| error | quantity above refundable | refund-request--error.png | REQ-REF-002 |
| success | request recorded | refund-request--sent.png | REQ-REF-001 |

## Actions and navigation
| Action | Result | Requirement |
| --- | --- | --- |
| Submit request | records the request | REQ-REF-001 |
