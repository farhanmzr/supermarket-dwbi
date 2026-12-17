-- Fresh installation only; do not run if DIMENSION_EXCEPTIONS already exists.
SET SQLBLANKLINES ON
SET SERVEROUTPUT ON
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
DECLARE
    v_count NUMBER;
BEGIN
    IF USER != 'SUPERMARKET_DW' THEN
        RAISE_APPLICATION_ERROR(-20091,'Incorrect schema');
    END IF;
    SELECT COUNT(*) INTO v_count FROM user_tables
    WHERE table_name='DIMENSION_EXCEPTIONS';
    IF v_count != 0 THEN
        RAISE_APPLICATION_ERROR(-20092,'DIMENSION_EXCEPTIONS already exists');
    END IF;
END;
/
@?/rdbms/admin/utldim.sql
DESC dimension_exceptions
