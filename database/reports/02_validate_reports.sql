SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
DECLARE total NUMBER; n NUMBER; amount NUMBER; cumulative NUMBER;
    PROCEDURE check_value(label VARCHAR2, val NUMBER, target NUMBER) IS
    BEGIN
        IF val IS NULL OR val != target THEN RAISE_APPLICATION_ERROR(-20070, label || ' validation failed'); END IF;
        DBMS_OUTPUT.PUT_LINE('PASS: ' || label || ' = ' || val);
    END;
BEGIN
    SELECT SUM(revenue) INTO total FROM fact_sales;
    SELECT COUNT(*), MAX(running_total) INTO n, cumulative FROM (
        SELECT SUM(SUM(revenue)) OVER (ORDER BY month_key) AS running_total
        FROM fact_sales JOIN dim_date USING (date_key) GROUP BY month_key);
    check_value('R01 monthly periods', n, 36);
    SELECT COUNT(*) INTO n FROM (SELECT product_key FROM fact_sales JOIN dim_product USING (product_key)
        WHERE unit_id = 1 GROUP BY product_key ORDER BY SUM(quantity) DESC, product_key FETCH FIRST 10 ROWS ONLY);
    check_value('R02 ranked products', n, 10);
    SELECT COUNT(DISTINCT store_key), SUM(revenue) INTO n, amount FROM fact_sales JOIN dim_store USING (store_key);
    check_value('R03 stores', n, 6); check_value('R03 revenue reconciliation', amount, total);
    SELECT COUNT(DISTINCT category_id), SUM(revenue) INTO n, amount FROM fact_sales JOIN dim_product USING (product_key);
    check_value('R04 categories', n, 6); check_value('R04 revenue reconciliation', amount, total);
    check_value('R05 final cumulative revenue', cumulative, total);
END;
/
PROMPT === ANALYTICAL REPORT VALIDATION: PASS ===
