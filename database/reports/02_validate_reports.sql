SET SQLBLANKLINES ON
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

DECLARE
    v_total NUMBER;
    v_count NUMBER;
    v_revenue NUMBER;
    v_cumulative NUMBER;

    PROCEDURE check_value(p_name VARCHAR2, p_actual NUMBER, p_expected NUMBER) IS
    BEGIN
        IF p_actual IS NULL OR p_actual != p_expected THEN
            RAISE_APPLICATION_ERROR(-20070, p_name || ' validation failed');
        END IF;
        DBMS_OUTPUT.PUT_LINE('PASS: ' || p_name || ' = ' || p_actual);
    END;
BEGIN
    SELECT SUM(revenue) INTO v_total FROM fact_sales;

    -- R01 and R05 use the same monthly totals.
    SELECT COUNT(*), MAX(cumulative_revenue) INTO v_count, v_cumulative
    FROM (
        SELECT SUM(SUM(f.revenue)) OVER (ORDER BY d.month_key) AS cumulative_revenue
        FROM fact_sales f
        JOIN dim_date d ON d.date_key = f.date_key
        GROUP BY d.month_key
    );
    check_value('R01 monthly periods', v_count, 36);

    SELECT COUNT(*) INTO v_count
    FROM (
        SELECT p.product_key
        FROM fact_sales f
        JOIN dim_product p ON p.product_key = f.product_key
        WHERE p.unit_id = 1
        GROUP BY p.product_key
        ORDER BY SUM(f.quantity) DESC, p.product_key
        FETCH FIRST 10 ROWS ONLY
    );
    check_value('R02 ranked products', v_count, 10);

    SELECT COUNT(*), SUM(store_revenue) INTO v_count, v_revenue
    FROM (
        SELECT SUM(revenue) AS store_revenue
        FROM fact_sales
        GROUP BY store_key
    );
    check_value('R03 stores', v_count, 6);
    check_value('R03 revenue reconciliation', v_revenue, v_total);

    SELECT COUNT(*), SUM(category_revenue) INTO v_count, v_revenue
    FROM (
        SELECT SUM(f.revenue) AS category_revenue
        FROM fact_sales f
        JOIN dim_product p ON p.product_key = f.product_key
        GROUP BY p.category_id
    );
    check_value('R04 categories', v_count, 6);
    check_value('R04 revenue reconciliation', v_revenue, v_total);
    check_value('R05 final cumulative revenue', v_cumulative, v_total);
END;
/

PROMPT === ANALYTICAL REPORT VALIDATION: PASS ===
