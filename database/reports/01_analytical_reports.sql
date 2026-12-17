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

PROMPT ========================================
PROMPT R01 - MONTHLY SALES REVENUE
PROMPT ========================================

SELECT
    d.month_key,
    d.year_number,
    d.month_number,
    SUM(f.revenue) AS monthly_revenue,
    COUNT(DISTINCT f.sale_id) AS transactions
FROM fact_sales f
JOIN dim_date d
    ON d.date_key = f.date_key
GROUP BY
    d.month_key,
    d.year_number,
    d.month_number
ORDER BY d.month_key;

PROMPT ========================================
PROMPT R02 - TOP 10 BEST-SELLING PRODUCTS
PROMPT ========================================

WITH product_sales AS (
    SELECT
        p.product_key,
        p.product_name,
        SUM(f.quantity) AS quantity_sold,
        SUM(f.revenue) AS revenue
    FROM fact_sales f
    JOIN dim_product p
        ON p.product_key = f.product_key
    WHERE p.unit_id = 1
    GROUP BY p.product_key, p.product_name
),
ranked_products AS (
    SELECT
        product_key,
        product_name,
        quantity_sold,
        revenue,
        ROW_NUMBER() OVER (
            ORDER BY quantity_sold DESC, product_key
        ) AS sales_rank
    FROM product_sales
)
SELECT
    sales_rank,
    product_name,
    quantity_sold,
    revenue
FROM ranked_products
WHERE sales_rank <= 10
ORDER BY sales_rank;

PROMPT ========================================
PROMPT R03 - REVENUE BY STORE
PROMPT ========================================

SELECT
    s.store_name,
    s.city_name,
    COUNT(DISTINCT f.sale_id) AS transactions,
    COUNT(*) AS sale_items,
    SUM(f.revenue) AS total_revenue,
    ROUND(
        SUM(f.revenue)
        / NULLIF(COUNT(DISTINCT f.sale_id), 0),
        2
    ) AS average_transaction
FROM fact_sales f
JOIN dim_store s
    ON s.store_key = f.store_key
GROUP BY
    s.store_key,
    s.store_name,
    s.city_name
ORDER BY total_revenue DESC;

PROMPT ========================================
PROMPT R04 - CATEGORY REVENUE DISTRIBUTION
PROMPT ========================================

SELECT
    p.category_name,
    SUM(f.revenue) AS category_revenue,
    ROUND(
        100 * SUM(f.revenue)
        / NULLIF(SUM(SUM(f.revenue)) OVER (), 0),
        2
    ) AS revenue_percentage
FROM fact_sales f
JOIN dim_product p
    ON p.product_key = f.product_key
GROUP BY p.category_id, p.category_name
ORDER BY category_revenue DESC;

PROMPT ========================================
PROMPT R05 - CUMULATIVE MONTHLY REVENUE
PROMPT ========================================

WITH monthly_sales AS (
    SELECT
        d.month_key,
        SUM(f.revenue) AS monthly_revenue
    FROM fact_sales f
    JOIN dim_date d
        ON d.date_key = f.date_key
    GROUP BY d.month_key
)
SELECT
    month_key,
    monthly_revenue,
    SUM(monthly_revenue) OVER (
        ORDER BY month_key
        ROWS BETWEEN UNBOUNDED PRECEDING
        AND CURRENT ROW
    ) AS cumulative_revenue
FROM monthly_sales
ORDER BY month_key;

PROMPT === ALL FIVE ANALYTICAL REPORTS EXECUTED ===
