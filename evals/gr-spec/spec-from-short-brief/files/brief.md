# Brief: refund requests

From: product lead. For: engineering. Date: 2026-12-02.

## The problem

Customers of our online shoe shop who want money back today email support, and support refunds
them by hand in the payment provider's dashboard. It is slow, we lose track of requests, and
customers keep asking where their money is.

## What we want

- A customer can ask for a refund for items from an order that has been delivered, from the
  order page in the app or on the website.
- Partial refunds are fine: the customer picks which items and how many of each, for example one
  pair out of an order of two pairs. They cannot ask for more than they bought.
- The customer picks a reason and can add a comment.
- Customers should only be able to ask within a few weeks of delivery, not months later.
- Bigger refunds need someone to approve them before the money goes back. Small ones can go
  straight through.
- The money goes back to the payment method the customer used.
- The customer can see where their request is: requested, waiting for approval, approved,
  rejected, refunded.

## Not now

- Exchanges for another size.
- Return shipping labels.
- Store credit instead of money.

## How we will know it works

Fewer "where is my refund" emails to support, and refunds that need no approval paid out the
same day.
