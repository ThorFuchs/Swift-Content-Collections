#!/usr/bin/env python3
from pathlib import Path
import argparse,sys
from run_check import execute,LANES,ROOT
ap=argparse.ArgumentParser();ap.add_argument('--lane',choices=LANES,required=True);ap.add_argument('--output',type=Path,required=True);a=ap.parse_args()
try:sys.exit(execute('native-faults',a.lane,a.output,argv=['swift','test','--filter','ContentSQLiteStoreTests'],cwd=ROOT))
except (OSError,ValueError) as e:print(str(e),file=sys.stderr);sys.exit(1)
