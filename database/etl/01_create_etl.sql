SET SQLBLANKLINES ON
SET DEFINE OFF
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

PROMPT === Creating source sales view ===

CREATE OR REPLACE VIEW v_source_sales AS
SELECT
    s.sale_id,
    si.product_id AS product_key,
    TO_NUMBER(TO_CHAR(s.sale_date, 'YYYYMMDD')) AS date_key,
    s.customer_id AS customer_key,
    s.store_id AS store_key,
    s.employee_id AS employee_key,
    si.quantity,
    si.unit_price,
    ROUND(si.quantity * si.unit_price, 2) AS revenue
FROM supermarket_oltp.sale s
JOIN supermarket_oltp.sale_item si
    ON si.sale_id = s.sale_id;

PROMPT === Creating ETL procedure ===

CREATE OR REPLACE PROCEDURE refresh_warehouse
AUTHID DEFINER
AS
    v_start_date DATE;
    v_end_date DATE;
    v_fact_count NUMBER;
BEGIN
    SAVEPOINT etl_start;

    SELECT
        TRUNC(NVL(MIN(sale_date), SYSDATE), 'YYYY'),
        ADD_MONTHS(
            TRUNC(NVL(MAX(sale_date), SYSDATE), 'YYYY'),
            12
        ) - 1
    INTO v_start_date, v_end_date
    FROM supermarket_oltp.sale;

    DBMS_OUTPUT.PUT_LINE('Starting warehouse refresh');

    DELETE FROM fact_sales;

    DELETE FROM dim_date;
    DELETE FROM dim_product;
    DELETE FROM dim_customer;
    DELETE FROM dim_store;
    DELETE FROM dim_employee;

    INSERT INTO dim_date (
        date_key,
        full_date,
        day_number,
        month_number,
        month_name,
        month_key,
        quarter_number,
        quarter_key,
        year_number
    )
    SELECT
        TO_NUMBER(TO_CHAR(d, 'YYYYMMDD')),
        d,
        EXTRACT(DAY FROM d),
        EXTRACT(MONTH FROM d),
        TO_CHAR(d, 'FMMonth', 'NLS_DATE_LANGUAGE=English'),
        TO_NUMBER(TO_CHAR(d, 'YYYYMM')),
        CEIL(EXTRACT(MONTH FROM d) / 3),
        EXTRACT(YEAR FROM d) * 10
            + CEIL(EXTRACT(MONTH FROM d) / 3),
        EXTRACT(YEAR FROM d)
    FROM (
        SELECT v_start_date + LEVEL - 1 AS d
        FROM dual
        CONNECT BY LEVEL <= v_end_date - v_start_date + 1
    );

    DBMS_OUTPUT.PUT_LINE('DIM_DATE: ' || SQL%ROWCOUNT);

    INSERT INTO dim_product (
        product_key,
        sku,
        product_name,
        category_id,
        category_name,
        brand_id,
        brand_name,
        unit_id,
        unit_name,
        current_price
    )
    SELECT
        p.product_id,
        p.sku,
        p.product_name,
        c.category_id,
        c.category_name,
        b.brand_id,
        b.brand_name,
        u.unit_id,
        u.unit_name,
        p.current_price
    FROM supermarket_oltp.product p
    JOIN supermarket_oltp.category c
        ON c.category_id = p.category_id
    JOIN supermarket_oltp.brand b
        ON b.brand_id = p.brand_id
    JOIN supermarket_oltp.unit_of_measure u
        ON u.unit_id = p.unit_id;

    DBMS_OUTPUT.PUT_LINE('DIM_PRODUCT: ' || SQL%ROWCOUNT);

    INSERT INTO dim_customer (
        customer_key,
        first_name,
        last_name
    )
    SELECT customer_id, first_name, last_name
    FROM supermarket_oltp.customer;

    DBMS_OUTPUT.PUT_LINE('DIM_CUSTOMER: ' || SQL%ROWCOUNT);

    INSERT INTO dim_store (
        store_key,
        store_name,
        address,
        city_id,
        city_name
    )
    SELECT
        s.store_id,
        s.store_name,
        s.address,
        c.city_id,
        c.city_name
    FROM supermarket_oltp.store s
    JOIN supermarket_oltp.city c
        ON c.city_id = s.city_id;

    DBMS_OUTPUT.PUT_LINE('DIM_STORE: ' || SQL%ROWCOUNT);

    INSERT INTO dim_employee (
        employee_key,
        first_name,
        last_name,
        hire_date
    )
    SELECT
        employee_id,
        first_name,
        last_name,
        hire_date
    FROM supermarket_oltp.employee;

    DBMS_OUTPUT.PUT_LINE('DIM_EMPLOYEE: ' || SQL%ROWCOUNT);

    INSERT INTO fact_sales (
        sale_id,
        product_key,
        date_key,
        customer_key,
        store_key,
        employee_key,
        quantity,
        unit_price,
        revenue
    )
    SELECT
        sale_id,
        product_key,
        date_key,
        customer_key,
        store_key,
        employee_key,
        quantity,
        unit_price,
        revenue
    FROM v_source_sales;

    v_fact_count := SQL%ROWCOUNT;

    DBMS_OUTPUT.PUT_LINE('FACT_SALES: ' || v_fact_count);
    DBMS_OUTPUT.PUT_LINE('Warehouse refresh completed');

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK TO etl_start;
        RAISE;
END;
/

SHOW ERRORS PROCEDURE refresh_warehouse

DECLARE
    v_invalid NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_invalid
    FROM user_objects
    WHERE object_name IN (
        'REFRESH_WAREHOUSE',
        'V_SOURCE_SALES'
    )
    AND status != 'VALID';

    IF v_invalid > 0 THEN
        RAISE_APPLICATION_ERROR(
            -20011, 'ETL object compilation failed'
        );
    END IF;
END;
/

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN (
    'REFRESH_WAREHOUSE',
    'V_SOURCE_SALES'
);

PROMPT === ETL OBJECTS CREATED ===
