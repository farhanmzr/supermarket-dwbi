SET SQLBLANKLINES ON
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 200
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

COLUMN plan_table_output FORMAT A180

PROMPT === Partitioned table definitions ===

SELECT table_name,
       partitioning_type,
       partition_count
FROM user_part_tables
WHERE table_name IN ('DIM_DATE', 'FACT_SALES')
ORDER BY table_name;

SELECT table_name,
       partition_name,
       partition_position
FROM user_tab_partitions
WHERE table_name IN ('DIM_DATE', 'FACT_SALES')
ORDER BY table_name, partition_position;

PROMPT === Fact rows by partition ===

SELECT 'BEFORE 2024' AS sales_period,
       COUNT(*) AS fact_rows
FROM fact_sales PARTITION (fs_before_2024)
UNION ALL
SELECT '2024', COUNT(*)
FROM fact_sales PARTITION (fs_2024)
UNION ALL
SELECT '2025', COUNT(*)
FROM fact_sales PARTITION (fs_2025)
UNION ALL
SELECT '2026', COUNT(*)
FROM fact_sales PARTITION (fs_2026)
UNION ALL
SELECT 'FUTURE', COUNT(*)
FROM fact_sales PARTITION (fs_future);

PROMPT === FACT_SALES partition pruning ===

DELETE FROM plan_table
WHERE statement_id IN ('FACT_PRUNE', 'DATE_PRUNE');

EXPLAIN PLAN SET STATEMENT_ID = 'FACT_PRUNE' FOR
SELECT /*+ FULL(f) */ SUM(f.revenue)
FROM fact_sales f
WHERE f.date_key BETWEEN 20250101 AND 20251231;

SELECT *
FROM TABLE(DBMS_XPLAN.DISPLAY(
    'PLAN_TABLE', 'FACT_PRUNE', 'TYPICAL +PARTITION'
));

SELECT SUM(revenue) AS revenue_2025
FROM fact_sales
WHERE date_key BETWEEN 20250101 AND 20251231;

PROMPT === DIM_DATE partition pruning ===

EXPLAIN PLAN SET STATEMENT_ID = 'DATE_PRUNE' FOR
SELECT /*+ FULL(d) */ COUNT(*)
FROM dim_date d
WHERE d.date_key BETWEEN 20250101 AND 20251231;

SELECT *
FROM TABLE(DBMS_XPLAN.DISPLAY(
    'PLAN_TABLE', 'DATE_PRUNE', 'TYPICAL +PARTITION'
));

SELECT COUNT(*) AS calendar_days_2025
FROM dim_date
WHERE date_key BETWEEN 20250101 AND 20251231;

PROMPT === Checking partition access ===

SELECT statement_id,
       operation,
       options,
       partition_start,
       partition_stop
FROM plan_table
WHERE statement_id IN ('FACT_PRUNE', 'DATE_PRUNE')
AND operation LIKE 'PARTITION%'
ORDER BY statement_id, id;

DECLARE
    v_fact NUMBER;
    v_date NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_fact
    FROM plan_table
    WHERE statement_id = 'FACT_PRUNE'
      AND partition_start = '3'
      AND partition_stop = '3';

    SELECT COUNT(*) INTO v_date
    FROM plan_table
    WHERE statement_id = 'DATE_PRUNE'
      AND partition_start = '3'
      AND partition_stop = '3';

    IF v_fact = 0 OR v_date = 0 THEN
        RAISE_APPLICATION_ERROR(
            -20050, 'Expected partition pruning not found'
        );
    END IF;

    DBMS_OUTPUT.PUT_LINE('PASS: FACT_SALES partition pruning');
    DBMS_OUTPUT.PUT_LINE('PASS: DIM_DATE partition pruning');
END;
/

PROMPT === PARTITION VALIDATION: PASS ===
