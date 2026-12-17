SET SQLBLANKLINES ON
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

DECLARE
    v_total NUMBER;
    v_report NUMBER;

    PROCEDURE check_value(
        p_name VARCHAR2,
        p_actual NUMBER,
        p_expected NUMBER
    ) IS
    BEGIN
        IF p_actual IS NULL OR p_actual != p_expected THEN
            RAISE_APPLICATION_ERROR(
                -20070, p_name || ' validation failed'
            );
        END IF;

        DBMS_OUTPUT.PUT_LINE(
            'PASS: ' || p_name || ' = ' || p_actual
        );
    END;
BEGIN
    SELECT SUM(revenue)
    INTO v_total
    FROM fact_sales;

    SELECT COUNT(*) INTO v_report
    FROM (
        SELECT d.month_key
        FROM fact_sales f
        JOIN dim_date d ON d.date_key = f.date_key
        GROUP BY d.month_key
    );

    check_value('R01 monthly periods', v_report, 36);

    SELECT COUNT(*) INTO v_report
    FROM (
        SELECT product_key
        FROM (
            SELECT
                p.product_key,
                ROW_NUMBER() OVER (
                    ORDER BY SUM(f.quantity) DESC, p.product_key
                ) AS sales_rank
            FROM fact_sales f
            JOIN dim_product p
                ON p.product_key = f.product_key
            WHERE p.unit_id = 1
            GROUP BY p.product_key
        )
        WHERE sales_rank <= 10
    );

    check_value('R02 ranked products', v_report, 10);

    SELECT COUNT(*) INTO v_report
    FROM (
        SELECT store_key
        FROM fact_sales
        GROUP BY store_key
    );

    check_value('R03 stores', v_report, 6);

    SELECT SUM(store_revenue) INTO v_report
    FROM (
        SELECT store_key,
               SUM(revenue) AS store_revenue
        FROM fact_sales
        GROUP BY store_key
    );

    check_value('R03 revenue reconciliation', v_report, v_total);

    SELECT COUNT(*) INTO v_report
    FROM (
        SELECT p.category_id
        FROM fact_sales f
        JOIN dim_product p
            ON p.product_key = f.product_key
        GROUP BY p.category_id
    );

    check_value('R04 categories', v_report, 6);

    SELECT SUM(category_revenue) INTO v_report
    FROM (
        SELECT
            p.category_id,
            SUM(f.revenue) AS category_revenue
        FROM fact_sales f
        JOIN dim_product p
            ON p.product_key = f.product_key
        GROUP BY p.category_id
    );

    check_value('R04 revenue reconciliation', v_report, v_total);

    SELECT MAX(cumulative_revenue) INTO v_report
    FROM (
        SELECT
            d.month_key,
            SUM(SUM(f.revenue)) OVER (
                ORDER BY d.month_key
                ROWS BETWEEN UNBOUNDED PRECEDING
                AND CURRENT ROW
            ) AS cumulative_revenue
        FROM fact_sales f
        JOIN dim_date d
            ON d.date_key = f.date_key
        GROUP BY d.month_key
    );

    check_value('R05 final cumulative revenue', v_report, v_total);

END;
/

PROMPT === ANALYTICAL REPORT VALIDATION: PASS ===
