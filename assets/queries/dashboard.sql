-- Query dashboard. Dipisah baris "--@@ nama". Parameter posisi ?1, ?2.
-- ?1/?2 untuk kolom waktu = batas UTC ISO-8601 [?1, ?2); untuk expenses = tanggal lokal YYYY-MM-DD (inklusif).
--@@ sales_by_method
SELECT p.method AS method, COALESCE(SUM(p.amount), 0) AS total
FROM payments p JOIN transactions t ON t.id = p.transaction_id
WHERE t.status = 'completed' AND t.completed_at >= ?1 AND t.completed_at < ?2
GROUP BY p.method;
--@@ paid_order_count
SELECT COUNT(*) AS n FROM orders WHERE status = 'paid' AND closed_at >= ?1 AND closed_at < ?2;
--@@ open_order_count
SELECT COUNT(*) AS n FROM orders WHERE status = 'open';
--@@ catering_active_count
SELECT COUNT(*) AS n FROM catering_orders WHERE status NOT IN ('done', 'cancelled');
--@@ catering_received
SELECT COALESCE(SUM(amount), 0) AS total FROM catering_payments WHERE paid_at >= ?1 AND paid_at < ?2;
--@@ expenses_total
SELECT COALESCE(SUM(amount), 0) AS total FROM expenses WHERE expense_date >= ?1 AND expense_date <= ?2;
--@@ top_products
SELECT MAX(oi.name_snapshot) AS name, SUM(a.qty) AS qty
FROM order_item_allocations a
JOIN order_items oi ON oi.id = a.order_item_id
JOIN transactions t ON t.id = a.transaction_id
WHERE t.status = 'completed' AND t.completed_at >= ?1 AND t.completed_at < ?2
GROUP BY oi.product_id
ORDER BY qty DESC, name
LIMIT 5;
