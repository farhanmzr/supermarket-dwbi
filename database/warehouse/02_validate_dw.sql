SET SQLBLANKLINES ON
SET SERVEROUTPUT ON
SET LINESIZE 180
SET PAGESIZE 100
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

PROMPT === DATA WAREHOUSE VALIDATION ===

DECLARE
    v_count NUMBER;
    v_source NUMBER;
    v_target NUMBER;

    PROCEDURE check_value (
        p_name VARCHAR2,
        p_actual NUMBER,
        p_expected NUMBER
    ) IS
    BEGIN
        IF p_actual IS NULL OR p_actual != p_expected THEN
            RAISE_APPLICATION_ERROR(
                -20012,
                p_name || ': expected ' || p_expected
                || ', got ' || NVL(TO_CHAR(p_actual), 'NULL')
            );
        END IF;

        DBMS_OUTPUT.PUT_LINE(
            'PASS: ' || p_name || ' = ' || p_actual
        );
    END;

    PROCEDURE check_count (
        p_table VARCHAR2,
        p_expected NUMBER
    ) IS
        v_rows NUMBER;
    BEGIN
        EXECUTE IMMEDIATE
            'SELECT COUNT(*) FROM ' || p_table
            INTO v_rows;

        check_value(p_table, v_rows, p_expected);
    END;

BEGIN
    SELECT COUNT(*) INTO v_count
    FROM user_tables
    WHERE table_name IN (
        'DIM_DATE', 'DIM_PRODUCT', 'DIM_CUSTOMER',
        'DIM_STORE', 'DIM_EMPLOYEE', 'FACT_SALES'
    );
    check_value('DW tables', v_count, 6);

    check_count('DIM_DATE', 1096);
    check_count('DIM_PRODUCT', 120);
    check_count('DIM_CUSTOMER', 300);
    check_count('DIM_STORE', 6);
    check_count('DIM_EMPLOYEE', 30);
    check_count('FACT_SALES', 36000);

    SELECT COUNT(*)
    INTO v_count
    FROM user_constraints
    WHERE constraint_type = 'P';

    check_value('Primary keys', v_count, 6);

    SELECT COUNT(*)
    INTO v_count
    FROM user_constraints
    WHERE constraint_type = 'R';

    check_value('Foreign keys', v_count, 5);

    SELECT COUNT(*)
    INTO v_count
    FROM user_constraints
    WHERE status != 'ENABLED'
       OR validated != 'VALIDATED';

    check_value('Invalid constraints', v_count, 0);

    SELECT COUNT(*)
    INTO v_count
    FROM user_tables
    WHERE partitioned = 'YES';

    check_value('Partitioned tables', v_count, 2);

    SELECT COUNT(*)
    INTO v_count
    FROM user_tab_partitions;

    check_value('Total table partitions', v_count, 10);

    SELECT COUNT(*)
    INTO v_count
    FROM user_objects
    WHERE status = 'INVALID';

    check_value('Invalid objects', v_count, 0);

    SELECT COUNT(*)
    INTO v_source
    FROM supermarket_oltp.sale_item;

    SELECT COUNT(*)
    INTO v_target
    FROM fact_sales;

    check_value('OLTP-DW row count match', v_target, v_source);

    SELECT NVL(SUM(ROUND(quantity * unit_price, 2)), 0)
    INTO v_source
    FROM supermarket_oltp.sale_item;

    SELECT NVL(SUM(revenue), 0)
    INTO v_target
    FROM fact_sales;

    check_value('OLTP-DW revenue match', v_target, v_source);

    SELECT COUNT(*)
    INTO v_count
    FROM (
        SELECT
            sale_id, product_key, date_key,
            customer_key, store_key, employee_key,
            quantity, unit_price, revenue
        FROM v_source_sales

        MINUS

        SELECT
            sale_id, product_key, date_key,
            customer_key, store_key, employee_key,
            quantity, unit_price, revenue
        FROM fact_sales
    );

    check_value('Missing or changed facts', v_count, 0);

    SELECT COUNT(*)
    INTO v_count
    FROM (
        SELECT
            sale_id, product_key, date_key,
            customer_key, store_key, employee_key,
            quantity, unit_price, revenue
        FROM fact_sales

        MINUS

        SELECT
            sale_id, product_key, date_key,
            customer_key, store_key, employee_key,
            quantity, unit_price, revenue
        FROM v_source_sales
    );

    check_value('Unexpected fact records', v_count, 0);

    SELECT COUNT(*)
    INTO v_count
    FROM fact_sales
    WHERE revenue != ROUND(quantity * unit_price, 2);

    check_value('Invalid revenue calculations', v_count, 0);

END;
/

PROMPT === Revenue reconciliation ===

SELECT
    'OLTP' AS data_source,
    COUNT(*) AS records,
    SUM(ROUND(quantity * unit_price, 2)) AS total_revenue
FROM supermarket_oltp.sale_item

UNION ALL

SELECT
    'DW',
    COUNT(*),
    SUM(revenue)
FROM fact_sales;

PROMPT === Annual revenue ===

SELECT
    d.year_number,
    COUNT(*) AS fact_records,
    SUM(f.revenue) AS revenue
FROM fact_sales f
JOIN dim_date d
    ON d.date_key = f.date_key
GROUP BY d.year_number
ORDER BY d.year_number;

PROMPT === Revenue by store ===

SELECT
    s.store_name,
    COUNT(DISTINCT f.sale_id) AS transactions,
    SUM(f.revenue) AS revenue
FROM fact_sales f
JOIN dim_store s
    ON s.store_key = f.store_key
GROUP BY s.store_name
ORDER BY revenue DESC;

PROMPT === Data Warehouse partition definitions ===

SELECT table_name,
       partition_name,
       partition_position
FROM user_tab_partitions
ORDER BY table_name, partition_position;

PROMPT === DW VALIDATION: PASS ===
