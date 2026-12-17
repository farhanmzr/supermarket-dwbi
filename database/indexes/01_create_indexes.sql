SET SQLBLANKLINES ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 180
SET PAGESIZE 100
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

BEGIN
    IF USER != 'SUPERMARKET_DW' THEN
        RAISE_APPLICATION_ERROR(-20030, 'Incorrect schema');
    END IF;
END;
/

PROMPT === Creating bitmap indexes ===

CREATE BITMAP INDEX ix_fs_store
ON fact_sales(store_key)
LOCAL;

CREATE BITMAP INDEX ix_fs_employee
ON fact_sales(employee_key)
LOCAL;

PROMPT === Gathering optimizer statistics ===

BEGIN
    DBMS_STATS.GATHER_SCHEMA_STATS(
        ownname => USER,
        estimate_percent => DBMS_STATS.AUTO_SAMPLE_SIZE,
        method_opt => 'FOR ALL COLUMNS SIZE 1',
        cascade => TRUE
    );
END;
/

COLUMN index_name FORMAT A25
COLUMN index_type FORMAT A15
COLUMN table_name FORMAT A20

SELECT index_name,
       index_type,
       table_name,
       partitioned
FROM user_indexes
WHERE index_name IN ('IX_FS_STORE', 'IX_FS_EMPLOYEE')
ORDER BY index_name;

SELECT index_name,
       partition_name,
       status
FROM user_ind_partitions
WHERE index_name IN ('IX_FS_STORE', 'IX_FS_EMPLOYEE')
ORDER BY index_name, partition_position;

DECLARE
    v_indexes NUMBER;
    v_partitions NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_indexes
    FROM user_indexes
    WHERE index_name IN ('IX_FS_STORE', 'IX_FS_EMPLOYEE')
      AND index_type = 'BITMAP'
      AND partitioned = 'YES';

    SELECT COUNT(*)
    INTO v_partitions
    FROM user_ind_partitions
    WHERE index_name IN ('IX_FS_STORE', 'IX_FS_EMPLOYEE')
      AND status = 'USABLE';

    IF v_indexes != 2 OR v_partitions != 10 THEN
        RAISE_APPLICATION_ERROR(-20031, 'Index validation failed');
    END IF;

    DBMS_OUTPUT.PUT_LINE('PASS: Bitmap indexes = ' || v_indexes);
    DBMS_OUTPUT.PUT_LINE('PASS: Usable partitions = ' || v_partitions);
END;
/

PROMPT === INDEX CREATION: PASS ===
