SET SQLBLANKLINES ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 180
SET PAGESIZE 100
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

PROMPT === Describing calendar hierarchy ===

BEGIN
    DBMS_DIMENSION.DESCRIBE_DIMENSION(
        'SUPERMARKET_DW.CALENDAR_DIM'
    );
END;
/

PROMPT === Describing product hierarchy ===

BEGIN
    DBMS_DIMENSION.DESCRIBE_DIMENSION(
        'SUPERMARKET_DW.PRODUCT_DIM'
    );
END;
/

DELETE FROM dimension_exceptions
WHERE statement_id IN (
    'CALENDAR_CHECK',
    'PRODUCT_CHECK'
);

PROMPT === Validating calendar dimension ===

BEGIN
    DBMS_DIMENSION.VALIDATE_DIMENSION(
        dimension => 'SUPERMARKET_DW.CALENDAR_DIM',
        incremental => FALSE,
        check_nulls => TRUE,
        statement_id => 'CALENDAR_CHECK'
    );
END;
/

PROMPT === Validating product dimension ===

BEGIN
    DBMS_DIMENSION.VALIDATE_DIMENSION(
        dimension => 'SUPERMARKET_DW.PRODUCT_DIM',
        incremental => FALSE,
        check_nulls => TRUE,
        statement_id => 'PRODUCT_CHECK'
    );
END;
/

PROMPT === Checking dimension exceptions ===

SELECT *
FROM dimension_exceptions
WHERE statement_id IN (
    'CALENDAR_CHECK',
    'PRODUCT_CHECK'
);

DECLARE
    v_calendar NUMBER;
    v_product NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_calendar
    FROM dimension_exceptions
    WHERE statement_id = 'CALENDAR_CHECK';

    SELECT COUNT(*) INTO v_product
    FROM dimension_exceptions
    WHERE statement_id = 'PRODUCT_CHECK';

    IF v_calendar != 0 OR v_product != 0 THEN
        RAISE_APPLICATION_ERROR(
            -20042, 'Dimension validation failed'
        );
    END IF;

    DBMS_OUTPUT.PUT_LINE(
        'PASS: Calendar exceptions = ' || v_calendar
    );

    DBMS_OUTPUT.PUT_LINE(
        'PASS: Product exceptions = ' || v_product
    );
END;
/

COMMIT;

PROMPT === DIMENSION VALIDATION: PASS ===
