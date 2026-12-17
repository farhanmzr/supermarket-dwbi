"""Live integration test. Creates isolated test records, then removes only those records.
Run while no other operator is editing OLTP or running ETL.
"""
import sys
from pathlib import Path
from datetime import datetime
from decimal import Decimal
from uuid import uuid4
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'application'))
import db
from reports import REPORTS, year_bounds

created = []

def check(condition, message):
    if not condition:
        raise AssertionError(message)
    print('PASS:', message)

def amount(value):
    return Decimal(str(value)).quantize(Decimal('0.01'))

def new(table, values, extra=None):
    result = db.create(table, values, extra)
    pk = db.TABLES[table][0]
    keys = dict(zip(pk, result if isinstance(result,tuple) else (result,)))
    created.append((table, keys))
    read(table,keys)
    return result

def read(table,keys):
    # Identifiers come from the schema allowlist and generated primary keys.
    cols = db.columns(table)
    names, rows = db.query('oltp', f'SELECT {", ".join(cols)} FROM {table} WHERE '+ ' AND '.join(k+'=:'+k for k in keys),keys)
    check(len(rows)==1, f'{table}: read {keys}')
    return dict(zip(names,rows[0]))

def change(table, values, keys):
    db.update(table,values,keys)
    row=read(table,keys)
    for key,value in values.items():
        if isinstance(value,Decimal):
            check(Decimal(str(row[key]))==value,f'{table}: update {key}')
        else:
            check(row[key]==value,f'{table}: update {key}')

def remove(table, keys):
    db.delete(table,keys)
    _,rows=db.query('oltp',f'SELECT COUNT(*) FROM {table} WHERE '+' AND '.join(k+'=:'+k for k in keys),keys)
    check(rows[0][0]==0,f'{table}: delete')
    created.remove((table,keys))

def run():
    tag='Test'+uuid4().hex[:8]
    initial=db.reconcile()
    check(initial['ok'],'Initial DW reconciliation')
    base=amount(initial['dw_total'])
    count=initial['dw_items']
    for role, expected in [('oltp','SUPERMARKET_OLTP'),('dw','SUPERMARKET_DW')]:
        _,rows=db.query(role,"SELECT USER, SYS_CONTEXT('USERENV','CON_NAME') FROM dual")
        check(tuple(rows[0])==(expected,'DWBI_PDB'),f'{role} connection')
    # Existing seed product and supplier are referenced but never edited or deleted.
    for table,key in [('product','product_id'),('supplier','supplier_id')]:
        _,rows=db.query('oltp',f'SELECT COUNT(*) FROM {table} WHERE {key}=1')
        check(rows[0][0]==1,f'Existing seed {table} 1')
    error=None
    try:
        city=new('city',{'city_name':tag+' City'})
        store=new('store',{'store_name':tag+' Store','address':'Test address','city_id':city})
        customer=new('customer',{'first_name':tag,'last_name':'Customer','email':tag+'@example.com'})
        employee=new('employee',{'first_name':tag,'last_name':'Employee','hire_date':datetime(2020,1,1)})
        cat=new('category',{'category_name':tag+' Category'})
        brand=new('brand',{'brand_name':tag+' Brand'})
        supplier=new('supplier',{'supplier_name':tag+' Supplier','phone':None,'email':tag+'s@example.com'})
        payment=new('payment_method',{'method_name':tag+' Payment'})
        unit=new('unit_of_measure',{'unit_name':tag+' Unit','abbreviation':tag[-8:]})
        product=new('product',{'sku':tag,'product_name':tag+' Product','category_id':cat,'brand_id':brand,'unit_id':unit,'current_price':Decimal('10.00')}, {'supplier_id':supplier,'supply_price':Decimal('5.00')})
        ps=new('product_supplier',{'product_id':product,'supplier_id':1,'supply_price':Decimal('6.00')})
        sale=new('sale',{'sale_date':datetime(2026,12,16,12),'customer_id':customer,'store_id':store,'employee_id':employee,'payment_method_id':payment}, {'product_id':product,'quantity':Decimal('2'),'unit_price':Decimal('10.00')})
        item=new('sale_item',{'sale_id':sale,'product_id':1,'quantity':Decimal('1'),'unit_price':Decimal('5.00')})
        stale=db.reconcile()
        check(not stale['ok'],'Insert produces detectable stale warehouse')
        after=db.refresh()
        check(after['ok'] and after['dw_items']==count+2 and amount(after['dw_total'])==base+25,'Insert propagation: +2 facts, +25 RON')
        # Update each of the 13 tables; preserve immutable primary keys.
        for table, keys in list(created):
            current=read(table,keys)
            values={name:current[name] for name in db.editable(table,False)}
            field={'city':'city_name','store':'address','customer':'last_name','employee':'last_name','category':'category_name','brand':'brand_name','supplier':'supplier_name','payment_method':'method_name','unit_of_measure':'unit_name','product':'product_name','sale':'sale_date','sale_item':'quantity','product_supplier':'supply_price'}[table]
            values[field] = (datetime(2026,12,16,13) if table=='sale' else Decimal('3') if table=='sale_item' else Decimal('7.00') if table=='product_supplier' else str(values[field])+' Updated')
            change(table,values,keys)
        check(not db.reconcile()['ok'],'Update produces detectable stale warehouse')
        after=db.refresh()
        check(after['ok'] and after['dw_items']==count+2 and amount(after['dw_total'])==base+35,'Update propagation: +35 RON vs baseline')
        for report,sql in REPORTS.items():
            _,rows=db.query('dw',sql,year_bounds('All years'))
            check(bool(rows),report+' executes')
        for table,keys in reversed(created.copy()):
            remove(table,keys)
        check(not db.reconcile()['ok'],'Delete produces detectable stale warehouse')
        after=db.refresh()
        check(after['ok'] and after['dw_items']==count and amount(after['dw_total'])==base,'Delete propagation restores baseline')
    except Exception as exc:
        error=exc
    finally:
        # Never delete a record that was not explicitly created by this test.
        if created:
            print('Cleaning up remaining test records...')
            for table,keys in reversed(created.copy()):
                try: remove(table,keys)
                except Exception as exc: print('CLEANUP FAILED',table,keys,exc)
            try:
                final=db.refresh()
                print('Cleanup reconciliation:',final['ok'])
            except Exception as exc: print('CLEANUP REFRESH FAILED:',exc)
    if error: raise error
    print('APPLICATION ORACLE INTEGRATION: PASS')

if __name__=='__main__':
    if '--run' not in sys.argv:
        print('Run with --run to create and remove isolated temporary test records.'); sys.exit(2)
    run()
