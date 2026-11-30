"""Aggregate metrics per order tab. Prints counts/sums only; never row contents."""
import sys, re, collections, openpyxl
from openpyxl.utils import column_index_from_string as CI
path = sys.argv[1]
wb = openpyxl.load_workbook(path, read_only=True, data_only=True)
FL7 = ["Unsalted","Salted","Smoked","Kombu","Mala","Yuzu","Gula Melaka"]
NEW = ["US (50g)","SA (50g)","SM (50g)","YZ (50g)","GU (50g)","KB (50g)","ML (50g)",
       "US (25g)","SA (25g)","SM (25g)","YZ (25g)","GU (25g)","KB (25g)","ML (25g)","BM","CR","PP","TP","OF","Bag","ABB"]
def num(v):
    try: return float(v)
    except (TypeError, ValueError): return 0.0
# tab -> (first data row, col map)
OLD = dict(id="A", pay="B", status="C", time="D", date="H", promo_code="K", flav=("L","R"), bm="S", slabs="T", promo="U", price="V", deliv="W", total="X")
Q23 = dict(id="A", pay="B", status="C", time="D", date="H", promo_code="K", flav=("AR","AX"), bm="AY", slabs="AZ", promo="BA", price="BB", deliv="BC", total="BD")
NEWM = dict(id="A", pay="B", status="C", time="D", date="H", promo_code="K", pickup="L", items=("M","AG"), abb=("AH","DA"), promo="DB", deliv="DC", total="DD")
TABS = {
 "Orders (Boutiques)": OLD, "Orders (Q2 + Q3)": Q23, "Last Minute Orders (Q2 + Q3)": OLD,
 "Manual Orders (Old)": OLD, "B2B (Old)": OLD,
 "Orders from 1 Sept (New)": NEWM, "Manual Orders (New)": NEWM, "B2B (New)": NEWM,
}
def g(row, col): 
    i = CI(col) - 1
    return row[i] if i < len(row) else None
def prefix(s):
    m = re.match(r"([A-Za-z-]+?)-?(\d+)$", str(s or "").strip())
    return (m.group(1), int(m.group(2))) if m else (str(s)[:12] if s else None, None)
results = {}
for t, m in TABS.items():
    ws = wb[t]
    st = collections.Counter(); rev = collections.Counter(); deliv = collections.Counter()
    pref = collections.defaultdict(list); dates = collections.Counter(); slabs_by_date = collections.Counter()
    flav = collections.Counter(); promos = collections.Counter(); pickup = collections.Counter()
    nonbundle = 0; nrows = 0; months = collections.Counter(); ids = []
    for r, row in enumerate(ws.iter_rows(min_row=3, values_only=True), start=3):
        idv = g(row, m["id"]); tm = g(row, m["time"])
        if str(idv or "").strip() in ("", "AUTOMATED ENTRIES", "MANUAL ENTRY") or not g(row, m["date"]): continue
        nrows += 1
        s = str(g(row, m["status"]) or "(blank)").strip(); st[s] += 1
        tot = num(g(row, m["total"])); rev[s] += tot; deliv[s] += num(g(row, m["deliv"]))
        p, n = prefix(idv); pref[p].append(n); ids.append(str(idv).strip())
        d = str(g(row, m["date"]) or "").strip(); dates[d] += 1
        if hasattr(tm, "strftime"): months[tm.strftime("%Y-%m")] += 1
        pc = str(g(row, m["promo_code"]) or "").strip().upper()
        if pc: promos[(pc, s)] += 1
        if "flav" in m:
            a, b = CI(m["flav"][0]) - 1, CI(m["flav"][1])
            q = [num(x) for x in row[a:b]]
            for f, x in zip(FL7, q): flav[f] += x if s == "Paid" else 0
            sl = num(g(row, m["slabs"]))
            if s == "Paid": flav["Buttermilk(L)"] += num(g(row, m["bm"]))
            slabs_by_date[(d, s)] += sl
            if sl not in (3, 6, 9, 12) and t in ("Orders (Q2 + Q3)", "Last Minute Orders (Q2 + Q3)"): nonbundle += 1
        else:
            a, b = CI(m["items"][0]) - 1, CI(m["items"][1])
            q = [num(x) for x in row[a:b]]
            for f, x in zip(NEW, q): flav[f] += x if s == "Paid" else 0
            a2, b2 = CI(m["abb"][0]) - 1, CI(m["abb"][1])
            for c in range(a2, b2):
                x = num(row[c]) if c < len(row) else 0
                if x and s == "Paid": flav["ABB-combos"] += x
            pickup[str(g(row, m["pickup"]) or "").strip()] += 1
            units = sum(q[:14])
            slabs_by_date[(d, s)] += units
    results[t] = dict(st=st, rev=rev, deliv=deliv, dates=dates, slabs=slabs_by_date, flav=flav, promos=promos)
    print(f"\n======== {t}: orders={nrows}")
    for p, ns in pref.items():
        ns2 = [x for x in ns if x is not None]
        print(f"  ID prefix {p!r}: n={len(ns)} range={min(ns2) if ns2 else '-'}..{max(ns2) if ns2 else '-'}")
    dup = [k for k, v in collections.Counter(ids).items() if v > 1]
    print(f"  duplicate IDs within tab: {len(dup)}")
    print("  status:", dict(st))
    print("  total $ by status:", {k: round(v, 2) for k, v in rev.items()})
    print("  delivery-fee col $ by status:", {k: round(v, 2) for k, v in deliv.items()})
    print("  timestamp months:", dict(sorted(months.items())))
    print("  delivery dates (n):", len(dates))
    print("  paid mix:", {k: round(v, 1) for k, v in flav.items()})
    print("  promo codes (code,status)->n:", dict(promos.most_common(40)))
    if pickup: print("  delivery/pickup:", dict(pickup))
    if nonbundle: print("  rows with non-bundle slab counts:", nonbundle)
