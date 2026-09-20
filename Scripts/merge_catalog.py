#!/usr/bin/env python3
"""Merge validated batch files into PillBuddy/Catalog/medications.json.

Usage: Scripts/merge_catalog.py <base.json> <batch1.json> [batch2.json ...]
The base is the catalog without the new entries (kept so the merge can be re-run after edits).
New entries are appended in batch order. Fails if any id collides or the result doesn't validate.
"""
import json, subprocess, sys, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "PillBuddy", "Catalog", "medications.json")

base_path, batches = sys.argv[1], sys.argv[2:]
meds = json.load(open(base_path))
ids = {m["id"] for m in meds}
added = 0
for b in batches:
    for m in json.load(open(b)):
        if m["id"] in ids:
            sys.exit(f"FAIL: duplicate id {m['id']} in {b}")
        ids.add(m["id"]); meds.append(m); added += 1
tmp = OUT + ".tmp"
with open(tmp, "w") as f:
    f.write(json.dumps(meds, indent=2, ensure_ascii=False) + "\n")
# Validate before replacing: the app decodes this file all-or-nothing.
code = subprocess.call([sys.executable, os.path.join(ROOT, "Scripts", "validate_catalog.py"), tmp])
if code != 0:
    os.remove(tmp)
    sys.exit(f"FAIL: merged catalog did not validate; {OUT} left unchanged")
os.replace(tmp, OUT)
print(f"merged {added} new medication(s); catalog now {len(meds)}")
