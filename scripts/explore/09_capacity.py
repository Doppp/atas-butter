"""Slabs per delivery date vs Order Dates capacity. Aggregates only."""
import sys, collections, openpyxl
from openpyxl.utils import column_index_from_string as CI
wb = openpyxl.load_workbook(sys.argv[1], read_only=True, data_only=True)
def num(v):
    try: return float(v)
    except (TypeError, ValueError): return 0.0
def col(row, c):
    i = CI(c)-1; return row[i] if i < len(row) else None
src = {"Boutiques":("Orders (Boutiques)","T"),"Q2Q3":("Orders (Q2 + Q3)","AZ"),"LastMin":("Last Minute Orders (Q2 + Q3)","T"),"ManualOld":("Manual Orders (Old)","T"),"B2BOld":("B2B (Old)","T")}
agg = collections.defaultdict(collections.Counter)
for k,(t,c) in src.items():
    for row in wb[t].iter_rows(min_row=3, values_only=True):
        if not col(row,"A") or not col(row,"H"): continue
        d = str(col(row,"H")).strip(); s = col(row,"C")
        agg[d][k] += num(col(row,c)); agg[d][f"{k}:{s}"] += num(col(row,c))
print(f"{'date':34} {'sheet':>5} {'max':>5} | {'boutq':>5} {'q2q3':>5} {'lastm':>5} {'manual':>6} {'b2b':>5} | {'paid':>5} {'canc/exp':>8} | over_by(sheet) over_by(paid,all tabs)")
for row in wb["Order Dates"].iter_rows(min_row=2, max_row=27, values_only=True):
    d, cnt, mx = str(row[1]).strip(), num(row[2]), num(row[3])
    a = agg[d]
    paid = sum(v for k,v in a.items() if k.endswith(":Paid"))
    ce = sum(v for k,v in a.items() if k.endswith(":Cancelled") or k.endswith(":Expired"))
    print(f"{d:34} {cnt:5.0f} {mx:5.0f} | {a['Boutiques']:5.0f} {a['Q2Q3']:5.0f} {a['LastMin']:5.0f} {a['ManualOld']:6.0f} {a['B2BOld']:5.0f} | {paid:5.0f} {ce:8.0f} | {cnt-mx:+5.0f} {paid-mx:+5.0f}")
# Promo rows for public codes
c = collections.Counter(str(r[0]).strip() for r in wb["Promo"].iter_rows(min_row=3, values_only=True) if r[0])
print("\nPromo col A code counts (any row):", dict(c))
# new era per-date units (50g eq) paid, by tab
print("\nShopify era: paid orders & slab units per delivery date (50g + 25g counted as units; ABB boxes x3)")
per = collections.defaultdict(collections.Counter)
for t in ["Orders from 1 Sept (New)","Manual Orders (New)","B2B (New)"]:
    for row in wb[t].iter_rows(min_row=3, values_only=True):
        a = str(col(row,"A") or "").strip()
        if not a or a in ("AUTOMATED ENTRIES","MANUAL ENTRY") or not col(row,"H"): continue
        if col(row,"C") != "Paid": continue
        d = str(col(row,"H")).strip()
        u50 = sum(num(x) for x in row[CI("M")-1:CI("S")]); u25 = sum(num(x) for x in row[CI("T")-1:CI("Z")])
        abb = num(col(row,"AG"))
        per[d]["orders"] += 1; per[d]["50g"] += u50; per[d]["25g"] += u25; per[d]["abb_boxes"] += abb; per[d]["$"] += num(col(row,"DD"))
for d,v in per.items(): print(f"  {d:40} " + " ".join(f"{k}={v[k]:.0f}" for k in ("orders","50g","25g","abb_boxes","$")))
