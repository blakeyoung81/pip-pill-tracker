# Pip: Pill Tracker — pivot plan (2026-09-07)

From a single-purpose Accutane birth-control app to a multi-medication tracker that
teaches each drug, reminds per dose, and syncs pseudonymous adherence data.

## Product
- **Profile** (research-grade, pseudonymous): birth year, sex at birth, time zone,
  reminder style, consent flags. Never name/email.
- **Medications**: pick from a catalog (search or talk to Pip). Each gets its own
  colour, dose, times, start date, optional end date (courses like isotretinoin
  carry "+1 month of contraception after"), reminders and nudges.
- **Today**: one timeline of every dose due today, grouped by time, colour-coded.
  Tap = taken. "Missed it?" = "I missed it" / "skipped" with a reason, then the missed-dose rule inline.
- **Each medication page**: animated "how it works", how to take it, missed-dose
  rules, what to watch for, do-nots, a short quiz, schedule editor, history.
  Birth control keeps the blister-pack grid (active vs placebo taught explicitly;
  tapping the last placebo "graduates" the pack).
- **Featured (fully built) medications**: combined oral contraceptive (pink),
  isotretinoin (coral), atorvastatin (blue), lisinopril (red), metformin (teal).
  Plus a ~60-drug basic catalog with class, default schedule and food rules.
- **Voice**: on-device speech recognition → catalog search. No cloud LLM in v1.

## Data
Everything sent to Supabase is append-only into the shared `app_events` table (insert-only
RLS on the publishable key). Profile and medication state are events too
(`profile_upserted`, `medication_upserted`, `medication_removed`, `dose_logged`);
SQL views (`pip_profiles`, `pip_medications`, `pip_doses`, `pip_adherence`) derive
current state. No auth, no update/delete grants, nothing readable from the app.

## Quality gate
Same gauntlet as before: XCUITest tour → contact sheets → critic agent scores
0–10, pass ≥ 8.5 with zero app console errors, up to 4 rounds.

## Store
App Store name "Pip: Pill Tracker" (plain "Pip" is taken). Bundle id unchanged.
