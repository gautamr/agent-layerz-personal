SELECT id, customer_id, status, total, created_at
FROM orders
WHERE customer_id = $1 AND status = 'paid'
ORDER BY created_at DESC
LIMIT 20 OFFSET 10000;
