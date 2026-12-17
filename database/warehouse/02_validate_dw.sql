SET SQLBLANKLINES ON
SET LINESIZE 180
SET PAGESIZE 100
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

SELECT 'DIM_DATE' AS table_name, COUNT(*) AS records FROM dim_date
UNION ALL SELECT 'DIM_PRODUCT', COUNT(*) FROM dim_product
UNION ALL SELECT 'DIM_CUSTOMER', COUNT(*) FROM dim_customer
UNION ALL SELECT 'DIM_STORE', COUNT(*) FROM dim_store
UNION ALL SELECT 'DIM_EMPLOYEE', COUNT(*) FROM dim_employee
UNION ALL SELECT 'FACT_SALES', COUNT(*) FROM fact_sales;

SELECT constraint_type, status, validated, COUNT(*) AS constraints_count
FROM user_constraints
WHERE constraint_type IN ('P', 'R')
GROUP BY constraint_type, status, validated;

SELECT object_name, object_type FROM user_objects WHERE status = 'INVALID';

SELECT 'OLTP' AS data_source, COUNT(*) AS records,
       SUM(ROUND(quantity * unit_price, 2)) AS revenue
FROM supermarket_oltp.sale_item
UNION ALL
SELECT 'DW', COUNT(*), SUM(revenue)
FROM fact_sales;

-- Equal totals can hide changes to individual sales. Both counts should be zero.
WITH facts AS (
    SELECT sale_id, product_key, date_key, customer_key, store_key,
           employee_key, quantity, unit_price, revenue
    FROM fact_sales
)
SELECT (SELECT COUNT(*) FROM (SELECT * FROM v_source_sales MINUS SELECT * FROM facts))
           AS missing_or_changed,
       (SELECT COUNT(*) FROM (SELECT * FROM facts MINUS SELECT * FROM v_source_sales))
           AS extra_or_changed
FROM dual;

SELECT d.year_number, COUNT(*) AS fact_records, SUM(f.revenue) AS revenue
FROM fact_sales f
JOIN dim_date d ON d.date_key = f.date_key
GROUP BY d.year_number
ORDER BY d.year_number;

SELECT s.store_name, COUNT(DISTINCT f.sale_id) AS transactions, SUM(f.revenue) AS revenue
FROM fact_sales f
JOIN dim_store s ON s.store_key = f.store_key
GROUP BY s.store_name
ORDER BY revenue DESC;

SELECT table_name, partition_name, partition_position
FROM user_tab_partitions
ORDER BY table_name, partition_position;
