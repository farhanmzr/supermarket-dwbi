SET LINESIZE 200
SET PAGESIZE 200
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
COLUMN plan_table_output FORMAT A180

SELECT table_name, partitioning_type, partition_count
FROM user_part_tables
WHERE table_name IN ('DIM_DATE', 'FACT_SALES')
ORDER BY table_name;

SELECT table_name, partition_name, partition_position
FROM user_tab_partitions
WHERE table_name IN ('DIM_DATE', 'FACT_SALES')
ORDER BY table_name, partition_position;

SELECT 'BEFORE 2024' AS sales_period, COUNT(*) AS fact_rows FROM fact_sales PARTITION (fs_before_2024)
UNION ALL SELECT '2024', COUNT(*) FROM fact_sales PARTITION (fs_2024)
UNION ALL SELECT '2025', COUNT(*) FROM fact_sales PARTITION (fs_2025)
UNION ALL SELECT '2026', COUNT(*) FROM fact_sales PARTITION (fs_2026)
UNION ALL SELECT 'FUTURE', COUNT(*) FROM fact_sales PARTITION (fs_future);

DELETE FROM plan_table WHERE statement_id IN ('FACT_PRUNE', 'DATE_PRUNE');

EXPLAIN PLAN SET STATEMENT_ID = 'FACT_PRUNE' FOR
SELECT /*+ FULL(f) */ SUM(f.revenue)
FROM fact_sales f
WHERE f.date_key BETWEEN 20250101 AND 20251231;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'FACT_PRUNE', 'TYPICAL +PARTITION'));

SELECT SUM(revenue) AS revenue_2025
FROM fact_sales
WHERE date_key BETWEEN 20250101 AND 20251231;

EXPLAIN PLAN SET STATEMENT_ID = 'DATE_PRUNE' FOR
SELECT /*+ FULL(d) */ COUNT(*)
FROM dim_date d
WHERE d.date_key BETWEEN 20250101 AND 20251231;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY('PLAN_TABLE', 'DATE_PRUNE', 'TYPICAL +PARTITION'));

SELECT COUNT(*) AS calendar_days_2025
FROM dim_date
WHERE date_key BETWEEN 20250101 AND 20251231;

-- A single partition should cover 2025 in each table.
SELECT statement_id, operation, options, partition_start, partition_stop
FROM plan_table
WHERE statement_id IN ('FACT_PRUNE', 'DATE_PRUNE')
  AND operation LIKE 'PARTITION%'
ORDER BY statement_id, id;
