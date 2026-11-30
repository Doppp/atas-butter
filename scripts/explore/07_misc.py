"""Aggregates for promo, gift box, Shopify raw, BFSTGE23, misc tabs. Counts only."""
import sys, re, collections, openpyxl
from openpyxl.utils import column_index_from_string as CI
from pii import redact
wb = openpyxl.load_workbook(sys.argv[1], read_only=True, data_only=True)
def num(v):
    try: return float(v)
    except (TypeError, ValueError): return 0.0
def col(row, c):
    i = CI(c)-1; return row[i] if i < len(row) else None
print("== Promo code table (J:M) ==")
for row in wb["Promo"].iter_rows(min_row=1, values_only=True):
    j = col(row,"J")
    if j: print("  ", [redact(x,90) for x in (j, col(row,"K"), col(row,"L"), col(row,"M"))])
c = collections.Counter(); v = collections.Counter(); over = collections.Counter()
for row in wb["Promo"].iter_rows(min_row=3, values_only=True):
    if col(row,"B"):
        c[col(row,"A")] += 1; v[(col(row,"A"), col(row,"G"))] += 1
        if num(col(row,"F")) > num(col(row,"E")) and col(row,"E") not in (None,""): over[col(row,"A")] += 1
print("  email-whitelist rows per code:", dict(c)); print("  validity:", dict(v)); print("  rows where count>max:", dict(over))
print("== Boutiques Gift Box ==")
st = collections.Counter(); boxes = collections.Counter(); rev = 0; dd = collections.Counter(); mode = collections.Counter(); flav = collections.Counter(); n=0; od = collections.Counter()
for r,row in enumerate(wb["Boutiques Gift Box"].iter_rows(min_row=2, max_row=501, values_only=True), start=2):
    if not col(row,"A"): continue
    n += 1; e = num(col(row,"E")); boxes[int(e)] += 1; rev += num(col(row,"AJ"))
    d = col(row,"C"); dd[d.strftime("%Y-%m-%d") if hasattr(d,"strftime") else str(d)] += 1
    o = col(row,"B"); od[o.strftime("%Y-%m") if hasattr(o,"strftime") else str(o)] += 1
    mode[col(row,"D")] += 1
    for i in range(CI("F")-1, CI("W")): 
        x = row[i] if i < len(row) else None
        if x: flav[str(x).strip()] += 1
print(f"  orders={n} revenue={rev:.2f} boxes/order={dict(boxes)} mode={dict(mode)}")
print("  delivery dates:", dict(sorted(dd.items()))); print("  order months:", dict(od)); print("  slab flavours:", dict(flav))
print("  summary block rows 503-515 (labels+values):")
for r,row in enumerate(wb["Boutiques Gift Box"].iter_rows(min_row=502, max_row=515, values_only=True), start=502):
    vals = [redact(x,25) for x in row[:8] if x is not None]
    if vals: print("   ", r, vals)
print("== Shopify Raw Data ==")
ws = wb["Shopify Raw Data"]; hdr = None; n=0; disc=collections.Counter(); df=collections.Counter(); s=collections.Counter(); items=collections.Counter(); dates=collections.Counter()
for r,row in enumerate(ws.iter_rows(values_only=True)):
    if r == 0: hdr = list(row); continue
    if not row[0]: continue
    n += 1; d = dict(zip(hdr,row))
    disc[str(d.get("Discount Code") or "").upper()] += 1; df[num(d.get("Delivery Fee"))] += 1
    for k in ("Total Price","Total Discounts","Subtotal Price","Final Price","Delivery Fee"): s[k] += num(d.get(k))
    for it,q in zip(str(d.get("Order Items") or "").split(","), str(d.get("Order Quantities") or "").split(",")):
        items[re.sub(r"\s+"," ",it.strip())[:60]] += num(q)
    dates[str(d.get("Delivery Date"))[:40]] += 1
print(f"  orders={n} id range: see below; sums={ {k:round(v,2) for k,v in s.items()} }")
print("  delivery fee values:", dict(df)); print("  discount codes:", dict(disc))
print("  distinct items:", len(items)); 
for k,v in items.most_common(60): print("    ", repr(k), v)
print("  distinct delivery-date strings:", len(dates))
print("== BFSTGE23 (Data) ==")
ws = wb["BFSTGE23 (Data)"]; n=0; dp=collections.Counter(); dt=collections.Counter(); fl=collections.Counter(); pre=collections.Counter()
for row in ws.iter_rows(min_row=3, values_only=True):
    if not row[0]: continue
    n+=1; dp[col(row,"L")]+=1; d=col(row,"B"); dt[d.strftime("%Y-%m-%d") if hasattr(d,"strftime") else str(d)]+=1
    pre[re.sub(r"\d+$","",str(row[0]))]+=1
    for c,f in zip("MNOPQRS",["US","SA","SM","YZ","GU","KB","ML"]): fl[f]+=num(col(row,c))
print(f"  rows={n} id prefixes={dict(pre)} delivery/pickup={dict(dp)} dates={dict(dt)} slabs={dict(fl)}")
for t in ["Tasting Feedback Form Responses","Emails","Emails 2","Waitlist(kiv delete)","Orders(kiv delete)","Order Responses (Boutiques)","Order Responses (Q2 + Q3)","Last Minute Responses (Q2 + Q3)","WhatsApp"]:
    n = sum(1 for row in wb[t].iter_rows(min_row=2, values_only=True) if any(x not in (None,"") for x in row[:4]))
    print(f"== {t}: data rows={n}")
ws = wb["Emails 2"]; u = sum(1 for row in ws.iter_rows(min_row=2, values_only=True) if row[1]); dup = sum(1 for row in ws.iter_rows(min_row=2, values_only=True) if num(row[2])>0)
print(f"   Emails 2: unique-email rows={u}, rows flagged duplicate={dup}")
