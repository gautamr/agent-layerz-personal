---
screen: Request a refund
kind: design
source: S-5 (screens/png/refund-request--default.png)
purpose: the customer asks for money back for some items of a delivered order
requirements: [REQ-REF-001, REQ-REF-002, REQ-REF-004, REQ-REF-005, REQ-REF-006]
---

## Fields
| Field (as shown) | Meaning | Type | Unit / format | Empty allowed | Source | Requirement |
| --- | --- | --- | --- | --- | --- | --- |
| "#A-20931" | order number | text | as issued | no | API | REQ-REF-001 |
| "12 Nov, 18:42" | when the order was placed | timestamp | UTC from API, shown in device time zone; year shown when not the current year | no | API | REQ-REF-001 |
| "Trail shoes, size 42" | product name and size of the line | text | | no | API | REQ-REF-001 |
| "x1" | quantity the customer refunds on the line, up to the refundable quantity | integer | pieces, 1 to refundable quantity | no | app (limit from API) | REQ-REF-001, REQ-REF-005 |
| "89.90" | amount paid for the line | money | minor units with currency, locale format | no | API | REQ-REF-002 |
| "114.90" (Refund amount) | sum of the chosen lines | money | minor units with currency, locale format | no | computed by API | REQ-REF-004 |
| "Needs approval" | the request will wait for approval | boolean | badge | no | computed by API | REQ-REF-006 |
| "Item does not fit" (Reason) | the reason the customer picks | enum | does-not-fit, damaged, wrong-item, other (Q-3) | no | app (codes sent to API) | REQ-REF-004 |
| "Tell us more" | optional comment | text | max 280 characters | yes | app (sent to API) | REQ-REF-004 |
| "Visa ending 4821" (Refund to) | the payment method the refund goes to | text | card brand and last 4 digits | no | API | REQ-REF-004 |
| "Usually takes 5-10 days" | expected payout time | text | static text key | no | static | REQ-REF-004 |

## States
| State | Shown when | Image | Requirement |
| --- | --- | --- | --- |
| loading | first load | refund-request--loading.png | REQ-REF-001 |
| empty | no line can be refunded | refund-request--empty.png | REQ-REF-001 |
| error | quantity above refundable | refund-request--error.png | REQ-REF-005 |
| success | request recorded | refund-request--sent.png | REQ-REF-004 |

## Actions and navigation
| Action | Result | Requirement |
| --- | --- | --- |
| Submit request | records the refund request, then opens the order's refund requests | REQ-REF-004, REQ-REF-007, REQ-REF-008 |

## Text keys
| Key | Text shown | Notes (plural, variables, max length) |
| --- | --- | --- |
| refund.payout_time | Usually takes 5-10 days | |
| refund.comment.label | Tell us more (optional) | counter {n}/280 |
