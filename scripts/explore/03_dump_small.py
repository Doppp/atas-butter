"""Dump small, non-PII config tabs cell by cell (formula + cached value). Redacted."""
import sys, openpyxl
from pii import redact, clean_formula
path, tabs = sys.argv[1], sys.argv[2:]
wf = openpyxl.load_workbook(path, data_only=False, read_only=True)
wv = openpyxl.load_workbook(path, data_only=True, read_only=True)
for t in tabs:
    print(f"######## {t}")
    for rf, rv in zip(wf[t].iter_rows(), wv[t].iter_rows()):
        cells = []
        for cf, cv in zip(rf, rv):
            if cf.value is None: continue
            v = clean_formula(cf.value)
            f = v if isinstance(v, str) and (v.startswith('=') or v.startswith('{ARRAY}')) else None
            cells.append(f"{cf.coordinate}={redact(cv.value,60)!r}" + (f" ⟵{redact(f,160)}" if f and len(cells)<3 else ""))
        if cells: print("  " + " | ".join(cells))
