"""Verify inferred rules against cached values (aggregates only)."""
import sys, re, collections, openpyxl
from openpyxl.utils import column_index_from_string as CI
wb = openpyxl.load_workbook(sys.argv[1], read_only=True, data_only=True)
def num(v):
    try: return float(v)
    except (TypeError, ValueError): return None
def col(row, c):
    i = CI(c)-1; return row[i] if i < len(row) else None
print("-- Q2+Q3: promo code vs applied promo value (BA)")
c = collections.Counter(); sl = collections.Counter(); price = collections.Counter(); dl=collections.Counter()
for row in wb["Orders (Q2 + Q3)"].iter_rows(min_row=3, values_only=True):
    if not col(row,"A") or not col(row,"H"): continue
    c[(str(col(row,"K") or "").upper().strip(), col(row,"BA"))] += 1
    sl[(col(row,"AZ"), col(row,"BB") if col(row,"AY") in (0,None) else "w/BM")] += 1
    dl[col(row,"BC")] += 1
print("  ", dict(c)); print("   slabs->price (no buttermilk):", dict(sl)); print("   delivery fee values:", dict(dl))
print("-- Boutiques: slabs->total")
sl = collections.Counter()
for r,row in enumerate(wb["Orders (Boutiques)"].iter_rows(min_row=3, values_only=True), start=3):
    if col(row,"A") and col(row,"H"): sl[("early" if r<29 else "late", col(row,"T"), col(row,"X") if not col(row,"S") else "w/BM")] += 1
print("  ", dict(sorted(sl.items(), key=str)))
print("-- Last minute: slabs, price")
sl = collections.Counter()
for row in wb["Last Minute Orders (Q2 + Q3)"].iter_rows(min_row=3, values_only=True):
    if col(row,"A") and col(row,"H"): sl[(col(row,"T"), col(row,"V"), col(row,"W"), col(row,"X"))] += 1
print("  ", dict(sl))
print("-- Shopify raw: delivery fee by pickup/subtotal band and 2-digit postcode sector")
ws = wb["Shopify Raw Data"]; hdr=None; band=collections.Counter(); sect=collections.defaultdict(collections.Counter)
for i,row in enumerate(ws.iter_rows(values_only=True)):
    if i==0: hdr=list(row); continue
    if not row[0]: continue
    d=dict(zip(hdr,row)); fee=num(d.get("Delivery Fee")); sub=num(d.get("Subtotal Price")) or 0
    pick = "Pickup" in str(d.get("Delivery Date") or "") or "1pm-4pm" in str(d.get("Delivery Date") or "") or "1pm-6pm" in str(d.get("Delivery Date") or "")
    b = "<60" if sub<60 else "60-89" if sub<90 else "90-119" if sub<120 else "120-149" if sub<150 else ">=150"
    band[(fee, "pickup-slot" if pick else "delivery-slot", b)] += 1
    pc=re.sub(r"\D","",str(d.get("Postal Code") or "")).zfill(6)[:2]
    if not pick: sect[fee][pc]+=1
for k,v in sorted(band.items(), key=str): print("   ",k,v)
for fee,cnt in sect.items(): print("   fee",fee,"sectors:",dict(sorted(cnt.items())))
print("-- Shopify raw: delivery-date slot labels")
lab=collections.Counter()
for i,row in enumerate(ws.iter_rows(values_only=True)):
    if i and row[0]: lab[re.sub(r"^.*\(","(",str(dict(zip(hdr,row)).get("Delivery Date")))] += 1
print("  ", dict(lab))
