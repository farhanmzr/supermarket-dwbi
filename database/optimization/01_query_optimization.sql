SET SQLBLANKLINES ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 200
SET TIMING ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

COLUMN plan_table_output FORMAT A180

DELETE FROM plan_table
WHERE statement_id IN ('OPT_BEFORE', 'OPT_AFTER');

PROMPT === BEFORE OPTIMIZATION ===

EXPLAIN PLAN SET STATEMENT_ID = 'OPT_BEFORE' FOR
SELECT
    s.city_name,
    p.category_name,
    COUNT(DISTINCT f.sale_id) AS transactions,
    SUM(f.revenue) AS total_revenue
FROM fact_sales f
JOIN dim_store s
    ON s.store_key = f.store_key
JOIN dim_product p
    ON p.product_key = f.product_key
WHERE TRUNC(f.date_key / 10000) = 2025
GROUP BY s.city_name, p.category_name
ORDER BY total_revenue DESC;

SELECT *
FROM TABLE(DBMS_XPLAN.DISPLAY(
    'PLAN_TABLE', 'OPT_BEFORE',
    'TYPICAL +PARTITION +PREDICATE'
));

PROMPT === AFTER OPTIMIZATION ===

EXPLAIN PLAN SET STATEMENT_ID = 'OPT_AFTER' FOR
SELECT
    s.city_name,
    p.category_name,
    COUNT(DISTINCT f.sale_id) AS transactions,
    SUM(f.revenue) AS total_revenue
FROM fact_sales f
JOIN dim_store s
    ON s.store_key = f.store_key
JOIN dim_product p
    ON p.product_key = f.product_key
WHERE f.date_key BETWEEN 20250101 AND 20251231
GROUP BY s.city_name, p.category_name
ORDER BY total_revenue DESC;

SELECT *
FROM TABLE(DBMS_XPLAN.DISPLAY(
    'PLAN_TABLE', 'OPT_AFTER',
    'TYPICAL +PARTITION +PREDICATE'
));

PROMPT === OPTIMIZER ESTIMATED COST ===

SELECT statement_id,
       cost,
       cardinality
FROM plan_table
WHERE statement_id IN ('OPT_BEFORE', 'OPT_AFTER')
AND id = 0
ORDER BY statement_id DESC;

PROMPT === PARTITION ACCESS COMPARISON ===

SELECT statement_id,
       operation,
       options,
       partition_start,
       partition_stop
FROM plan_table
WHERE statement_id IN ('OPT_BEFORE', 'OPT_AFTER')
AND operation LIKE 'PARTITION%'
ORDER BY statement_id, id;

PROMPT === EXECUTING ORIGINAL QUERY ===

SELECT
    s.city_name,
    p.category_name,
    COUNT(DISTINCT f.sale_id) AS transactions,
    SUM(f.revenue) AS total_revenue
FROM fact_sales f
JOIN dim_store s
    ON s.store_key = f.store_key
JOIN dim_product p
    ON p.product_key = f.product_key
WHERE TRUNC(f.date_key / 10000) = 2025
GROUP BY s.city_name, p.category_name
ORDER BY total_revenue DESC;

PROMPT === EXECUTING OPTIMIZED QUERY ===

SELECT
    s.city_name,
    p.category_name,
    COUNT(DISTINCT f.sale_id) AS transactions,
    SUM(f.revenue) AS total_revenue
FROM fact_sales f
JOIN dim_store s
    ON s.store_key = f.store_key
JOIN dim_product p
    ON p.product_key = f.product_key
WHERE f.date_key BETWEEN 20250101 AND 20251231
GROUP BY s.city_name, p.category_name
ORDER BY total_revenue DESC;

PROMPT === QUERY EQUIVALENCE VALIDATION ===

DECLARE
    v_diff NUMBER;
BEGIN
    WITH baseline AS (
        SELECT
            s.city_name,
            p.category_name,
            COUNT(DISTINCT f.sale_id) AS transactions,
            SUM(f.revenue) AS revenue
        FROM fact_sales f
        JOIN dim_store s
            ON s.store_key = f.store_key
        JOIN dim_product p
            ON p.product_key = f.product_key
        WHERE TRUNC(f.date_key / 10000) = 2025
        GROUP BY s.city_name, p.category_name
    ),
    optimized AS (
        SELECT
            s.city_name,
            p.category_name,
            COUNT(DISTINCT f.sale_id) AS transactions,
            SUM(f.revenue) AS revenue
        FROM fact_sales f
        JOIN dim_store s
            ON s.store_key = f.store_key
        JOIN dim_product p
            ON p.product_key = f.product_key
        WHERE f.date_key BETWEEN 20250101 AND 20251231
        GROUP BY s.city_name, p.category_name
    )
    SELECT COUNT(*) INTO v_diff
    FROM baseline b
    FULL OUTER JOIN optimized o
        ON b.city_name = o.city_name
       AND b.category_name = o.category_name
    WHERE b.city_name IS NULL
       OR o.city_name IS NULL
       OR b.transactions != o.transactions
       OR b.revenue != o.revenue;

    IF v_diff != 0 THEN
        RAISE_APPLICATION_ERROR(
            -20060, 'Query results are different'
        );
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        'PASS: Different result rows = ' || v_diff
    );
END;
/

PROMPT === QUERY EQUIVALENCE: PASS ===

SET TIMING OFF
