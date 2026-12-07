--@@ list_products
SELECT p.id, p.category_id, c.name AS category_name, p.name, p.price, p.photo_path,
       p.is_available, p.is_catering_package,
       (SELECT COUNT(*) FROM product_variants v WHERE v.product_id = p.id AND v.is_active = 1) AS variant_count
FROM products p JOIN categories c ON c.id = p.category_id
WHERE p.is_active = 1
  AND (?1 IS NULL OR p.category_id = ?1)
  AND (?2 IS NULL OR instr(lower(p.name), lower(?2)) > 0)
ORDER BY c.sort_order, c.name, p.name;
--@@ product_has_history
SELECT (EXISTS (SELECT 1 FROM order_items WHERE product_id = ?1)
     OR EXISTS (SELECT 1 FROM catering_items WHERE product_id = ?1)) AS has_history;
