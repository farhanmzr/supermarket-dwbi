SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 180
SET PAGESIZE 100
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

PROMPT === OLTP DATABASE VALIDATION ===

DECLARE
    v_count NUMBER;

    PROCEDURE check_value(
        p_name VARCHAR2,
        p_actual NUMBER,
        p_expected NUMBER
    ) IS
    BEGIN
        IF p_actual != p_expected THEN
            RAISE_APPLICATION_ERROR(
                -20002,
                p_name || ': expected ' || p_expected
                || ', got ' || p_actual
            );
        END IF;

        DBMS_OUTPUT.PUT_LINE(
            'PASS: ' || p_name || ' = ' || p_actual
        );
    END;

    PROCEDURE check_count(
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
    SELECT COUNT(*) INTO v_count FROM user_tables;
    check_value('OLTP tables', v_count, 13);

    check_count('CITY', 3);
    check_count('STORE', 6);
    check_count('CUSTOMER', 300);
    check_count('EMPLOYEE', 30);
    check_count('CATEGORY', 6);
    check_count('BRAND', 8);
    check_count('SUPPLIER', 12);
    check_count('PAYMENT_METHOD', 3);
    check_count('UNIT_OF_MEASURE', 3);
    check_count('PRODUCT', 120);
    check_count('SALE', 12000);
    check_count('SALE_ITEM', 36000);
    check_count('PRODUCT_SUPPLIER', 240);

    SELECT COUNT(*)
    INTO v_count
    FROM user_constraints
    WHERE constraint_type = 'P';

    check_value('Primary keys', v_count, 13);

    SELECT COUNT(*)
    INTO v_count
    FROM user_constraints
    WHERE constraint_type = 'R';

    check_value('Foreign keys', v_count, 12);

    SELECT COUNT(*)
    INTO v_count
    FROM user_constraints
    WHERE status != 'ENABLED'
       OR validated != 'VALIDATED';

    check_value('Invalid or disabled constraints', v_count, 0);

    SELECT COUNT(*)
    INTO v_count
    FROM sale s
    WHERE NOT EXISTS (
        SELECT 1
        FROM sale_item si
        WHERE si.sale_id = s.sale_id
    );

    check_value('Sales without items', v_count, 0);

    SELECT COUNT(*)
    INTO v_count
    FROM product p
    WHERE NOT EXISTS (
        SELECT 1
        FROM product_supplier ps
        WHERE ps.product_id = p.product_id
    );

    check_value('Products without suppliers', v_count, 0);

    SELECT COUNT(*)
    INTO v_count
    FROM sale_item
    WHERE quantity <= 0 OR unit_price <= 0;

    check_value('Invalid sale items', v_count, 0);

END;
/

PROMPT === Negative constraint tests ===

DECLARE
BEGIN
    SAVEPOINT constraint_test;

    BEGIN
        UPDATE sale_item
        SET quantity = -1
        WHERE sale_id = 1;

        RAISE_APPLICATION_ERROR(
            -20003,
            'Negative quantity was accepted'
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE != -2290 THEN
                RAISE;
            END IF;

            DBMS_OUTPUT.PUT_LINE(
                'PASS: Negative quantity rejected'
            );
    END;

    BEGIN
        INSERT INTO sale_item (
            sale_id, product_id, quantity, unit_price
        )
        SELECT sale_id, product_id, quantity, unit_price
        FROM sale_item
        WHERE sale_id = 1 AND ROWNUM = 1;

        RAISE_APPLICATION_ERROR(
            -20004,
            'Duplicate primary key was accepted'
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE != -1 THEN
                RAISE;
            END IF;

            DBMS_OUTPUT.PUT_LINE(
                'PASS: Duplicate primary key rejected'
            );
    END;

    BEGIN
        INSERT INTO sale_item (
            sale_id, product_id, quantity, unit_price
        ) VALUES (
            9999999, 1, 1, 10
        );

        RAISE_APPLICATION_ERROR(
            -20005,
            'Invalid foreign key was accepted'
        );
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE != -2291 THEN
                RAISE;
            END IF;

            DBMS_OUTPUT.PUT_LINE(
                'PASS: Invalid foreign key rejected'
            );
    END;

    ROLLBACK TO constraint_test;
END;
/

PROMPT === Sales data summary ===

SELECT COUNT(*) AS total_transactions,
       TO_CHAR(MIN(sale_date), 'YYYY-MM-DD') AS first_sale,
       TO_CHAR(MAX(sale_date), 'YYYY-MM-DD') AS last_sale
FROM sale;

SELECT COUNT(*) AS total_sale_items,
       SUM(ROUND(quantity * unit_price, 2)) AS total_revenue
FROM sale_item;

PROMPT === Revenue by store ===

SELECT st.store_name,
       COUNT(DISTINCT s.sale_id) AS transactions,
       SUM(ROUND(si.quantity * si.unit_price, 2)) AS revenue
FROM store st
JOIN sale s ON s.store_id = st.store_id
JOIN sale_item si ON si.sale_id = s.sale_id
GROUP BY st.store_name
ORDER BY revenue DESC;

PROMPT === OLTP VALIDATION: PASS ===
