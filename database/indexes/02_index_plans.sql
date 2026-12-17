SET SQLBLANKLINES ON
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 200
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

COLUMN plan_table_output FORMAT A180

DELETE FROM plan_table
WHERE statement_id IN (
    'STORE_FULL', 'STORE_AUTO', 'STORE_INDEX',
    'EMP_FULL', 'EMP_AUTO', 'EMP_INDEX'
);

PROMPT === STORE QUERY: BASELINE FULL SCAN ===

EXPLAIN PLAN SET STATEMENT_ID = 'STORE_FULL' FOR
SELECT /*+ FULL(f) */ COUNT(*)
FROM fact_sales f
WHERE f.store_key = 1;

SELECT *
FROM TABLE(DBMS_XPLAN.DISPLAY(
    'PLAN_TABLE', 'STORE_FULL', 'TYPICAL +PARTITION'
));

PROMPT === STORE QUERY: OPTIMIZER CHOICE ===

EXPLAIN PLAN SET STATEMENT_ID = 'STORE_AUTO' FOR
SELECT COUNT(*)
FROM fact_sales f
WHERE f.store_key = 1;

SELECT *
FROM TABLE(DBMS_XPLAN.DISPLAY(
    'PLAN_TABLE', 'STORE_AUTO', 'TYPICAL +PARTITION'
));

PROMPT === STORE QUERY: BITMAP INDEX ===

EXPLAIN PLAN SET STATEMENT_ID = 'STORE_INDEX' FOR
SELECT /*+ INDEX(f ix_fs_store) */ COUNT(*)
FROM fact_sales f
WHERE f.store_key = 1;

SELECT *
FROM TABLE(DBMS_XPLAN.DISPLAY(
    'PLAN_TABLE', 'STORE_INDEX', 'TYPICAL +PARTITION'
));

SELECT /*+ INDEX(f ix_fs_store) */
       COUNT(*) AS store_sale_items
FROM fact_sales f
WHERE f.store_key = 1;

PROMPT === EMPLOYEE QUERY: BASELINE FULL SCAN ===

EXPLAIN PLAN SET STATEMENT_ID = 'EMP_FULL' FOR
SELECT /*+ FULL(f) */ COUNT(*)
FROM fact_sales f
WHERE f.employee_key = 1;

SELECT *
FROM TABLE(DBMS_XPLAN.DISPLAY(
    'PLAN_TABLE', 'EMP_FULL', 'TYPICAL +PARTITION'
));

PROMPT === EMPLOYEE QUERY: OPTIMIZER CHOICE ===

EXPLAIN PLAN SET STATEMENT_ID = 'EMP_AUTO' FOR
SELECT COUNT(*)
FROM fact_sales f
WHERE f.employee_key = 1;

SELECT *
FROM TABLE(DBMS_XPLAN.DISPLAY(
    'PLAN_TABLE', 'EMP_AUTO', 'TYPICAL +PARTITION'
));

PROMPT === EMPLOYEE QUERY: BITMAP INDEX ===

EXPLAIN PLAN SET STATEMENT_ID = 'EMP_INDEX' FOR
SELECT /*+ INDEX(f ix_fs_employee) */ COUNT(*)
FROM fact_sales f
WHERE f.employee_key = 1;

SELECT *
FROM TABLE(DBMS_XPLAN.DISPLAY(
    'PLAN_TABLE', 'EMP_INDEX', 'TYPICAL +PARTITION'
));

SELECT /*+ INDEX(f ix_fs_employee) */
       COUNT(*) AS employee_sale_items
FROM fact_sales f
WHERE f.employee_key = 1;

PROMPT === ESTIMATED COST COMPARISON ===

SELECT statement_id, cost
FROM plan_table
WHERE statement_id IN (
    'STORE_FULL', 'STORE_AUTO', 'STORE_INDEX',
    'EMP_FULL', 'EMP_AUTO', 'EMP_INDEX'
)
AND id = 0
ORDER BY statement_id;

PROMPT === INDEX USAGE IN EXPLAINED PLANS ===

SELECT statement_id, operation, options, object_name
FROM plan_table
WHERE statement_id IN (
    'STORE_AUTO', 'STORE_INDEX',
    'EMP_AUTO', 'EMP_INDEX'
)
AND object_name IN ('IX_FS_STORE', 'IX_FS_EMPLOYEE')
ORDER BY statement_id, id;

DECLARE
    v_store NUMBER;
    v_employee NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_store
    FROM plan_table
    WHERE statement_id = 'STORE_INDEX'
      AND object_name = 'IX_FS_STORE';

    SELECT COUNT(*) INTO v_employee
    FROM plan_table
    WHERE statement_id = 'EMP_INDEX'
      AND object_name = 'IX_FS_EMPLOYEE';

    IF v_store = 0 OR v_employee = 0 THEN
        RAISE_APPLICATION_ERROR(-20032, 'Expected index not found in plan');
    END IF;

    DBMS_OUTPUT.PUT_LINE('PASS: Store index found in plan');
    DBMS_OUTPUT.PUT_LINE('PASS: Employee index found in plan');
END;
/

PROMPT === INDEX PLAN VALIDATION: PASS ===
