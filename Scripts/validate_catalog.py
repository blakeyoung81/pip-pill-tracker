#!/usr/bin/env python3
"""Strict validator for Pip's medication catalog.

The app decodes medications.json all-or-nothing: one malformed entry and the whole
catalog is empty. This mirrors the Swift types in PillBuddy/Models/Catalog.swift and
adds the content rules the UI depends on (unique SwiftUI ids, valid SF Symbols,
chip-sized dose labels, schedule consistency).

Usage:
  Scripts/validate_catalog.py                          # validate the bundled catalog
  Scripts/validate_catalog.py batch.json [--new]       # validate a batch; --new = must not collide with the catalog, education required
"""
import json, plistlib, re, sys, os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "PillBuddy", "Catalog", "medications.json")
GLYPHS = "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist"

COLORS = {"pink", "coral", "blue", "red", "teal", "purple", "amber", "green", "gray"}
SCHEDULES = {"daily", "pack", "weekly", "interval", "asNeeded"}
USER_SCHEDULES = {"daily", "weekly", "asNeeded"}
CONTROLLED = {"II", "III", "IV", "V"}
ANIMATIONS = {"generic", "oral_contraceptive", "progestin_only_pill", "isotretinoin", "atorvastatin", "lisinopril", "metformin"}
TOP_KEYS = {"id", "genericName", "brandNames", "drugClass", "color", "symbol", "scheduleType", "defaultDose", "doseOptions",
            "defaultTimes", "withFood", "foodNote", "typicalDurationDays", "postCourseContraceptionDays", "searchTerms",
            "featured", "education", "intervalDays", "allowedSchedules", "minHoursBetween", "maxDosesPerDay", "controlledSchedule", "doseLimits"}
EDU_KEYS = {"tagline", "whatItIsFor", "howItWorks", "howToTake", "missedDose", "commonSideEffects", "callDoctorIf",
            "doNots", "facts", "quiz", "animation", "courseNote"}


def load_symbols():
    try:
        d = plistlib.load(open(GLYPHS, "rb"))
    except Exception:
        return None
    rel = d["year_to_release"]
    ok = set()
    for name, year in d["symbols"].items():
        ios = rel.get(year, {}).get("iOS", "99")
        major, *rest = ios.split(".")
        if (int(major), int(rest[0]) if rest else 0) <= (17, 0):
            ok.add(name)
    return ok


SYMBOLS = load_symbols()


class Report:
    def __init__(self):
        self.errors = []

    def err(self, where, msg):
        self.errors.append(f"{where}: {msg}")


def is_str(v, maxlen=None, allow_empty=False):
    if not isinstance(v, str):
        return False
    if not allow_empty and not v.strip():
        return False
    return maxlen is None or len(v) <= maxlen


def check_text(r, where, v, maxlen):
    if not is_str(v, maxlen):
        r.err(where, f"must be a non-empty string of at most {maxlen} chars (got {len(v) if isinstance(v, str) else type(v).__name__})")
        return
    if "—" in v:
        r.err(where, "no em dashes; use a period, comma or colon")
    if v != v.strip():
        r.err(where, "leading/trailing whitespace")
    if re.search(r"consult (with )?your (health ?care|healthcare) (provider|professional)", v, re.I):
        r.err(where, "boilerplate 'consult your healthcare provider'; say who and when instead (your doctor, your pharmacist, 911)")


def check_symbol(r, where, name):
    if not is_str(name):
        r.err(where, "symbol must be a string")
    elif SYMBOLS is not None and name not in SYMBOLS:
        r.err(where, f"'{name}' is not an SF Symbol available on iOS 17")


def check_unique(r, where, items):
    seen = set()
    for x in items:
        if x in seen:
            r.err(where, f"duplicate entry '{x[:50]}' (SwiftUI uses these as ids)")
        seen.add(x)


def check_rules(r, where, rules, lo, hi):
    if not isinstance(rules, list) or not (lo <= len(rules) <= hi):
        r.err(where, f"must be a list of {lo}-{hi} items")
        return
    for i, x in enumerate(rules):
        w = f"{where}[{i}]"
        if not isinstance(x, dict) or set(x) != {"title", "detail", "symbol"}:
            r.err(w, "must be exactly {title, detail, symbol}")
            continue
        check_text(r, w + ".title", x["title"], 90)
        check_text(r, w + ".detail", x["detail"], 280)
        check_symbol(r, w + ".symbol", x["symbol"])
    check_unique(r, where + " titles", [x.get("title", "") for x in rules if isinstance(x, dict)])


def check_strings(r, where, items, lo, hi, maxlen):
    if not isinstance(items, list) or not (lo <= len(items) <= hi):
        r.err(where, f"must be a list of {lo}-{hi} strings")
        return
    for i, s in enumerate(items):
        check_text(r, f"{where}[{i}]", s, maxlen)
    check_unique(r, where, [s for s in items if isinstance(s, str)])


def check_education(r, where, e, schedule):
    if not isinstance(e, dict):
        r.err(where, "education must be an object")
        return
    missing, extra = EDU_KEYS - set(e), set(e) - EDU_KEYS
    if missing: r.err(where, f"missing keys {sorted(missing)}")
    if extra: r.err(where, f"unknown keys {sorted(extra)}")
    check_text(r, where + ".tagline", e.get("tagline"), 70)
    check_text(r, where + ".whatItIsFor", e.get("whatItIsFor"), 260)
    check_strings(r, where + ".howItWorks", e.get("howItWorks"), 2, 4, 360)
    check_strings(r, where + ".howToTake", e.get("howToTake"), 3, 7, 220)
    check_rules(r, where + ".missedDose", e.get("missedDose"), 2, 3)
    check_strings(r, where + ".commonSideEffects", e.get("commonSideEffects"), 3, 8, 80)
    check_strings(r, where + ".callDoctorIf", e.get("callDoctorIf"), 3, 8, 180)
    check_rules(r, where + ".doNots", e.get("doNots"), 2, 4)
    check_rules(r, where + ".facts", e.get("facts"), 2, 4)
    quiz = e.get("quiz")
    if not isinstance(quiz, list) or not (2 <= len(quiz) <= 3):
        r.err(where + ".quiz", "must be a list of 2-3 questions")
    else:
        for i, q in enumerate(quiz):
            w = f"{where}.quiz[{i}]"
            if not isinstance(q, dict) or set(q) != {"question", "options", "answerIndex", "explanation"}:
                r.err(w, "must be exactly {question, options, answerIndex, explanation}")
                continue
            check_text(r, w + ".question", q["question"], 160)
            check_strings(r, w + ".options", q["options"], 2, 4, 90)
            if not isinstance(q["answerIndex"], int) or isinstance(q["answerIndex"], bool) or not (0 <= q["answerIndex"] < len(q.get("options") or [])):
                r.err(w, "answerIndex out of range")
            check_text(r, w + ".explanation", q["explanation"], 260)
        check_unique(r, where + ".quiz questions", [q.get("question", "") for q in quiz if isinstance(q, dict)])
        answers = [q.get("answerIndex") for q in quiz if isinstance(q, dict)]
        if len(answers) >= 2 and len(set(answers)) == 1:
            r.err(where + ".quiz", "every answer is in the same position; vary answerIndex")
    anim = e.get("animation")
    if anim not in ANIMATIONS:
        r.err(where + ".animation", f"must be one of {sorted(ANIMATIONS)} (new medications use 'generic')")
    cn = e.get("courseNote")
    if cn is not None:
        check_text(r, where + ".courseNote", cn, 260)


def check_med(r, m, require_education):
    mid = m.get("id") if isinstance(m, dict) else None
    where = f"[{mid or '?'}]"
    if not isinstance(m, dict):
        r.err(where, "entry must be an object"); return
    missing = {"id", "genericName", "brandNames", "drugClass", "color", "symbol", "scheduleType", "defaultDose", "doseOptions",
               "defaultTimes", "withFood", "foodNote", "typicalDurationDays", "postCourseContraceptionDays", "searchTerms",
               "featured", "education"} - set(m)
    if missing: r.err(where, f"missing keys {sorted(missing)}")
    extra = set(m) - TOP_KEYS
    if extra: r.err(where, f"unknown keys {sorted(extra)}")
    if not (isinstance(mid, str) and re.fullmatch(r"[a-z][a-z0-9_]*", mid)):
        r.err(where, "id must be snake_case")
    check_text(r, where + ".genericName", m.get("genericName"), 48)
    b = m.get("brandNames")
    if not isinstance(b, list) or len(b) > 10 or not all(is_str(x, 48) for x in b):
        r.err(where + ".brandNames", "list of up to 10 names, each at most 48 chars")
    else:
        check_unique(r, where + ".brandNames", b)
    check_text(r, where + ".drugClass", m.get("drugClass"), 70)
    if m.get("color") not in COLORS: r.err(where + ".color", f"must be one of {sorted(COLORS)}")
    check_symbol(r, where + ".symbol", m.get("symbol"))

    st = m.get("scheduleType")
    if st not in SCHEDULES: r.err(where + ".scheduleType", f"must be one of {sorted(SCHEDULES)}")
    iv = m.get("intervalDays")
    if st == "interval":
        if not (isinstance(iv, int) and not isinstance(iv, bool) and iv >= 14):
            r.err(where + ".intervalDays", "required for scheduleType 'interval' and at least 14 (use 'weekly' for 7)")
    elif iv is not None:
        r.err(where + ".intervalDays", "only allowed with scheduleType 'interval'")
    al = m.get("allowedSchedules")
    if al is not None:
        if not (isinstance(al, list) and 2 <= len(al) <= 3 and all(x in USER_SCHEDULES for x in al) and len(set(al)) == len(al)):
            r.err(where + ".allowedSchedules", f"list of 2-3 distinct values from {sorted(USER_SCHEDULES)}; omit when only one applies")
        elif st not in al:
            r.err(where + ".allowedSchedules", "must include the default scheduleType")
    prn_possible = st == "asNeeded" or (isinstance(al, list) and "asNeeded" in al)
    mh, mx = m.get("minHoursBetween"), m.get("maxDosesPerDay")
    if mh is not None:
        if not prn_possible: r.err(where + ".minHoursBetween", "only for medications that can be taken as needed")
        if not (isinstance(mh, (int, float)) and not isinstance(mh, bool) and 0.5 <= mh <= 72): r.err(where + ".minHoursBetween", "number of hours between 0.5 and 72")
    if mx is not None:
        if not prn_possible: r.err(where + ".maxDosesPerDay", "only for medications that can be taken as needed")
        if not (isinstance(mx, int) and not isinstance(mx, bool) and 1 <= mx <= 12): r.err(where + ".maxDosesPerDay", "integer 1-12")
    dl = m.get("doseLimits")
    if dl is not None:
        if not prn_possible: r.err(where + ".doseLimits", "only for medications that can be taken as needed")
        if not isinstance(dl, dict) or not dl:
            r.err(where + ".doseLimits", "object mapping dose chip label -> max doses in 24 hours")
        else:
            for k, val in dl.items():
                if k not in (m.get("doseOptions") or []): r.err(where + ".doseLimits", f"'{k}' is not one of doseOptions")
                if not (isinstance(val, int) and not isinstance(val, bool) and 1 <= val <= 12): r.err(where + ".doseLimits", f"'{k}' must map to an integer 1-12")
            if m.get("defaultDose") in dl and mx is not None and dl[m["defaultDose"]] != mx:
                r.err(where + ".maxDosesPerDay", "must equal doseLimits[defaultDose]")
    cs = m.get("controlledSchedule")
    if cs is not None and cs not in CONTROLLED:
        r.err(where + ".controlledSchedule", f"must be one of {sorted(CONTROLLED)} or omitted")

    opts = m.get("doseOptions")
    if not isinstance(opts, list) or not (1 <= len(opts) <= 10) or not all(is_str(x, 44) for x in opts):
        r.err(where + ".doseOptions", "1-10 labels, each at most 44 chars (they render as chips)")
    else:
        check_unique(r, where + ".doseOptions", opts)
        if m.get("defaultDose") not in opts:
            r.err(where + ".defaultDose", "must be one of doseOptions")
    times = m.get("defaultTimes")
    if not isinstance(times, list) or not (1 <= len(times) <= 4):
        r.err(where + ".defaultTimes", "1-4 times (as-needed medications still need one, used if the person switches to a schedule)")
    else:
        keys = []
        for i, t in enumerate(times):
            if not (isinstance(t, dict) and set(t) == {"hour", "minute"} and isinstance(t["hour"], int) and isinstance(t["minute"], int)
                    and 0 <= t["hour"] <= 23 and 0 <= t["minute"] <= 59):
                r.err(f"{where}.defaultTimes[{i}]", "must be {hour 0-23, minute 0-59}")
            else:
                keys.append((t["hour"], t["minute"]))
        if len(set(keys)) != len(keys): r.err(where + ".defaultTimes", "duplicate times")
        if st in ("pack", "weekly", "interval") and len(times) != 1:
            r.err(where + ".defaultTimes", f"'{st}' medications take exactly one time")
    if not isinstance(m.get("withFood"), bool): r.err(where + ".withFood", "must be true/false")
    fn = m.get("foodNote")
    if fn is not None: check_text(r, where + ".foodNote", fn, 460)
    td = m.get("typicalDurationDays")
    if td is not None and not (isinstance(td, int) and not isinstance(td, bool) and td >= 1):
        r.err(where + ".typicalDurationDays", "positive integer or null")
    pc = m.get("postCourseContraceptionDays")
    if pc is not None and mid != "isotretinoin":
        r.err(where + ".postCourseContraceptionDays", "only isotretinoin uses this; set null")
    terms = m.get("searchTerms")
    if not isinstance(terms, list) or not (3 <= len(terms) <= 20) or not all(is_str(x, 40) for x in terms):
        r.err(where + ".searchTerms", "3-20 strings, each at most 40 chars")
    else:
        check_unique(r, where + ".searchTerms", [x.lower() for x in terms])
    if not isinstance(m.get("featured"), bool): r.err(where + ".featured", "must be true/false")
    e = m.get("education")
    if e is None:
        if require_education: r.err(where + ".education", "required for new medications")
    else:
        check_education(r, where + ".education", e, st)


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    new = "--new" in sys.argv
    path = args[0] if args else CATALOG
    r = Report()
    try:
        data = json.load(open(path))
    except Exception as ex:
        print(f"FAIL: {path} is not valid JSON: {ex}"); sys.exit(1)
    if not isinstance(data, list):
        print("FAIL: top level must be a JSON array of medications"); sys.exit(1)
    for m in data:
        check_med(r, m, require_education=new)
    ids = [m.get("id") for m in data if isinstance(m, dict)]
    check_unique(r, "ids", ids)
    if new:
        existing = {m["id"] for m in json.load(open(CATALOG))}
        for i in ids:
            if i in existing: r.err(f"[{i}]", "id already exists in the bundled catalog")
    if SYMBOLS is None:
        print("warning: could not read SF Symbols list; symbol names were not checked")
    if r.errors:
        print(f"FAIL: {len(r.errors)} problem(s) in {len(data)} medication(s)")
        for e in r.errors: print("  -", e)
        sys.exit(1)
    print(f"OK: {len(data)} medication(s) valid")


if __name__ == "__main__":
    main()
