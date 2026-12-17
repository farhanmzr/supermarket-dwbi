SET DEFINE OFF
SET SERVEROUTPUT ON
SET ECHO OFF
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

PROMPT === Checking that OLTP tables are empty ===

DECLARE
    v_count NUMBER;
BEGIN
    FOR r IN (
        SELECT table_name
        FROM user_tables
        WHERE table_name IN (
            'CITY', 'STORE', 'CUSTOMER', 'EMPLOYEE',
            'CATEGORY', 'BRAND', 'SUPPLIER',
            'PAYMENT_METHOD', 'UNIT_OF_MEASURE',
            'PRODUCT', 'SALE', 'SALE_ITEM',
            'PRODUCT_SUPPLIER'
        )
    ) LOOP
        EXECUTE IMMEDIATE
            'SELECT COUNT(*) FROM ' || r.table_name
            INTO v_count;

        IF v_count > 0 THEN
            RAISE_APPLICATION_ERROR(
                -20001,
                'Table is not empty: ' || r.table_name
            );
        END IF;
    END LOOP;
END;
/

PROMPT === Generating master data ===

INSERT INTO city VALUES (1, 'Bucharest');
INSERT INTO city VALUES (2, 'Brasov');
INSERT INTO city VALUES (3, 'Cluj-Napoca');

INSERT INTO store VALUES
    (1, 'Bucharest Central', 'Central District', 1);

INSERT INTO store VALUES
    (2, 'Bucharest North', 'North District', 1);

INSERT INTO store VALUES
    (3, 'Brasov Central', 'Central District', 2);

INSERT INTO store VALUES
    (4, 'Brasov East', 'East District', 2);

INSERT INTO store VALUES
    (5, 'Cluj Central', 'Central District', 3);

INSERT INTO store VALUES
    (6, 'Cluj West', 'West District', 3);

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

INSERT INTO customer (
    customer_id, first_name, last_name, email
)
SELECT LEVEL,
       'Customer' || TO_CHAR(LEVEL),
       'Sample',
       'customer' || LEVEL || '@example.com'
FROM dual
CONNECT BY LEVEL <= 300;

INSERT INTO employee (
    employee_id, first_name, last_name, hire_date
)
SELECT LEVEL,
       'Employee' || TO_CHAR(LEVEL),
       'Sample',
       DATE '2020-01-01' + LEVEL * 20
FROM dual
CONNECT BY LEVEL <= 30;

INSERT INTO supplier (
    supplier_id, supplier_name, phone, email
)
SELECT LEVEL,
       'Supplier ' || TO_CHAR(LEVEL, 'FM00'),
       NULL,
       'supplier' || LEVEL || '@example.com'
FROM dual
CONNECT BY LEVEL <= 12;

PROMPT === Generating 120 products ===

INSERT INTO product (
    product_id,
    sku,
    product_name,
    category_id,
    brand_id,
    unit_id,
    current_price
)
SELECT n,
       'SKU-' || TO_CHAR(n, 'FM0000'),
       CASE product_group
           WHEN 1 THEN 'Milk'
           WHEN 2 THEN 'Cheese'
           WHEN 3 THEN 'Bread'
           WHEN 4 THEN 'Rice'
           WHEN 5 THEN 'Coffee'
           WHEN 6 THEN 'Juice'
           WHEN 7 THEN 'Apple'
           WHEN 8 THEN 'Tomato'
           WHEN 9 THEN 'Detergent'
           WHEN 10 THEN 'Tissue'
           WHEN 11 THEN 'Shampoo'
           WHEN 12 THEN 'Soap'
       END || ' ' || TO_CHAR(MOD(n - 1, 10) + 1, 'FM00'),
       CEIL(product_group / 2),
       MOD(n - 1, 8) + 1,
       CASE
           WHEN product_group IN (1, 6) THEN 3
           WHEN product_group IN (2, 4, 7, 8) THEN 2
           ELSE 1
       END,
       ROUND(5 + MOD(n * 7.35, 75), 2)
FROM (
    SELECT LEVEL AS n,
           TRUNC((LEVEL - 1) / 10) + 1 AS product_group
    FROM dual
    CONNECT BY LEVEL <= 120
);

PROMPT === Assigning two suppliers per product ===

INSERT INTO product_supplier (
    product_id, supplier_id, supply_price
)
SELECT product_id,
       MOD(product_id, 12) + 1,
       ROUND(current_price * 0.65, 2)
FROM product
UNION ALL
SELECT product_id,
       MOD(product_id + 5, 12) + 1,
       ROUND(current_price * 0.70, 2)
FROM product;

PROMPT === Generating sales transactions and sale items ===

DECLARE
    v_date DATE;
    v_customer NUMBER;
    v_store NUMBER;
    v_employee NUMBER;
    v_payment NUMBER;
    v_product NUMBER;
    v_first_product NUMBER;
    v_quantity NUMBER;
    v_price NUMBER;
    v_unit NUMBER;
    v_item_count NUMBER;
BEGIN
    DBMS_RANDOM.SEED(20261217);

    FOR i IN 1..12000 LOOP

        v_date := DATE '2024-01-01'
            + TRUNC(DBMS_RANDOM.VALUE(0, 1080))
            + TRUNC(DBMS_RANDOM.VALUE(480, 1320)) / 1440;

        v_customer := TRUNC(DBMS_RANDOM.VALUE(1, 301));
        v_store := TRUNC(DBMS_RANDOM.VALUE(1, 7));
        v_employee := TRUNC(DBMS_RANDOM.VALUE(1, 31));
        v_payment := TRUNC(DBMS_RANDOM.VALUE(1, 4));

        INSERT INTO sale (
            sale_id,
            sale_date,
            customer_id,
            store_id,
            employee_id,
            payment_method_id
        ) VALUES (
            i,
            v_date,
            v_customer,
            v_store,
            v_employee,
            v_payment
        );

        v_first_product := TRUNC(DBMS_RANDOM.VALUE(1, 121));
        v_item_count := MOD(i, 5) + 1;

        FOR j IN 1..v_item_count LOOP

            v_product :=
                MOD(v_first_product - 1 + (j - 1) * 17, 120) + 1;

            SELECT current_price, unit_id
            INTO v_price, v_unit
            FROM product
            WHERE product_id = v_product;

            IF v_unit = 2 THEN
                v_quantity :=
                    ROUND(DBMS_RANDOM.VALUE(0.25, 5), 2);
            ELSE
                v_quantity :=
                    TRUNC(DBMS_RANDOM.VALUE(1, 6));
            END IF;

            INSERT INTO sale_item (
                sale_id,
                product_id,
                quantity,
                unit_price
            ) VALUES (
                i,
                v_product,
                v_quantity,
                v_price
            );

        END LOOP;

    END LOOP;

    DBMS_OUTPUT.PUT_LINE('Sales generated: 12000');
    DBMS_OUTPUT.PUT_LINE('Sale items generated: 36000');
END;
/

COMMIT;

PROMPT === Data generation completed ===

SELECT COUNT(*) AS sales_count FROM sale;

SELECT COUNT(*) AS sale_item_count FROM sale_item;
