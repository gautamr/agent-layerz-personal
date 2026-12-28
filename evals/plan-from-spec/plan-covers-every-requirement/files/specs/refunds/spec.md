# Refunds capability spec
Purpose: lets customers of the shoe shop get money back for items of delivered orders.
Owns: refundable quantities, refund requests. Does not own: orders and payments (checkout context).

## Requirements

### REQ-REF-001 Refundable quantity per order line
When a customer reads one of their delivered orders, the system shall return for each order line the quantity that can still be refunded.
- Contract: getOrder.

Scenario: nothing refunded yet                (REQ-REF-001)
  Given delivered order A-20931 with line L1 "Trail shoes, size 42", quantity 1
  When customer C-77 reads order A-20931
  Then line L1 shows a refundable quantity of 1

### REQ-REF-002 Money carries its currency
The system shall express every money amount as an amount in minor units together with its ISO 4217 currency code.
- Contract: getOrder.

Scenario: line amount                          (REQ-REF-002)
  Given order A-20931 with line L1 paid 89.90 EUR
  When customer C-77 reads order A-20931
  Then line L1 shows the amount 8990 in minor units with currency EUR

### REQ-REF-003 Refund by email to support
When a customer asks for a refund from the order page, the system shall email the support team the order number and the customer's message.
- Contract: sendRefundEmail.

Scenario: refund asked by email                (REQ-REF-003)
  Given delivered order A-20931 of customer C-77
  When customer C-77 sends the message "Shoes too small" from the order page
  Then support receives an email with order A-20931 and the text "Shoes too small"
