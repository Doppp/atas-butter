"""Print specific cells' formulas (cleaned + redacted). Usage: 04_cell.py xlsx 'Tab' A1 B2 ..."""
import sys, openpyxl
from pii import redact, clean_formula
wb = openpyxl.load_workbook(sys.argv[1], read_only=False)
ws = wb[sys.argv[2]]
for ref in sys.argv[3:]:
    v = clean_formula(ws[ref].value)
    if isinstance(v, str) and not (v.startswith("=") or v.startswith("{ARRAY}")):
        v = "<literal value withheld>" if ws.cell(row=1, column=ws[ref].column).value and ws[ref].row > 1 else v
    print(f"--- {sys.argv[2]}!{ref}:\n{redact(v, 4000)}\n")
