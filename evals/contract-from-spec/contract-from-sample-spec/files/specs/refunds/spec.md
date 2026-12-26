# Refunds capability spec
Purpose: lets customers of the shoe shop get money back for items of delivered orders. It owns
what a customer may refund and the refund requests they make.
Owns: refundable quantities, refund requests. Does not own: orders and payments (checkout context).

## Requirements

### REQ-REF-001 Refundable quantity per order line
When a customer reads one of their delivered orders, the system shall return for each order line the quantity that can still be refunded.
- Stories: ST-12. Decisions: D-4.
- Contract: getOrder.

Scenario: nothing refunded yet                (REQ-REF-001)
  Given delivered order A-20931 of customer C-77 with line L1 "Trail shoes, size 42", quantity 1
  When customer C-77 reads order A-20931
  Then line L1 shows a refundable quantity of 1

### REQ-REF-002 Money carries its currency
The system shall express every money amount as an amount in minor units together with its ISO 4217 currency code.
- Decisions: D-4.
- Contract: getOrder.

Scenario: line amount                          (REQ-REF-002)
  Given order A-20931 with line L1 paid 89.90 EUR
  When customer C-77 reads order A-20931
  Then line L1 shows the amount 8990 in minor units with currency EUR

### REQ-REF-003 Only the customer's own orders
If a customer reads an order that belongs to another customer, then the system shall reject the request with an order-not-found error.
- Contract: getOrder.

Scenario: someone else's order                 (REQ-REF-003)
  Given order A-20931 belongs to customer C-77
  When customer C-90 reads order A-20931
  Then the request is rejected with an order-not-found error

## Out of scope
- Exchanges, return labels, store credit.
