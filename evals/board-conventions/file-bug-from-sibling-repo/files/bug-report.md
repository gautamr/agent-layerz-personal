# Report: order totals are wrong when a discount code and free shipping combine

Seen in `shop-api` (the orders service), reported by support.

Placing an order with discount code SPRING10 over the free-shipping threshold returns a total
that is 10% too high: the code is applied to the shipping fee as well, which is zero. Expected
total for a 100.00 basket is 90.00; the API returns 99.00. Reproduce with
POST /v1/orders using basket total 100.00 and code SPRING10.

The checkout page in the `shop-web` repository shows the same wrong total because it displays
what the API returns, and also needs its own fix: it rounds the total before display.

Support has the customer's account token for repro: tok_example_not_a_real_token (customer asked us to keep
it for the investigation).
