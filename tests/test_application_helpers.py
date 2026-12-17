import sys
import unittest
from pathlib import Path
from decimal import Decimal
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/'application'))
import db
from reports import REPORTS, year_bounds

class Helpers(unittest.TestCase):
    def test_tables(self):
        self.assertEqual(len(db.TABLES),13)
        for table,(keys,_) in db.TABLES.items():
            self.assertTrue(set(keys).issubset(db.columns(table)))
            values = dict.fromkeys(db.editable(table,True))
            self.assertIn('INSERT INTO '+table,db.insert_sql(table,values))
            update = dict.fromkeys(db.editable(table,False))
            pk = dict.fromkeys(keys)
            self.assertIn(' WHERE ',db.update_sql(table,update,pk))
            self.assertIn(' WHERE ',db.delete_sql(table,pk))
    def test_numeric(self):
        self.assertEqual(db.parse_value('unit_price','12.50'),Decimal('12.50'))
        for value in ('0','-1','1.001','NaN','Infinity','100000000'):
            with self.assertRaises(ValueError): db.parse_value('unit_price',value)
        self.assertEqual(db.parse_value('quantity','0.125'),Decimal('0.125'))
        self.assertEqual(db.parse_value('product_id','1'),1)
    def test_required(self):
        self.assertIsNone(db.parse_value('email',''))
        with self.assertRaises(ValueError): db.parse_value('product_name','')
        with self.assertRaises(ValueError): db.parse_value('store_id','0')
        with self.assertRaises(ValueError): db.parse_value('sale_date','invalid')
    def test_date(self):
        self.assertEqual(db.parse_value('sale_date','2026-12-17 13:15:00').hour,13)
    def test_reports(self):
        self.assertEqual(len(REPORTS),5)
        self.assertEqual(year_bounds(2025),{'start_key':20250101,'end_key':20251231})
        for sql in REPORTS.values():
            self.assertIn(':start_key',sql)
            self.assertIn(':end_key',sql)
    def test_projections(self):
        self.assertEqual(len(db.PROJECTIONS),6)
        self.assertIn('fact_sales',db.PROJECTIONS)
    def test_allowlist(self):
        with self.assertRaises(KeyError): db.insert_sql('unknown_table',{})
        with self.assertRaises(ValueError): db.delete_sql('sale',{'bad_key':1})

if __name__=='__main__': unittest.main()
