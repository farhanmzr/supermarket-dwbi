"""Read-only final audit of the seeded demonstration database."""
from pathlib import Path
from decimal import Decimal
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'application'))
import db
from reports import REPORTS, year_bounds

BASE_REVENUE = Decimal('4378893.95')
BASE_ROWS = {'city':3, 'store':6, 'customer':300, 'employee':30, 'category':6,
             'brand':8, 'supplier':12, 'payment_method':3, 'unit_of_measure':3,
             'product':120, 'sale':12000, 'sale_item':36000, 'product_supplier':240}

def check(label, actual, expected):
    if actual != expected:
        raise AssertionError(f'{label}: expected {expected}, got {actual}')
    print(f'PASS: {label} = {actual}', flush=True)

def rows(role, sql, params=None):
    return db.query(role, sql, params)[1]

def scalar(role, sql, params=None):
    return rows(role, sql, params)[0][0]

def money(value):
    return Decimal(str(value)).quantize(Decimal('0.01'))

def main():
    for role, username in [('oltp', 'SUPERMARKET_OLTP'), ('dw', 'SUPERMARKET_DW')]:
        check(role+' connection', tuple(rows(role, "SELECT USER, SYS_CONTEXT('USERENV','CON_NAME') FROM dual")[0]), (username,'DWBI_PDB'))
        check(role+' invalid objects', scalar(role,"SELECT COUNT(*) FROM user_objects WHERE status='INVALID'"),0)
        check(role+' invalid constraints', scalar(role,"SELECT COUNT(*) FROM user_constraints WHERE status!='ENABLED' OR validated!='VALIDATED'"),0)
    check('OLTP business tables', scalar('oltp','SELECT COUNT(*) FROM user_tables'),13)
    for table, expected in BASE_ROWS.items():
        check(table+' rows', scalar('oltp', f'SELECT COUNT(*) FROM {table}'), expected)
    for role, pk, fk in [('oltp',13,12),('dw',6,5)]:
        # The technical exceptions table is excluded from warehouse key counts.
        scope = " AND table_name IN ('DIM_DATE','DIM_PRODUCT','DIM_CUSTOMER','DIM_STORE','DIM_EMPLOYEE','FACT_SALES')" if role=='dw' else ''
        for kind,n in [('P',pk),('R',fk)]:
            check(role+' '+kind+' constraints',scalar(role, 'SELECT COUNT(*) FROM user_constraints WHERE constraint_type=:kind'+scope,{'kind':kind}),n)
    check('Sales without items',scalar('oltp','SELECT COUNT(*) FROM sale s WHERE NOT EXISTS (SELECT 1 FROM sale_item i WHERE i.sale_id=s.sale_id)'),0)
    check('Products without suppliers',scalar('oltp','SELECT COUNT(*) FROM product p WHERE NOT EXISTS (SELECT 1 FROM product_supplier ps WHERE ps.product_id=p.product_id)'),0)
    check('DW business tables',scalar('dw',"SELECT COUNT(*) FROM user_tables WHERE table_name IN ('DIM_DATE','DIM_PRODUCT','DIM_CUSTOMER','DIM_STORE','DIM_EMPLOYEE','FACT_SALES')"),6)
    check('Range partitioned tables',scalar('dw',"SELECT COUNT(*) FROM user_part_tables WHERE table_name IN ('FACT_SALES','DIM_DATE') AND partitioning_type='RANGE' AND partition_count=5"),2)
    check('Local bitmap indexes',scalar('dw',"SELECT COUNT(*) FROM user_indexes i JOIN user_part_indexes p ON p.index_name=i.index_name WHERE i.index_name IN ('IX_FS_STORE','IX_FS_EMPLOYEE') AND i.index_type='BITMAP' AND p.locality='LOCAL'"),2)
    check('Usable bitmap index partitions',scalar('dw',"SELECT COUNT(*) FROM user_ind_partitions WHERE index_name IN ('IX_FS_STORE','IX_FS_EMPLOYEE') AND status='USABLE'"),10)
    check('Oracle dimension objects',scalar('dw',"SELECT COUNT(*) FROM user_dimensions WHERE dimension_name IN ('CALENDAR_DIM','PRODUCT_DIM')"),2)
    check('ETL objects',scalar('dw',"SELECT COUNT(*) FROM user_objects WHERE object_name IN ('REFRESH_WAREHOUSE','V_SOURCE_SALES') AND status='VALID'"),2)
    result=db.reconcile()
    for c in result['checks']:
        check(c['table']+' exact source/target reconciliation',c['status'],'PASS')
    check('DW reconciliation',result['ok'],True)
    check('Fact rows',result['dw_items'],36000)
    check('Revenue RON',money(result['dw_total']),BASE_REVENUE)
    expected_sizes=[36,10,6,6,36]
    for period in ['All years',2024,2025,2026]:
        params=year_bounds(period)
        total=money(scalar('dw','SELECT NVL(SUM(revenue),0) FROM fact_sales WHERE date_key BETWEEN :start_key AND :end_key',params))
        for i,(name,sql) in enumerate(REPORTS.items()):
            columns, data=db.query('dw',sql,params)
            n=expected_sizes[i] if period=='All years' else (12 if i in (0,4) else expected_sizes[i])
            check(f'{period} {name} row count',len(data),n)
            if i in (0,2,3,4):
                field={0:'monthly_revenue',2:'total_revenue',3:'category_revenue',4:'cumulative_revenue'}[i]
                pos=columns.index(field)
                val=money(data[-1][pos]) if i==4 else sum(money(row[pos]) for row in data)
                check(f'{period} {name} revenue',val,total)
    print('\nFINAL DATABASE AND APPLICATION QUERY AUDIT: PASS')

if __name__=='__main__':
    main()
