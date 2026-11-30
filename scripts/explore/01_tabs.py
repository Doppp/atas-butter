"""List every tab: dimensions, formula cell count, header row (redacted)."""
import sys, openpyxl
from pii import redact
path = sys.argv[1]
wb = openpyxl.load_workbook(path, data_only=False, read_only=True)
for ws in wb.worksheets:
    nform = 0; nval = 0; header = None; rows = 0
    for i, row in enumerate(ws.iter_rows(values_only=True)):
        if i == 0:
            header = [redact(c, 40) for c in row]
        if any(c is not None for c in row):
            rows += 1
        for c in row:
            if isinstance(c, str) and c.startswith("="): nform += 1
            elif c is not None: nval += 1
    while header and header[-1] is None: header.pop()
    print(f"### {ws.title!r} dims={ws.max_row}x{ws.max_column} nonempty_rows={rows} formulas={nform} values={nval} state={ws.sheet_state}")
    print("   header:", header[:60] if header else None, "(+%d more)" % (len(header)-60) if header and len(header)>60 else "")
