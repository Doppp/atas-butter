"""Distinct formula patterns per tab/column, with row refs made relative. Redacted."""
import sys, re, collections, openpyxl
from pii import redact, clean_formula
from openpyxl.utils import get_column_letter
path, only = sys.argv[1], (sys.argv[2:] or None)
MAXLEN = int(__import__("os").environ.get("MAXLEN", "500"))
wb = openpyxl.load_workbook(path, data_only=False, read_only=True)
REF = re.compile(r"(?<![A-Za-z_\"])(\$?)([A-Z]{1,3})(\$?)(\d+)(?![\d(])")
DUMMY = re.compile(r'^=IFERROR\(__xludf\.DUMMYFUNCTION\("(.*)"\),.*$', re.S)
QS = re.compile(r"'[^']*'!")
def norm(f, r):
    f = clean_formula(f)
    names = []
    def keep(m):
        names.append(m.group(0)); return f"\x00{len(names)-1}\x00"
    f = QS.sub(keep, f)
    f = _norm(f, r)
    return re.sub(r"\x00(\d+)\x00", lambda m: names[int(m.group(1))], f)
def _norm(f, r):
    def rep(m):
        if m.group(3) == "$": return m.group(0)
        off = int(m.group(4)) - r
        return f"{m.group(1)}{m.group(2)}{{r{off:+d}}}" if off else f"{m.group(1)}{m.group(2)}{{r}}"
    return REF.sub(rep, f)
for ws in wb.worksheets:
    if only and ws.title not in only: continue
    pats = collections.defaultdict(collections.Counter); first = {}
    header = {}
    for r, row in enumerate(ws.iter_rows(values_only=True), start=1):
        for c, v in enumerate(row, start=1):
            if r == 1: header[c] = v
            if hasattr(v, "text"): v = clean_formula(v)
            if isinstance(v, str) and (v.startswith("=") or v.startswith("{ARRAY}")):
                n = norm(v, r)
                pats[c][n] += 1
                first.setdefault((c, n), r)
    if not pats: continue
    print(f"\n######## {ws.title}")
    for c in sorted(pats):
        for n, k in pats[c].most_common(4):
            print(f"  [{get_column_letter(c)} {redact(header.get(c),30)!r}] x{k} from r{first[(c,n)]}: {redact(n, MAXLEN)}")
        if len(pats[c]) > 4: print(f"  [{get_column_letter(c)}] ... {len(pats[c])-4} more variants")
