"""Infer Shopify SKU unit prices from single-line orders (aggregates only)."""
import sys, re, collections, openpyxl
wb = openpyxl.load_workbook(sys.argv[1], read_only=True, data_only=True)
ws = wb["Shopify Raw Data"]; hdr=None; p=collections.defaultdict(collections.Counter); lines=collections.Counter()
for i,row in enumerate(ws.iter_rows(values_only=True)):
    if i==0: hdr=list(row); continue
    if not row[0]: continue
    d=dict(zip(hdr,row)); its=[x.strip() for x in str(d.get("Order Items") or "").split(",") if x.strip()]
    qs=[float(x) for x in str(d.get("Order Quantities") or "").split(",") if x.strip()]
    lines[len(its)]+=1
    if len(its)==1 and qs:
        key=re.sub(r"Atas Butter Box - .*","Atas Butter Box (any 3)",its[0])
        try: p[key][round(float(d.get("Total Price"))/qs[0],2)]+=1
        except: pass
for k,v in sorted(p.items()): print(f"  {k}: {dict(v)}")
print("  line-items per order:", dict(sorted(lines.items())))
