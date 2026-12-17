SET SQLBLANKLINES ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 180
SET PAGESIZE 100
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

BEGIN
    IF USER != 'SUPERMARKET_DW' THEN
        RAISE_APPLICATION_ERROR(-20040, 'Incorrect schema');
    END IF;
END;
/

PROMPT === Creating calendar dimension ===

CREATE DIMENSION calendar_dim
    LEVEL day_level IS (dim_date.date_key)
    LEVEL month_level IS (dim_date.month_key)
    LEVEL quarter_level IS (dim_date.quarter_key)
    LEVEL year_level IS (dim_date.year_number)
    HIERARCHY calendar_rollup (
        day_level CHILD OF
        month_level CHILD OF
        quarter_level CHILD OF
        year_level
    )
    ATTRIBUTE day_level DETERMINES (
        dim_date.full_date,
        dim_date.day_number
    )
    ATTRIBUTE month_level DETERMINES (
        dim_date.month_number,
        dim_date.month_name
    )
    ATTRIBUTE quarter_level DETERMINES (
        dim_date.quarter_number
    );

PROMPT === Creating product dimension ===

CREATE DIMENSION product_dim
    LEVEL product_level IS (dim_product.product_key)
    LEVEL category_level IS (dim_product.category_id)
    HIERARCHY product_rollup (
        product_level CHILD OF
        category_level
    )
    ATTRIBUTE product_level DETERMINES (
        dim_product.sku,
        dim_product.product_name,
        dim_product.brand_name,
        dim_product.unit_name
    )
    ATTRIBUTE category_level DETERMINES (
        dim_product.category_name
    );

SELECT dimension_name
FROM user_dimensions
ORDER BY dimension_name;

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
    FROM user_dimensions
    WHERE dimension_name IN ('CALENDAR_DIM', 'PRODUCT_DIM');

    IF v_count != 2 THEN
        RAISE_APPLICATION_ERROR(-20041, 'Dimension creation failed');
    END IF;

    DBMS_OUTPUT.PUT_LINE('PASS: Dimension objects = ' || v_count);
END;
/

PROMPT === DIMENSION OBJECT CREATION: PASS ===
