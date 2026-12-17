"""Database operations for the local supermarket demonstration."""
import os
from contextlib import contextmanager
from datetime import datetime
from decimal import Decimal, InvalidOperation
from pathlib import Path

import oracledb
from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parents[1] / '.env')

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
SCALES = {'current_price': 2, 'unit_price': 2, 'supply_price': 2, 'quantity': 3}
DATES = {'sale_date', 'hire_date'}

def columns(table):
    keys, fields = TABLES[table]
    return keys + tuple(fields.split())

def editable(table, inserting):
    keys, fields = TABLES[table]
    return (keys if inserting and len(keys) > 1 else ()) + tuple(fields.split())

def parse_value(column, raw):
    value = '' if raw is None else str(raw).strip()
    if not value:
        if column in ('email', 'phone'):
            return None
        raise ValueError(f'{column} is required')
    if column.endswith('_id'):
        result = int(value)
        if result <= 0:
            raise ValueError(f'{column} must be positive')
        return result
    if column in SCALES:
        scale = SCALES[column]
        try:
            result = Decimal(value)
        except InvalidOperation as exc:
            raise ValueError(f'Invalid number for {column}') from exc
        if not result.is_finite() or not 0 < result < 10 ** (10 - scale):
            raise ValueError(f'{column} must be positive and fit NUMBER(10,{scale})')
        if result != round(result, scale):
            raise ValueError(f'{column} allows at most {scale} decimal places')
        return result
    if column in DATES:
        result = datetime.fromisoformat(value)
        if result.tzinfo is not None:
            raise ValueError('Enter a local date/time without a timezone')
        return result.replace(microsecond=0)
    return value

@contextmanager
def cursor(role, write=False):
    user, key = {'oltp': ('SUPERMARKET_OLTP', 'OLTP_PASSWORD'),
                 'dw': ('SUPERMARKET_DW', 'DW_PASSWORD')}[role]
    password = os.getenv(key)
    if not password:
        raise ValueError(f'Missing {key} in .env')
    with oracledb.connect(user=user, password=password,
                          dsn=os.getenv('ORACLE_DSN', '127.0.0.1:1521/DWBI_PDB'),
                          tcp_connect_timeout=10) as conn, conn.cursor() as cur:
        # Closing the connection rolls back any uncommitted changes on error.
        yield cur
        if write:
            conn.commit()

def query(role, sql, params=None):
    with cursor(role) as cur:
        cur.execute(sql, params or {})
        return [col[0].lower() for col in cur.description], cur.fetchall()

def page(table, offset=0, size=25, search=None):
    keys, _ = TABLES[table]
    where = '' if search is None else f' WHERE {keys[0]} = :search_id'
    params = {} if search is None else {'search_id': int(search)}
    sql = f'''SELECT {", ".join(columns(table))}, COUNT(*) OVER () AS total_rows
              FROM {table}{where} ORDER BY {", ".join(keys)}
              OFFSET :off ROWS FETCH NEXT :lim ROWS ONLY'''
    names, rows = query('oltp', sql, {**params, 'off': offset, 'lim': size})
    total = int(rows[0][-1]) if rows else 0
    if not rows and offset:
        _, counts = query('oltp', f'SELECT COUNT(*) FROM {table}{where}', params)
        total = int(counts[0][0])
    return names[:-1], [row[:-1] for row in rows], total

def choices(column):
    table, label = REFERENCES[column]
    _, rows = query('oltp', f'SELECT {column}, {label} FROM {table} ORDER BY {column}')
    return {int(i): str(name) for i, name in rows}

def insert_sql(table, values):
    names = editable(table, True)
    if set(values) != set(names):
        raise ValueError('Unexpected insert fields')
    binds = ', '.join(':' + name for name in names)
    return f'INSERT INTO {table} ({", ".join(names)}) VALUES ({binds})'

def key_filter(table, keys):
    pk = TABLES[table][0]
    if set(keys) != set(pk):
        raise ValueError('Unexpected primary key')
    return ' AND '.join(f'{name} = :{name}' for name in pk)

def update_sql(table, values, keys):
    names = editable(table, False)
    if set(values) != set(names):
        raise ValueError('Unexpected update fields')
    fields = ', '.join(f'{name} = :{name}' for name in names)
    return f'UPDATE {table} SET {fields} WHERE {key_filter(table, keys)}'

def delete_sql(table, keys):
    return f'DELETE FROM {table} WHERE {key_filter(table, keys)}'

# These parents and their first child are inserted in the same transaction.
CHILDREN = {'sale': 'sale_item', 'product': 'product_supplier'}

def create(table, values, extra=None):
    sql = insert_sql(table, values)
    keys = TABLES[table][0]
    with cursor('oltp', write=True) as cur:
        if len(keys) > 1:
            cur.execute(sql, values)
            return tuple(values[k] for k in keys)

        new_id = cur.var(int)
        cur.execute(sql + f' RETURNING {keys[0]} INTO :new_id', {**values, 'new_id': new_id})
        key = int(new_id.getvalue()[0])
        if table in CHILDREN:
            child = CHILDREN[table]
            if not extra:
                raise ValueError(f'A {table} requires at least one {child} record')
            item = {**extra, keys[0]: key}
            cur.execute(insert_sql(child, item), item)
        return key

def update(table, values, keys):
    sql = update_sql(table, values, keys)
    with cursor('oltp', write=True) as cur:
        cur.execute(sql, {**values, **keys})
        if cur.rowcount != 1:
            raise ValueError('Record no longer exists')

def delete(table, keys):
    sql = delete_sql(table, keys)
    with cursor('oltp', write=True) as cur:
        if table in CHILDREN.values():
            parent_id = TABLES[table][0][0]
            cur.execute(f'SELECT COUNT(*) FROM {table} WHERE {parent_id} = :id', id=keys[parent_id])
            if cur.fetchone()[0] <= 1:
                raise ValueError('Cannot remove the last dependent row. Delete the parent if appropriate.')
        if table in CHILDREN:
            cur.execute(f'DELETE FROM {CHILDREN[table]} WHERE {key_filter(table, keys)}', keys)
        cur.execute(sql, keys)
        if cur.rowcount != 1:
            raise ValueError('Record no longer exists')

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
        'SELECT * FROM v_source_sales'),
}

def reconcile_cursor(cur):
    checks = []
    for table, (cols, source) in PROJECTIONS.items():
        cur.execute(f'''WITH src ({cols}) AS ({source}), dest AS (SELECT {cols} FROM {table})
            SELECT (SELECT COUNT(*) FROM src), (SELECT COUNT(*) FROM dest),
                   (SELECT COUNT(*) FROM (SELECT * FROM src MINUS SELECT * FROM dest)),
                   (SELECT COUNT(*) FROM (SELECT * FROM dest MINUS SELECT * FROM src))
            FROM dual''')
        source_count, target_count, missing, extra = cur.fetchone()
        match = missing == extra == 0 and source_count == target_count
        checks.append({'table': table, 'source_rows': source_count, 'dw_rows': target_count,
                       'missing_or_changed': missing, 'extra_or_changed': extra,
                       'status': 'PASS' if match else 'FAIL'})

    cur.execute('''SELECT COUNT(*), NVL(SUM(ROUND(quantity * unit_price, 2)), 0)
                   FROM supermarket_oltp.sale_item''')
    source_items, source_total = cur.fetchone()
    cur.execute('SELECT COUNT(*), NVL(SUM(revenue), 0) FROM fact_sales')
    target_items, target_total = cur.fetchone()
    ok = source_items == target_items and source_total == target_total
    return {'checks': checks, 'source_total': source_total, 'dw_total': target_total,
            'source_items': source_items, 'dw_items': target_items,
            'ok': ok and all(c['status'] == 'PASS' for c in checks)}

def reconcile():
    with cursor('dw') as cur:
        return reconcile_cursor(cur)

def refresh():
    with cursor('dw', write=True) as cur:
        cur.execute('SET TRANSACTION ISOLATION LEVEL READ COMMITTED')
        cur.callproc('refresh_warehouse')
        result = reconcile_cursor(cur)
        if not result['ok']:
            raise ValueError('ETL reconciliation failed; warehouse refresh rolled back')
        return result
