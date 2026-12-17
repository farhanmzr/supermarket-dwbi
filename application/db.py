"""Database operations for the local supermarket demonstration."""
import os
from contextlib import contextmanager
from datetime import datetime
from decimal import Decimal, InvalidOperation
from pathlib import Path

# Column order follows the existing Oracle DDL. Identifiers are allowlisted here.
TABLES = {
    'city': (('city_id',), 'city_name'),
    'store': (('store_id',), 'store_name address city_id'),
    'customer': (('customer_id',), 'first_name last_name email'),
    'employee': (('employee_id',), 'first_name last_name hire_date'),
    'category': (('category_id',), 'category_name'),
    'brand': (('brand_id',), 'brand_name'),
    'supplier': (('supplier_id',), 'supplier_name phone email'),
    'payment_method': (('payment_method_id',), 'method_name'),
    'unit_of_measure': (('unit_id',), 'unit_name abbreviation'),
    'product': (('product_id',), 'sku product_name category_id brand_id unit_id current_price'),
    'sale': (('sale_id',), 'sale_date customer_id store_id employee_id payment_method_id'),
    'sale_item': (('sale_id', 'product_id'), 'quantity unit_price'),
    'product_supplier': (('product_id', 'supplier_id'), 'supply_price'),
}
REFERENCES = {
    'city_id': ('city', 'city_name'), 'store_id': ('store', 'store_name'),
    'customer_id': ('customer', "first_name || ' ' || last_name"),
    'employee_id': ('employee', "first_name || ' ' || last_name"),
    'category_id': ('category', 'category_name'), 'brand_id': ('brand', 'brand_name'),
    'supplier_id': ('supplier', 'supplier_name'), 'payment_method_id': ('payment_method', 'method_name'),
    'unit_id': ('unit_of_measure', 'unit_name'), 'product_id': ('product', 'product_name'),
}
OPTIONAL = {'email', 'phone'}
AMOUNTS = {'current_price', 'unit_price', 'supply_price', 'quantity'}
DATES = {'sale_date', 'hire_date'}
ROOT = Path(__file__).resolve().parents[1]

def columns(table):
    keys, fields = TABLES[table]
    return keys + tuple(fields.split())

def editable(table, inserting):
    keys, fields = TABLES[table]
    return (keys if inserting and len(keys) > 1 else ()) + tuple(fields.split())

def parse_value(column, raw):
    if raw is None or str(raw).strip() == '':
        if column in OPTIONAL:
            return None
        raise ValueError(f'{column} is required')
    value = str(raw).strip()
    if column.endswith('_id'):
        result = int(value)
        if result <= 0:
            raise ValueError(f'{column} must be positive')
        return result
    if column in AMOUNTS:
        try:
            result = Decimal(value)
            scale = 3 if column == 'quantity' else 2
            if not result.is_finite() or result <= 0 or result != result.quantize(Decimal(1).scaleb(-scale)):
                raise ValueError(f'{column} must be positive, with at most {scale} decimal places')
            if result >= Decimal(10) ** (10-scale):
                raise ValueError(f'{column} exceeds database precision')
            return result
        except InvalidOperation as exc:
            raise ValueError(f'Invalid number for {column}') from exc
    if column in DATES:
        result = datetime.fromisoformat(value)
        if result.tzinfo is not None:
            raise ValueError('Enter a local date/time without a timezone')
        return result.replace(microsecond=0)
    return value

@contextmanager
def connect(role):
    import oracledb
    from dotenv import load_dotenv
    load_dotenv(ROOT / '.env')
    user, key = {'oltp': ('SUPERMARKET_OLTP', 'OLTP_PASSWORD'),
                 'dw': ('SUPERMARKET_DW', 'DW_PASSWORD')}[role]
    password = os.getenv(key)
    if not password:
        raise ValueError(f'Missing {key} in .env')
    with oracledb.connect(user=user, password=password,
                          dsn=os.getenv('ORACLE_DSN', '127.0.0.1:1521/DWBI_PDB'),
                          tcp_connect_timeout=10) as conn:
        yield conn

def query(role, sql, params=None):
    with connect(role) as conn, conn.cursor() as cur:
        cur.execute(sql, params or {})
        return [col[0].lower() for col in cur.description], cur.fetchall()

def page(table, offset=0, size=25, search=None):
    keys, _ = TABLES[table]
    params = {} if search is None else {'search_id': int(search)}
    where = '' if search is None else f' WHERE {keys[0]} = :search_id'
    _, counts = query('oltp', f'SELECT COUNT(*) FROM {table}{where}', params)
    names, rows = query('oltp', f'SELECT {", ".join(columns(table))} FROM {table}{where} '
                        f'ORDER BY {", ".join(keys)} OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY',
                        {**params, 'off': offset, 'lim': size})
    return names, rows, int(counts[0][0])

def choices(column):
    table, label = REFERENCES[column]
    _, rows = query('oltp', f'SELECT {column}, {label} FROM {table} ORDER BY {column}')
    return {int(i): str(name) for i, name in rows}

def insert_sql(table, values):
    names = editable(table, True)
    if set(values) != set(names):
        raise ValueError('Unexpected insert fields')
    return f'INSERT INTO {table} ({", ".join(names)}) VALUES ({", ".join(":"+n for n in names)})'

def update_sql(table, values, keys):
    names = editable(table, False)
    pk = TABLES[table][0]
    if set(values) != set(names) or set(keys) != set(pk):
        raise ValueError('Unexpected update fields')
    return (f'UPDATE {table} SET ' + ', '.join(f'{n} = :{n}' for n in names)
            + ' WHERE ' + ' AND '.join(f'{n} = :{n}' for n in pk))

def delete_sql(table, keys):
    pk = TABLES[table][0]
    if set(keys) != set(pk):
        raise ValueError('Unexpected delete keys')
    return f'DELETE FROM {table} WHERE ' + ' AND '.join(f'{n} = :{n}' for n in pk)

def create(table, values, extra=None):
    sql = insert_sql(table, values)
    keys = TABLES[table][0]
    with connect('oltp') as conn, conn.cursor() as cur:
        try:
            if len(keys) == 1:
                new_id = cur.var(int)
                cur.execute(sql + f' RETURNING {keys[0]} INTO :new_id', {**values, 'new_id': new_id})
                key = int(new_id.getvalue()[0])
            else:
                cur.execute(sql, values)
                key = tuple(values[k] for k in keys)
            # Create an initial dependent row in the same transaction.
            if table == 'sale':
                if not extra:
                    raise ValueError('A sale requires at least one item')
                item = {'sale_id': key, **extra}
                cur.execute(insert_sql('sale_item', item), item)
            elif table == 'product':
                if not extra:
                    raise ValueError('A product requires at least one supplier')
                link = {'product_id': key, **extra}
                cur.execute(insert_sql('product_supplier', link), link)
            conn.commit()
            return key
        except Exception:
            conn.rollback()
            raise

def update(table, values, keys):
    sql = update_sql(table, values, keys)
    with connect('oltp') as conn, conn.cursor() as cur:
        cur.execute(sql, {**values, **keys})
        if cur.rowcount != 1:
            raise ValueError('Record no longer exists')
        conn.commit()

def delete(table, keys):
    sql = delete_sql(table, keys)
    with connect('oltp') as conn, conn.cursor() as cur:
        try:
            if table in ('sale_item', 'product_supplier'):
                parent = 'sale_id' if table == 'sale_item' else 'product_id'
                cur.execute(f'SELECT COUNT(*) FROM {table} WHERE {parent} = :id', id=keys[parent])
                if cur.fetchone()[0] <= 1:
                    raise ValueError('Cannot remove the last dependent row. Delete the parent if appropriate.')
            if table == 'sale':
                cur.execute('DELETE FROM sale_item WHERE sale_id = :sale_id', keys)
            if table == 'product':
                cur.execute('DELETE FROM product_supplier WHERE product_id = :product_id', keys)
            cur.execute(sql, keys)
            if cur.rowcount != 1:
                raise ValueError('Record no longer exists')
            conn.commit()
        except Exception:
            conn.rollback()
            raise

# Exact source projections for the five dimensions and fact table.
PROJECTIONS = {
    'dim_product': ('product_key, sku, product_name, category_id, category_name, brand_id, brand_name, unit_id, unit_name, current_price',
        '''SELECT p.product_id, p.sku, p.product_name, c.category_id, c.category_name,
        b.brand_id, b.brand_name, u.unit_id, u.unit_name, p.current_price
        FROM supermarket_oltp.product p JOIN supermarket_oltp.category c ON c.category_id=p.category_id
        JOIN supermarket_oltp.brand b ON b.brand_id=p.brand_id
        JOIN supermarket_oltp.unit_of_measure u ON u.unit_id=p.unit_id'''),
    'dim_customer': ('customer_key, first_name, last_name',
        'SELECT customer_id, first_name, last_name FROM supermarket_oltp.customer'),
    'dim_store': ('store_key, store_name, address, city_id, city_name',
        '''SELECT s.store_id, s.store_name, s.address, c.city_id, c.city_name
        FROM supermarket_oltp.store s JOIN supermarket_oltp.city c ON c.city_id=s.city_id'''),
    'dim_employee': ('employee_key, first_name, last_name, hire_date',
        'SELECT employee_id, first_name, last_name, hire_date FROM supermarket_oltp.employee'),
    'dim_date': ('date_key, full_date, day_number, month_number, month_name, month_key, quarter_number, quarter_key, year_number',
        '''SELECT TO_NUMBER(TO_CHAR(d,'YYYYMMDD')), d, EXTRACT(DAY FROM d), EXTRACT(MONTH FROM d),
        TO_CHAR(d,'FMMonth','NLS_DATE_LANGUAGE=English'), TO_NUMBER(TO_CHAR(d,'YYYYMM')),
        CEIL(EXTRACT(MONTH FROM d)/3), EXTRACT(YEAR FROM d)*10+CEIL(EXTRACT(MONTH FROM d)/3), EXTRACT(YEAR FROM d)
        FROM (SELECT start_date+LEVEL-1 d FROM
            (SELECT TRUNC(NVL(MIN(sale_date),SYSDATE),'YYYY') start_date,
             ADD_MONTHS(TRUNC(NVL(MAX(sale_date),SYSDATE),'YYYY'),12)-1 end_date
             FROM supermarket_oltp.sale)
        CONNECT BY LEVEL <= end_date-start_date+1)'''),
    'fact_sales': ('sale_id, product_key, date_key, customer_key, store_key, employee_key, quantity, unit_price, revenue',
        'SELECT sale_id, product_key, date_key, customer_key, store_key, employee_key, quantity, unit_price, revenue FROM v_source_sales'),
}

def reconcile_cursor(cur):
    def scalar(sql):
        cur.execute(sql)
        return cur.fetchone()[0]
    checks = []
    for table, (cols, source) in PROJECTIONS.items():
        target = f'SELECT {cols} FROM {table}'
        missing = scalar(f'SELECT COUNT(*) FROM ({source} MINUS {target})')
        extra = scalar(f'SELECT COUNT(*) FROM ({target} MINUS {source})')
        source_count = scalar(f'SELECT COUNT(*) FROM ({source})')
        target_count = scalar(f'SELECT COUNT(*) FROM {table}')
        checks.append({'table': table, 'source_rows': source_count, 'dw_rows': target_count,
                       'missing_or_changed': missing, 'extra_or_changed': extra,
                       'status': 'PASS' if missing == extra == 0 and source_count == target_count else 'FAIL'})
    source_total = scalar('SELECT NVL(SUM(ROUND(quantity*unit_price,2)),0) FROM supermarket_oltp.sale_item')
    target_total = scalar('SELECT NVL(SUM(revenue),0) FROM fact_sales')
    source_items = scalar('SELECT COUNT(*) FROM supermarket_oltp.sale_item')
    target_items = scalar('SELECT COUNT(*) FROM fact_sales')
    return {'checks': checks, 'source_total': source_total, 'dw_total': target_total,
            'source_items': source_items, 'dw_items': target_items,
            'ok': all(c['status']=='PASS' for c in checks) and source_total==target_total and source_items==target_items}

def reconcile():
    with connect('dw') as conn, conn.cursor() as cur:
        return reconcile_cursor(cur)

def refresh():
    with connect('dw') as conn, conn.cursor() as cur:
        try:
            # READ COMMITTED; one local operator, no concurrent source edits during refresh.
            cur.execute('SET TRANSACTION ISOLATION LEVEL READ COMMITTED')
            cur.callproc('refresh_warehouse')
            result = reconcile_cursor(cur)
            if not result['ok']:
                raise ValueError('ETL reconciliation failed; warehouse refresh rolled back')
            conn.commit()
            return result
        except Exception:
            conn.rollback()
            raise
