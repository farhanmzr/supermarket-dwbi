SET LINESIZE 180
SET PAGESIZE 100
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

SELECT table_name FROM user_tables ORDER BY table_name;

SELECT table_name, constraint_name, constraint_type, status, validated
FROM user_constraints
ORDER BY table_name, constraint_type;

SELECT (SELECT COUNT(*) FROM product) AS products,
       (SELECT COUNT(*) FROM customer) AS customers,
       (SELECT COUNT(*) FROM sale) AS transactions,
       (SELECT COUNT(*) FROM sale_item) AS sale_items,
       (SELECT SUM(ROUND(quantity * unit_price, 2)) FROM sale_item) AS total_revenue
FROM dual;

-- Each sale needs at least one item and each product needs a supplier.
SELECT COUNT(*) AS sales_without_items
FROM sale s
WHERE NOT EXISTS (SELECT 1 FROM sale_item si WHERE si.sale_id = s.sale_id);

SELECT COUNT(*) AS products_without_suppliers
FROM product p
WHERE NOT EXISTS (SELECT 1 FROM product_supplier ps WHERE ps.product_id = p.product_id);

SELECT s.sale_id, TO_CHAR(s.sale_date, 'YYYY-MM-DD') AS sale_date,
       st.store_name, p.product_name, si.quantity, si.unit_price,
       ROUND(si.quantity * si.unit_price, 2) AS revenue
FROM sale s
JOIN store st ON st.store_id = s.store_id
JOIN sale_item si ON si.sale_id = s.sale_id
JOIN product p ON p.product_id = si.product_id
ORDER BY s.sale_id, p.product_id
FETCH FIRST 20 ROWS ONLY;

SELECT COUNT(*) AS total_transactions,
       TO_CHAR(MIN(sale_date), 'YYYY-MM-DD') AS first_sale,
       TO_CHAR(MAX(sale_date), 'YYYY-MM-DD') AS last_sale
FROM sale;

SELECT st.store_name, COUNT(DISTINCT s.sale_id) AS transactions,
       SUM(ROUND(si.quantity * si.unit_price, 2)) AS revenue
FROM store st
JOIN sale s ON s.store_id = st.store_id
JOIN sale_item si ON si.sale_id = s.sale_id
GROUP BY st.store_name
ORDER BY revenue DESC;
