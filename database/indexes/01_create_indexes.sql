SET LINESIZE 180
SET PAGESIZE 100
WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

BEGIN
    IF USER != 'SUPERMARKET_DW' THEN
        RAISE_APPLICATION_ERROR(-20030, 'Incorrect schema');
    END IF;
END;
/

CREATE BITMAP INDEX ix_fs_store ON fact_sales(store_key) LOCAL;
CREATE BITMAP INDEX ix_fs_employee ON fact_sales(employee_key) LOCAL;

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

SELECT index_name, index_type, table_name, partitioned
FROM user_indexes
WHERE index_name IN ('IX_FS_STORE', 'IX_FS_EMPLOYEE')
ORDER BY index_name;

SELECT index_name, partition_name, status
FROM user_ind_partitions
WHERE index_name IN ('IX_FS_STORE', 'IX_FS_EMPLOYEE')
ORDER BY index_name, partition_position;
