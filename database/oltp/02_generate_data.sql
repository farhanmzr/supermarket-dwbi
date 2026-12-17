SET DEFINE OFF
SET SERVEROUTPUT ON
SET ECHO OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

DECLARE
    v_count NUMBER;
BEGIN
    FOR r IN (
        SELECT table_name FROM user_tables WHERE table_name IN (
            'CITY', 'STORE', 'CUSTOMER', 'EMPLOYEE', 'CATEGORY', 'BRAND', 'SUPPLIER',
            'PAYMENT_METHOD', 'UNIT_OF_MEASURE', 'PRODUCT', 'SALE', 'SALE_ITEM', 'PRODUCT_SUPPLIER'
        )
    ) LOOP
        EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ' || r.table_name || ' WHERE ROWNUM = 1' INTO v_count;
        IF v_count > 0 THEN
            RAISE_APPLICATION_ERROR(-20001, 'Table is not empty: ' || r.table_name);
        END IF;
    END LOOP;
END;
/

INSERT INTO city VALUES (1, 'Bucharest');
INSERT INTO city VALUES (2, 'Brasov');
INSERT INTO city VALUES (3, 'Cluj-Napoca');
INSERT INTO store VALUES (1, 'Bucharest Central', 'Central District', 1);
INSERT INTO store VALUES (2, 'Bucharest North', 'North District', 1);
INSERT INTO store VALUES (3, 'Brasov Central', 'Central District', 2);
INSERT INTO store VALUES (4, 'Brasov East', 'East District', 2);
INSERT INTO store VALUES (5, 'Cluj Central', 'Central District', 3);
INSERT INTO store VALUES (6, 'Cluj West', 'West District', 3);

INSERT INTO category VALUES (1, 'Dairy');
INSERT INTO category VALUES (2, 'Food');
INSERT INTO category VALUES (3, 'Beverages');
INSERT INTO category VALUES (4, 'Fresh Produce');
INSERT INTO category VALUES (5, 'Household');
INSERT INTO category VALUES (6, 'Personal Care');

INSERT INTO brand VALUES (1, 'Fresh Valley');
INSERT INTO brand VALUES (2, 'Daily Choice');
INSERT INTO brand VALUES (3, 'Green Market');
INSERT INTO brand VALUES (4, 'Golden Farm');
INSERT INTO brand VALUES (5, 'Pure Home');
INSERT INTO brand VALUES (6, 'Nature Plus');
INSERT INTO brand VALUES (7, 'Family Goods');
INSERT INTO brand VALUES (8, 'Urban Select');

INSERT INTO payment_method VALUES (1, 'Cash');
INSERT INTO payment_method VALUES (2, 'Card');
INSERT INTO payment_method VALUES (3, 'Mobile Payment');

INSERT INTO unit_of_measure VALUES (1, 'Piece', 'pcs');
INSERT INTO unit_of_measure VALUES (2, 'Kilogram', 'kg');
INSERT INTO unit_of_measure VALUES (3, 'Litre', 'L');

INSERT INTO customer
SELECT LEVEL, 'Customer' || LEVEL, 'Sample', 'customer' || LEVEL || '@example.com'
FROM dual CONNECT BY LEVEL <= 300;

INSERT INTO employee
SELECT LEVEL, 'Employee' || LEVEL, 'Sample', DATE '2020-01-01' + LEVEL * 20
FROM dual CONNECT BY LEVEL <= 30;

INSERT INTO supplier
SELECT LEVEL, 'Supplier ' || TO_CHAR(LEVEL, 'FM00'), NULL, 'supplier' || LEVEL || '@example.com'
FROM dual CONNECT BY LEVEL <= 12;

INSERT INTO product
SELECT n, 'SKU-' || TO_CHAR(n, 'FM0000'),
       CASE product_group
           WHEN 1 THEN 'Milk'       WHEN 2 THEN 'Cheese'
           WHEN 3 THEN 'Bread'      WHEN 4 THEN 'Rice'
           WHEN 5 THEN 'Coffee'     WHEN 6 THEN 'Juice'
           WHEN 7 THEN 'Apple'      WHEN 8 THEN 'Tomato'
           WHEN 9 THEN 'Detergent'  WHEN 10 THEN 'Tissue'
           WHEN 11 THEN 'Shampoo'   WHEN 12 THEN 'Soap'
       END || ' ' || TO_CHAR(MOD(n - 1, 10) + 1, 'FM00'),
       CEIL(product_group / 2), MOD(n - 1, 8) + 1,
       CASE WHEN product_group IN (1, 6) THEN 3
            WHEN product_group IN (2, 4, 7, 8) THEN 2
            ELSE 1 END,
       ROUND(5 + MOD(n * 7.35, 75), 2)
FROM (
    SELECT LEVEL AS n, CEIL(LEVEL / 10) AS product_group
    FROM dual CONNECT BY LEVEL <= 120
);

INSERT INTO product_supplier
SELECT product_id, MOD(product_id, 12) + 1, ROUND(current_price * 0.65, 2) FROM product
UNION ALL
SELECT product_id, MOD(product_id + 5, 12) + 1, ROUND(current_price * 0.70, 2) FROM product;

DECLARE
    v_sale sale%ROWTYPE;
    v_item sale_item%ROWTYPE;
    v_first_product NUMBER;
    v_unit NUMBER;
BEGIN
    DBMS_RANDOM.SEED(20261217);
    FOR i IN 1..12000 LOOP
        v_sale.sale_id := i;
        v_sale.sale_date := DATE '2024-01-01'
            + TRUNC(DBMS_RANDOM.VALUE(0, 1080))
            + TRUNC(DBMS_RANDOM.VALUE(480, 1320)) / 1440;
        v_sale.customer_id := TRUNC(DBMS_RANDOM.VALUE(1, 301));
        v_sale.store_id := TRUNC(DBMS_RANDOM.VALUE(1, 7));
        v_sale.employee_id := TRUNC(DBMS_RANDOM.VALUE(1, 31));
        v_sale.payment_method_id := TRUNC(DBMS_RANDOM.VALUE(1, 4));
        INSERT INTO sale VALUES v_sale;

        v_item.sale_id := i;
        v_first_product := TRUNC(DBMS_RANDOM.VALUE(1, 121));
        FOR j IN 0..MOD(i, 5) LOOP
            v_item.product_id := MOD(v_first_product - 1 + j * 17, 120) + 1;
            SELECT current_price, unit_id INTO v_item.unit_price, v_unit
            FROM product WHERE product_id = v_item.product_id;

            IF v_unit = 2 THEN
                v_item.quantity := ROUND(DBMS_RANDOM.VALUE(0.25, 5), 2);
            ELSE
                v_item.quantity := TRUNC(DBMS_RANDOM.VALUE(1, 6));
            END IF;
            INSERT INTO sale_item VALUES v_item;
        END LOOP;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Sales generated: 12000');
    DBMS_OUTPUT.PUT_LINE('Sale items generated: 36000');
END;
/

COMMIT;

SELECT COUNT(*) AS sales_count FROM sale;

SELECT COUNT(*) AS sale_item_count FROM sale_item;
