"""Shared PII guard for exploration scripts. Nothing here writes to disk."""
import re

PII_HEADER_WORDS = [
    "name", "email", "e-mail", "phone", "mobile", "contact", "whatsapp", "wa ",
    "address", "unit", "block", "blk", "street", "recipient", "telegram",
    "instagram", "handle", "uen", "message", "note", "remark", "comment",
    "feedback", "html", "body", "link", "url",
]
EMAIL = re.compile(r"[\w.+-]+@[\w-]+\.[\w.]+")
PHONE = re.compile(r"(\+?65[\s-]?)?[689]\d{3}[\s-]?\d{4}")
LONGNUM = re.compile(r"\b\d{7,}\b")
UEN = re.compile(r"\b\d{8,9}[A-Z]\b|\b[TSR]\d{2}[A-Z]{2}\d{4}[A-Z]\b")

def is_pii_header(h):
    h = str(h or "").lower()
    return any(w in h for w in PII_HEADER_WORDS)

import os
_TERMS = os.path.join(os.path.dirname(__file__), "..", "..", "private", "redact-terms.txt")
try:  # extra literal terms to redact (e.g. payee name); kept out of git in private/
    _words = [w.strip() for w in open(_TERMS) if w.strip()]
except OSError:
    _words = []
KNOWN = re.compile("|".join(map(re.escape, _words)) or r"(?!x)x", re.I)
def redact(s, maxlen=140):
    if s is None:
        return None
    s = str(s)
    s = KNOWN.sub("<REDACTED>", s)
    s = EMAIL.sub("<EMAIL>", s)
    s = UEN.sub("<UEN>", s)
    s = PHONE.sub("<PHONE>", s)
    s = LONGNUM.sub("<NUM>", s)
    if len(s) > maxlen:
        s = s[:maxlen] + "…"
    return s

# Google Sheets exports unsupported formulas as
#   =IFERROR(__xludf.DUMMYFUNCTION("<original>"), <cached value>)
# The cached value can contain real customer data, so it is always dropped.
DUMMY_RE = re.compile(r'^=IFERROR\(__xludf\.DUMMYFUNCTION\("((?:[^"]|"")*)"\)\s*,.*$', re.S)

def _parse_dummy(v):
    """Parse DUMMYFUNCTION("a"&"b"...) -> original text; return None if unsure."""
    key = "__xludf.DUMMYFUNCTION("
    i = v.find(key)
    if i < 0: return None
    i += len(key); out = []
    while True:
        if i >= len(v) or v[i] != '"': return None
        i += 1; buf = []
        while i < len(v):
            if v[i] == '"':
                if i + 1 < len(v) and v[i+1] == '"': buf.append('"'); i += 2; continue
                i += 1; break
            buf.append(v[i]); i += 1
        else:
            return None
        out.append("".join(buf))
        if i < len(v) and v[i] == "&": i += 1; continue
        if i < len(v) and v[i] == ")": return "".join(out)
        return None

def clean_formula(v):
    """Return the original formula text with any cached fallback value removed."""
    if hasattr(v, "text"):          # openpyxl ArrayFormula
        v = "{ARRAY}" + str(v.text)
    if not isinstance(v, str):
        return v
    if "DUMMYFUNCTION" in v:
        orig = _parse_dummy(v)
        if orig is None:
            return "<DUMMYFUNCTION formula withheld: could not strip cached value>"
        return "=" + orig + "  [GSHEETS-ONLY]"
    return v
