# Pip: Pill Tracker

By Blake Young and Daniela Baboun.

A medication reminder that teaches. Add what you take (type it, or hold the mic
and say it), and Pip builds your day: every dose at the right time, colour-coded
per medication, with a reminder that nags until you log it. Each medication gets
its own animated lesson: how it works in your body, how to take it, what to do
when you miss a dose, what to expect, what never to do, and a quiz.

Started life as a single-purpose birth-control app for Accutane patients (too many
were swallowing a whole 28-pill pack in one day); see `docs/PIP-PLAN.md` for the
pivot.

## What it does

- **Profile** (pseudonymous): birth year, sex at birth, time zone, reminder style,
  two consent switches. Never a name or email.
- **Catalog** (`PillBuddy/Catalog/medications.json`): 179 medications. Six
  featured ones have custom animations (combined and progestin-only pills,
  isotretinoin, atorvastatin, lisinopril, metformin); 109 carry full lessons
  (how it works, how to take it, missed-dose rules, red flags, boxed warnings,
  quiz); the rest have class, default dose, timing and food rules. Every entry
  is checked by `Scripts/validate_catalog.py`, because the app decodes the file
  all-or-nothing.
- **Schedules**: every day at set times, blister packs, once a week on a chosen
  day (Ozempic, Mounjaro, methotrexate), every N weeks (Depo-Provera), or as
  needed (no reminders; each dose is logged and checked against the minimum gap
  and daily maximum from the label, with a warning before logging past them).
- **Today**: one timeline of every dose due, grouped by time, then weekly doses
  coming up and as-needed medicines. Tap "Took it".
  "Missed it?" logs a miss or a skip with a reason, and the row then shows what to do next.
- **Per-medication page**: hero animation, lessons as expandable cards, quiz,
  schedule editor, history. Birth control keeps the blister-pack grid, teaches
  active vs placebo pills, and lets you "graduate" a finished pack.
- **Courses** with an end date (e.g. isotretinoin) and the month of birth
  control after it.
- **Reminders** per dose with optional 30-minute and 2-hour nudges; notification
  buttons for took it / missed it / snooze.
- **Talk to Pip**: on-device speech recognition → catalog search.
- **Optional anonymous analytics** (see below).

## Requirements

- Xcode 16 or newer (the project uses a file-system-synchronized group, so
  every file under `PillBuddy/` is picked up automatically, no file list).
- iOS 17.0+ (uses `@Observable`, `PhaseAnimator`, `sensoryFeedback`).
- iPhone only, portrait only.

## Build and run

1. Install Xcode from the Mac App Store and open it once so it can install the
   iOS platform.
2. Open `PillBuddy.xcodeproj`.
3. Select the `PillBuddy` target, then Signing & Capabilities, and pick your
   team (the blakeyoung81@gmail.com developer account). Signing is automatic.
4. Pick an iPhone simulator or device and press Run.

Command line equivalent, once Xcode is installed:

```bash
xcodebuild -project PillBuddy.xcodeproj -scheme PillBuddy \
  -destination 'platform=iOS Simulator,name=iPhone 16' build
```

## Publish to the App Store

1. In App Store Connect, create a new app: name **Pill Buddy**, bundle ID
   `com.blakeyoung.pillbuddy`, SKU anything, primary language English.
   If the name is taken, change `INFOPLIST_KEY_CFBundleDisplayName` in the
   project and pick another name (for example "Pill Buddy: One a Day").
2. In Xcode: Product > Archive, then Distribute App > App Store Connect >
   Upload.
3. Fill in the listing using `AppStore/listing.md`, add screenshots
   (6.9-inch iPhone required, 6.5-inch optional), set the age rating
   (medical/treatment information: infrequent), and submit for review.

## Layout

```
PillBuddy.xcodeproj/          project (objectVersion 77, synced folder)
PillBuddy/
  PillBuddyApp.swift          entry point, root + tab bar, analytics session events
  Theme.swift                 colours, per-medication colour sets, button styles, card modifier
  Catalog/medications.json    179 medications; validate with Scripts/validate_catalog.py
  Models/Catalog.swift        catalog loading and search (typed or spoken)
  Models/Medication.swift     profile, medication, dose slots and states
  Models/PipStore.swift       pack types (21+7, 24+4, 21-day, 91-day, mini pill, Slynd), dose log, pack maths, streaks
  Models/NotificationManager.swift   per-dose reminders, nudges and notification actions
  Models/Analytics.swift      opt-in anonymous events (Supabase REST, insert-only key)
  Models/Sync.swift           profile / medication / dose events
  Models/VoiceSearch.swift    on-device speech to catalog search
  Models/DebugLaunch.swift    -screen / -seed launch arguments for the screenshot tour (Debug only)
  Views/TodayView.swift       Today tab: doses by time, take / missed / undo, what-to-do line after a miss
  Views/MedsView.swift        My Meds tab
  Views/MedDetailView.swift   hero animation, Today card, blister-pack grid, lessons, quiz
  Views/AddMedicationView.swift  search, mic, and the setup / edit sheet
  Views/Onboarding/           first-run flow and lesson animations
  Views/Components/           mascot, pill graphic, confetti, medication hero animations, shared blocks
  Views/SettingsView.swift    profile, reminder style, privacy switches, reset
  Assets.xcassets/            app icon (1024px), accent colour
  PrivacyInfo.xcprivacy       collected-data and required-reason API declarations
PillBuddyUITests/ScreenshotTour.swift   the gauntlet tour
Scripts/                      gauntlet.sh, sheets.py, appstore_shots.sh
supabase/001_analytics.sql    reporting views over the shared app_events table (optional)
AppStore/listing.md           App Store description, keywords, privacy answers
```

## Quality gauntlet

Every visual change goes through a builder/critic loop instead of a glance at
one screenshot:

1. `Scripts/gauntlet.sh <round>` builds the app, runs the XCUITest tour in
   `PillBuddyUITests/ScreenshotTour.swift` on an iPhone 17 Pro simulator
   (every screen, every seeded state, every animation as frame bursts, real
   taps and scrolls), captures console logs, and writes ~165 PNGs to
   `Screenshots/round-<N>/shots/`.
2. `Scripts/sheets.py <round>` builds contact sheets in `Screenshots/round-<N>/sheets/`.
3. A separate critic agent (writes no code) scores the sheets and full-res
   shots 0–10 against a rubric (10 = Editor's Choice, 8.5 = AAA with nits,
   7 = good indie, 5 = programmer art). Pass = ≥ 8.5 with zero app console
   errors. Its report lands in `Screenshots/round-<N>/critic.md`.

Debug builds accept `-screen <name>` and `-seed <state>` launch arguments
(see `PillBuddy/Models/DebugLaunch.swift`) so any state can be opened
deterministically. They compile out of Release.

Score history: round 2 = 6.4, round 4 = 7.7, round 5 = 8.2, round 7 = 8.8 PASS.
The final critic report with the remaining nits and a v1.1 list is in
`Screenshots/round-7/critic.md`.

## Medical content

Missed-pill guidance follows the CDC's Selected Practice Recommendations for
combined and progestin-only pills. The app tells users repeatedly that their
package insert and prescriber override it. It is not a medical device and makes
no diagnostic or treatment claims.
