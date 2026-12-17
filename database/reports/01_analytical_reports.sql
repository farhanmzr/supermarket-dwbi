SET SQLBLANKLINES ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

COLUMN product_name FORMAT A25
COLUMN store_name FORMAT A25
COLUMN category_name FORMAT A20
COLUMN city_name FORMAT A20

SELECT d.month_key, d.year_number, d.month_number,
       SUM(f.revenue) AS monthly_revenue, COUNT(DISTINCT f.sale_id) AS transactions
FROM fact_sales f JOIN dim_date d ON d.date_key = f.date_key
GROUP BY d.month_key, d.year_number, d.month_number
ORDER BY d.month_key;

SELECT ROW_NUMBER() OVER (ORDER BY SUM(f.quantity) DESC, p.product_key) AS sales_rank,
       p.product_name, SUM(f.quantity) AS quantity_sold, SUM(f.revenue) AS revenue
FROM fact_sales f JOIN dim_product p ON p.product_key = f.product_key
WHERE p.unit_id = 1
GROUP BY p.product_key, p.product_name
ORDER BY sales_rank
FETCH FIRST 10 ROWS ONLY;

SELECT s.store_name, s.city_name, COUNT(DISTINCT f.sale_id) AS transactions,
       COUNT(*) AS sale_items, SUM(f.revenue) AS total_revenue,
       ROUND(SUM(f.revenue) / COUNT(DISTINCT f.sale_id), 2) AS average_transaction
FROM fact_sales f JOIN dim_store s ON s.store_key = f.store_key
GROUP BY s.store_key, s.store_name, s.city_name
ORDER BY total_revenue DESC;

SELECT p.category_name, SUM(f.revenue) AS category_revenue,
       ROUND(100 * SUM(f.revenue) / NULLIF(SUM(SUM(f.revenue)) OVER (), 0), 2)
           AS revenue_percentage
FROM fact_sales f JOIN dim_product p ON p.product_key = f.product_key
GROUP BY p.category_id, p.category_name
ORDER BY category_revenue DESC;

SELECT d.month_key, SUM(f.revenue) AS monthly_revenue,
       SUM(SUM(f.revenue)) OVER (ORDER BY d.month_key) AS cumulative_revenue
FROM fact_sales f JOIN dim_date d ON d.date_key = f.date_key
GROUP BY d.month_key
ORDER BY d.month_key;
