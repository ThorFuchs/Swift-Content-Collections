"""Real Python csv.reader streaming demonstration of source-native pruning.
Not a Swift Content Collections adapter or a Swift-JSON correctness/benchmark test.
"""
import csv
from io import StringIO
from pathlib import Path
import unittest

HERE=Path(__file__).parents[1]

class BadCSV(Exception): pass

def route_csv(stream,branches):
    """Each branch: name -> {'window': (start,end), 'columns': tuple(columns)}.
    One csv.reader parses every row (including discarded tails), retains selected values only.
    """
    reader=csv.reader(stream,strict=True)
    header=next(reader,None)
    if header is None: raise BadCSV('missing header')
    if len(header)!=len(set(header)): raise BadCSV('duplicate headers')
    results={name:[] for name in branches};locations={name:[] for name in branches}
    for branch in branches.values():
        if set(branch['columns'])-set(header): raise BadCSV('unknown column')
    rows_examined=0
    try:
        for physical_ordinal, cells in enumerate(reader):
            rows_examined+=1
            if len(cells)!=len(header): raise BadCSV('row width mismatch')
            row=dict(zip(header,cells))
            for name,branch in branches.items():
                lo,hi=branch['window']
                if lo<=physical_ordinal<hi:
                    # Columns are projected in original header order, never renamed/coerced.
                    results[name].append({k:row[k] for k in header if k in branch['columns']})
                    locations[name].append(physical_ordinal)
    except csv.Error as exc:
        raise BadCSV(f'CSV syntax: {exc}') from exc
    return results,locations,rows_examined

class CsvPruningTests(unittest.TestCase):
    def setUp(self):
        self.csv_text=(HERE/'fixtures'/'CSV-window-selection.csv').read_text()
        self.branches={
            'listing':{'window':(0,2),'columns':('sku','title')},
            'pricing':{'window':(1,4),'columns':('sku','price','currency')},
        }
    def test_two_branches_one_parse_and_isolated_fields(self):
        data,loc,rows=route_csv(StringIO(self.csv_text),self.branches)
        self.assertEqual(rows,4)
        self.assertEqual(len(data['listing']),2)
        self.assertEqual(len(data['pricing']),3)
        self.assertEqual(set(data['listing'][0]),{'sku','title'})
        self.assertEqual(set(data['pricing'][0]),{'sku','price','currency'})
    def test_original_row_coordinates_preserved(self):
        data,loc,rows=route_csv(StringIO(self.csv_text),self.branches)
        self.assertEqual(loc['pricing'],[1,2,3])
        self.assertEqual(data['pricing'][0]['sku'],'s1')
    def test_values_not_coerced(self):
        data,loc,rows=route_csv(StringIO(self.csv_text),self.branches)
        self.assertEqual(data['pricing'][0]['price'],'13.00')
        self.assertIsInstance(data['pricing'][0]['price'],str)
    def test_selected_prefix_still_checks_late_invalid_tail(self):
        bad='id,title\n1,First\n2,"unterminated\n'
        with self.assertRaises(BadCSV):
            route_csv(StringIO(bad),{'one':{'window':(0,1),'columns':('id',)}})
    def test_unknown_column_fails(self):
        with self.assertRaises(BadCSV):
            route_csv(StringIO(self.csv_text),{'x':{'window':(0,1),'columns':('nonexistent',)}})
    def test_duplicate_header_fails(self):
        with self.assertRaises(BadCSV):
            route_csv(StringIO('sku,sku\na,b\n'),{'x':{'window':(0,1),'columns':('sku',)}})
    def test_empty_selected_window_is_present(self):
        data,loc,rows=route_csv(StringIO(self.csv_text),{'empty':{'window':(2,2),'columns':('sku',)}})
        self.assertEqual(data['empty'],[])
        self.assertEqual(rows,4)
    def test_empty_table_with_only_header(self):
        data,loc,rows=route_csv(StringIO('sku,title\n'),{'x':{'window':(0,2),'columns':('sku',)}})
        self.assertEqual(data['x'],[])
        self.assertEqual(rows,0)

if __name__=='__main__':unittest.main(verbosity=2)
