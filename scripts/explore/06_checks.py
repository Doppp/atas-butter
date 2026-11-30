"""Targeted aggregate checks (counts/sums only)."""
import sys, re, collections, openpyxl
from openpyxl.utils import column_index_from_string as CI
wb = openpyxl.load_workbook(sys.argv[1], read_only=True, data_only=True)
def num(v):
    try: return float(v)
    except (TypeError, ValueError): return None
def col(row, c):
    i = CI(c)-1; return row[i] if i < len(row) else None
# 1) PAYMENT column vs computed totals
for t, tot, dl in [("Orders (Boutiques)","X","W"),("Orders (Q2 + Q3)","BD","BC"),("Last Minute Orders (Q2 + Q3)","X","W"),("Manual Orders (Old)","X","W"),("B2B (Old)","X","W")]:
    c = collections.Counter(); sp=st=sd=0
    for row in wb[t].iter_rows(min_row=3, values_only=True):
        if not col(row,"A") or col(row,"C") != "Paid": continue
        p, x, d = num(col(row,"B")), num(col(row,"X" if tot=="X" else tot)) or 0, num(col(row,dl)) or 0
        if p is None: c["payment blank/non-numeric"] += 1; continue
        sp += p; st += x; sd += d
        if abs(p - x) < 0.01: c["payment == total"] += 1
        elif abs(p - (x + d)) < 0.01: c["payment == total+delivery"] += 1
        else: c["other"] += 1
    print(f"{t}: {dict(c)}  sum(payment)={sp:.2f} sum(total)={st:.2f} sum(deliv)={sd:.2f}")
# 2) Shopify-era tab population
ws = wb["Orders from 1 Sept (New)"]
types = collections.Counter(); ids = []
for r,row in enumerate(ws.iter_rows(min_row=2, values_only=True), start=2):
    a = col(row,"A")
    if a: ids.append(str(a)); types[type(col(row,"D")).__name__] += 1
print("New tab: rows with ID:", len(ids), "D types:", dict(types), "first/last id:", ids[1] if len(ids)>1 else None, ids[-1] if ids else None)
# 3) cross-tab duplicate IDs
allids = collections.defaultdict(set)
for t in ["Orders (Boutiques)","Orders (Q2 + Q3)","Last Minute Orders (Q2 + Q3)","Manual Orders (Old)","B2B (Old)","Orders from 1 Sept (New)","Manual Orders (New)","B2B (New)"]:
    for row in wb[t].iter_rows(min_row=3, values_only=True):
        a = col(row,"A")
        if a and str(a).strip() and col(row,"H"): allids[str(a).strip()].add(t)
x = {k:v for k,v in allids.items() if len(v)>1}
print("IDs appearing in >1 tab:", len(x), collections.Counter(tuple(sorted(v)) for v in x.values()))
# Boutiques ID overrides
ws = wb["Orders (Boutiques)"]; nf = 0
