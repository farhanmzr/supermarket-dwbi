SET SQLBLANKLINES ON
SET DEFINE OFF
SET ECHO ON
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

PROMPT === Checking target schema ===

BEGIN
    IF USER != 'SUPERMARKET_DW' THEN
        RAISE_APPLICATION_ERROR(
            -20010, 'Incorrect target schema'
        );
    END IF;
END;
/

PROMPT === Creating dimension tables ===

CREATE TABLE dim_date (
    date_key NUMBER(8) NOT NULL,
    full_date DATE NOT NULL,
    day_number NUMBER(2) NOT NULL,
    month_number NUMBER(2) NOT NULL,
    month_name VARCHAR2(15) NOT NULL,
    month_key NUMBER(6) NOT NULL,
    quarter_number NUMBER(1) NOT NULL,
    quarter_key NUMBER(5) NOT NULL,
    year_number NUMBER(4) NOT NULL,
    CONSTRAINT pk_dim_date PRIMARY KEY (date_key),
    CONSTRAINT uq_dim_full_date UNIQUE (full_date),
    CONSTRAINT ck_dim_month
        CHECK (month_number BETWEEN 1 AND 12),
    CONSTRAINT ck_dim_quarter
        CHECK (quarter_number BETWEEN 1 AND 4)
)
PARTITION BY RANGE (date_key) (
    PARTITION dd_before_2024 VALUES LESS THAN (20240101),
    PARTITION dd_2024 VALUES LESS THAN (20250101),
    PARTITION dd_2025 VALUES LESS THAN (20260101),
    PARTITION dd_2026 VALUES LESS THAN (20270101),
    PARTITION dd_future VALUES LESS THAN (MAXVALUE)
);

CREATE TABLE dim_product (
    product_key NUMBER NOT NULL,
    sku VARCHAR2(30) NOT NULL,
    product_name VARCHAR2(150) NOT NULL,
    category_id NUMBER NOT NULL,
    category_name VARCHAR2(100) NOT NULL,
    brand_id NUMBER NOT NULL,
    brand_name VARCHAR2(100) NOT NULL,
    unit_id NUMBER NOT NULL,
    unit_name VARCHAR2(50) NOT NULL,
    current_price NUMBER(10,2) NOT NULL,
    CONSTRAINT pk_dim_product PRIMARY KEY (product_key),
    CONSTRAINT uq_dim_product_sku UNIQUE (sku),
    CONSTRAINT ck_dim_product_price CHECK (current_price > 0)
);

CREATE TABLE dim_customer (
    customer_key NUMBER NOT NULL,
    first_name VARCHAR2(60) NOT NULL,
    last_name VARCHAR2(60) NOT NULL,
    CONSTRAINT pk_dim_customer PRIMARY KEY (customer_key)
);

CREATE TABLE dim_store (
    store_key NUMBER NOT NULL,
    store_name VARCHAR2(100) NOT NULL,
    address VARCHAR2(200) NOT NULL,
    city_id NUMBER NOT NULL,
    city_name VARCHAR2(100) NOT NULL,
    CONSTRAINT pk_dim_store PRIMARY KEY (store_key)
);

CREATE TABLE dim_employee (
    employee_key NUMBER NOT NULL,
    first_name VARCHAR2(60) NOT NULL,
    last_name VARCHAR2(60) NOT NULL,
    hire_date DATE NOT NULL,
    CONSTRAINT pk_dim_employee PRIMARY KEY (employee_key)
);

PROMPT === Creating fact table ===

CREATE TABLE fact_sales (
    sale_id NUMBER NOT NULL,
    product_key NUMBER NOT NULL,
    date_key NUMBER(8) NOT NULL,
    customer_key NUMBER NOT NULL,
    store_key NUMBER NOT NULL,
    employee_key NUMBER NOT NULL,
    quantity NUMBER(10,3) NOT NULL,
    unit_price NUMBER(10,2) NOT NULL,
    revenue NUMBER(20,2) NOT NULL,

    CONSTRAINT pk_fact_sales
        PRIMARY KEY (sale_id, product_key),

    CONSTRAINT fk_fact_product
        FOREIGN KEY (product_key)
        REFERENCES dim_product(product_key),

    CONSTRAINT fk_fact_date
        FOREIGN KEY (date_key)
        REFERENCES dim_date(date_key),

    CONSTRAINT fk_fact_customer
        FOREIGN KEY (customer_key)
        REFERENCES dim_customer(customer_key),

    CONSTRAINT fk_fact_store
        FOREIGN KEY (store_key)
        REFERENCES dim_store(store_key),

    CONSTRAINT fk_fact_employee
        FOREIGN KEY (employee_key)
        REFERENCES dim_employee(employee_key),

    CONSTRAINT ck_fact_quantity CHECK (quantity > 0),
    CONSTRAINT ck_fact_price CHECK (unit_price > 0),

    CONSTRAINT ck_fact_revenue
        CHECK (revenue = ROUND(quantity * unit_price, 2))
)
PARTITION BY RANGE (date_key) (
    PARTITION fs_before_2024 VALUES LESS THAN (20240101),
    PARTITION fs_2024 VALUES LESS THAN (20250101),
    PARTITION fs_2025 VALUES LESS THAN (20260101),
    PARTITION fs_2026 VALUES LESS THAN (20270101),
    PARTITION fs_future VALUES LESS THAN (MAXVALUE)
);

PROMPT === Data Warehouse tables ===

SELECT table_name, partitioned
FROM user_tables
ORDER BY table_name;

SELECT COUNT(*) AS dw_table_count
FROM user_tables;

PROMPT === DW TABLE CREATION COMPLETED ===
