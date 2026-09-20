import SwiftUI

/// Search or talk to Pip, pick a medication, then set it up.
struct AddMedicationView: View {
    @Environment(PipStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var voice = VoiceSearch()
    @State private var chosen: MedicationTemplate?
    @FocusState private var focused: Bool

    private var results: [MedicationTemplate] { Catalog.shared.search(query) }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                VStack(spacing: 14) {
                    searchBar
                    if voice.state != .idle || !voice.transcript.isEmpty {
                        voiceBanner
                    }
                    ScrollView(showsIndicators: false) {
                        VStack(spacing: 10) {
                            if query.isEmpty {
                                Text("Most common").font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(Theme.inkSoft).textCase(.uppercase)
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 4)
                            }
                            ForEach(results) { t in
                                Button { chosen = t } label: { resultRow(t) }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("result-\(t.id)")
                            }
                            if results.isEmpty {
                                EmptyState(symbol: "magnifyingglass", title: "No match for “\(query)”", text: "Try the brand name, the generic name, or say it out loud with the mic.")
                            }
                        }
                        .padding(.horizontal, 20).padding(.bottom, 24)
                    }
                }
                .padding(.top, 8)
            }
            .navigationTitle("Add a medication")
            .toolbarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.softPink, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .sheet(item: $chosen) { t in
                MedSetupView(mode: .add(t)) { dismiss() }
            }
            .onChange(of: voice.transcript) { _, t in if !t.isEmpty { query = t } }
            .onAppear { Analytics.shared.track("add_medication_opened", screen: "add_medication") }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.inkSoft)
                TextField("Name, brand, or what it's for", text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .font(.system(.body, design: .rounded))
                    .focused($focused)
                    .accessibilityIdentifier("medSearch")
                if !query.isEmpty {
                    Button { query = ""; voice.transcript = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.inkSoft) }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.blush, lineWidth: 1.5))

            Button {
                focused = false
                Analytics.shared.track("voice_search_tapped")
                voice.toggle()
            } label: {
                Image(systemName: micLook.symbol)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .background(Circle().fill(micLook.fill))
                    .overlay {
                        if voice.isListening {
                            PhaseAnimator([false, true]) { p in
                                Circle().strokeBorder(Theme.danger.opacity(p ? 0 : 0.75), lineWidth: 2.5).scaleEffect(p ? 1.6 : 1)
                            } animation: { _ in .easeOut(duration: 0.9) }
                        } else if voice.state == .requesting {
                            Circle().strokeBorder(Theme.deepPink.opacity(0.5), style: StrokeStyle(lineWidth: 2.5, dash: [4, 5])).scaleEffect(1.22)
                        }
                    }
                    .shadow(color: micLook.fill.opacity(0.35), radius: 10, y: 5)
                    .scaleEffect(voice.state == .requesting || voice.isListening ? 1.08 : 1)
                    .animation(.spring(duration: 0.3), value: voice.state)
                    .symbolEffect(.variableColor.iterative, isActive: voice.isListening)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Talk to Pip")
            .accessibilityIdentifier("voiceButton")
        }
        .padding(.horizontal, 20)
    }

    /// Idle: pink mic. Asking: dashed ring. Listening: red waveform with a pulse. Can't: grey with a slash.
    private var micLook: (symbol: String, fill: Color) {
        switch voice.state {
        case .listening: return ("waveform", Theme.danger)
        case .requesting: return ("mic.fill", Theme.deepPink)
        case .denied, .unavailable, .error: return ("mic.slash.fill", Theme.inkSoft)
        case .idle: return ("mic.fill", Theme.pink)
        }
    }

    private var voiceBanner: some View {
        HStack(spacing: 10) {
            // One Pip per screen: when the empty state below already shows the mascot, the banner uses a glyph instead.
            if results.isEmpty && !query.isEmpty {
                Image(systemName: voice.isListening ? "waveform.circle.fill" : "mic.circle.fill")
                    .font(.system(size: 40)).foregroundStyle(voice.isListening ? Theme.danger : Theme.deepPink).frame(width: 54)
            } else {
                PillMascot(mood: voice.isListening ? .excited : .happy).frame(width: 54)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(voiceHeadline)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink)
                Text("Nothing you say leaves your phone.").font(.system(.caption, design: .rounded)).foregroundStyle(Theme.inkSoft)
            }
            Spacer()
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.blush.opacity(0.6)))
        .padding(.horizontal, 20)
    }

    private var voiceHeadline: String {
        switch voice.state {
        case .listening: return "Listening… say the medication name"
        case .requesting: return "One sec, asking for the microphone…"
        case .denied: return "Pip needs the microphone. Allow it in iPhone Settings → Pip."
        case .unavailable: return "Speech recognition isn't available on this device."
        case .error(let m): return m
        case .idle: return voice.transcript.isEmpty ? "" : "Heard: “\(voice.transcript)”"
        }
    }

    private func resultRow(_ t: MedicationTemplate) -> some View {
        HStack(spacing: 12) {
            MedDot(color: t.color, symbol: t.symbol, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(t.displayName).font(.system(.body, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                    if t.featured {
                        Text("LESSONS").font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundStyle(t.color.deep)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(t.color.soft))
                    }
                }
                if !t.brandNames.isEmpty {
                    // The brand the person searched for goes first ("spr" -> Depakote Sprinkle, not a hidden 4th brand).
                    let q = query.trimmingCharacters(in: .whitespaces).lowercased()
                    let brands = q.isEmpty ? t.brandNames : t.brandNames.filter { $0.lowercased().contains(q) } + t.brandNames.filter { !$0.lowercased().contains(q) }
                    Text(brands.prefix(3).joined(separator: ", ") + (brands.count > 3 ? "…" : ""))
                        .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft).lineLimit(1)
                }
                Text(t.drugClass).font(.system(.caption, design: .rounded)).foregroundStyle(Theme.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Image(systemName: "plus.circle.fill").font(.system(size: 24)).foregroundStyle(t.color.main)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white))
    }
}

// MARK: - Setup / edit one medication

struct MedSetupView: View {
    enum Mode { case add(MedicationTemplate), edit(UserMedication) }

    @Environment(PipStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let mode: Mode
    var onDone: (() -> Void)? = nil

    @State private var draft: UserMedication
    @State private var courseDays: Int?
    @State private var hasEnd: Bool
    @State private var packChosenManually = false
    @State private var tookToday: Bool? = nil
    @State private var nextDue: Date
    @State private var hadOneBefore = true
    @State private var lastShot = Calendar.current.startOfDay(for: Date())
    @State private var lastShotConfirmed = false
    @State private var lastShotPicked = false
    private let template: MedicationTemplate?

    init(mode: Mode, onDone: (() -> Void)? = nil) {
        self.mode = mode
        self.onDone = onDone
        switch mode {
        case .add(let t):
            template = t
            var m = UserMedication(catalogId: t.id, displayName: t.scheduleType == .pack ? "" : t.displayName, dose: t.defaultDose, times: t.defaultTimes,
                                   withFood: t.withFood, startDate: Calendar.current.startOfDay(for: Date()),
                                   endDate: t.typicalDurationDays.map { Calendar.current.date(byAdding: .day, value: $0, to: Date()) ?? Date() },
                                   packType: t.scheduleType == .pack ? PillType.defaultType(brand: "", catalogId: t.id) : nil, color: t.color)
            Self.apply(t.scheduleType, template: t, to: &m)
            _draft = State(initialValue: m)
            _nextDue = State(initialValue: Calendar.current.startOfDay(for: Date()))
            _hasEnd = State(initialValue: t.typicalDurationDays != nil)
            _courseDays = State(initialValue: t.typicalDurationDays)
        case .edit(let m):
            template = Catalog.shared.template(id: m.catalogId)
            _draft = State(initialValue: m)
            _hasEnd = State(initialValue: m.endDate != nil)
            _courseDays = State(initialValue: nil)
            _packChosenManually = State(initialValue: true)
            _nextDue = State(initialValue: Self.nextOccurrence(anchor: m.startDate, every: m.repeatDays))
        }
    }

    /// Sets the schedule-specific fields for a schedule choice.
    private static func apply(_ schedule: ScheduleType, template t: MedicationTemplate?, to m: inout UserMedication) {
        switch schedule {
        case .weekly, .interval:
            m.asNeeded = nil
            m.intervalDays = t?.repeatDays(for: schedule) ?? 7
            m.times = [m.times.sorted().first ?? t?.defaultTimes.first ?? TimeOfDay(hour: 9, minute: 0)]
            m.remindersEnabled = true
        case .asNeeded:
            m.asNeeded = true
            m.intervalDays = nil
            m.minHoursBetween = m.minHoursBetween ?? t?.minHoursBetween
            m.maxDosesPerDay = m.maxDosesPerDay ?? t?.maxDosesPerDay
            m.remindersEnabled = false
            m.nudges = false
        case .daily:
            m.asNeeded = nil
            m.intervalDays = nil
            if m.times.count <= 1, let defaults = t?.defaultTimes, defaults.count > 1, t?.scheduleType == .daily { m.times = defaults }
            m.remindersEnabled = true
            m.nudges = true
        case .pack:
            break
        }
    }

    private func setSchedule(_ s: ScheduleType) {
        Self.apply(s, template: template, to: &draft)
        if s == .weekly || s == .interval {
            draft.startDate = Calendar.current.startOfDay(for: Date())
            nextDue = draft.startDate
        }
        tookToday = nil
    }

    static func nextOccurrence(anchor: Date, every n: Int) -> Date {
        let cal = Calendar.current
        let a = cal.startOfDay(for: anchor), t = cal.startOfDay(for: Date())
        let d = cal.dateComponents([.day], from: a, to: t).day ?? 0
        guard n > 1, d > 0 else { return a }
        let k = (d + n - 1) / n
        return cal.date(byAdding: .day, value: k * n, to: a) ?? t
    }

    static func nextDate(onWeekday w: Int) -> Date {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        let diff = (w - cal.component(.weekday, from: today) + 7) % 7
        return cal.date(byAdding: .day, value: diff, to: today) ?? today
    }

    private var orderedWeekdays: [Int] {
        let first = Calendar.current.firstWeekday
        return (0..<7).map { (first - 1 + $0) % 7 + 1 }
    }

    private var weekdayName: String { Calendar.current.weekdaySymbols[Calendar.current.component(.weekday, from: draft.startDate) - 1] }

    /// Ask whether today's dose is already down the hatch when the schedule time has passed before the med existed.
    private var asksAboutToday: Bool {
        !isEdit && !draft.isAsNeeded && draft.schedule != .interval && Calendar.current.isDateInToday(draft.startDate) && draft.primaryTime.date(on: Date()) < Date()
    }

    private var brandRecognised: Bool {
        draft.isPack && !packChosenManually && PillType.brandIsRecognised(draft.displayName, catalogId: draft.catalogId)
    }

    private var isEdit: Bool { if case .edit = mode { return true }; return false }

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(colors: [draft.color.soft, Theme.cream, Theme.cream], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(spacing: 12) {
                            MedDot(color: draft.color, symbol: template?.symbol ?? "pills.fill", size: 52)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(template?.displayName ?? draft.displayName).font(.system(.title2, design: .rounded, weight: .heavy)).foregroundStyle(Theme.ink)
                                Text(template?.drugClass ?? "").font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft)
                            }
                        }

                        group("What's on your label?") {
                            TextField(draft.isPack ? "Brand on your pack (e.g. \(template?.brandNames.first ?? "Sprintec"))" : "Brand or name (e.g. \(template?.brandNames.first ?? template?.displayName ?? "Lipitor"))", text: $draft.displayName)
                                .textFieldStyle(.plain).font(.system(.body, design: .rounded)).padding(14)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                                .accessibilityIdentifier("medName")
                            if let opts = template?.doseOptions, opts.count > 1 {
                                Text("Dose on your label").font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(Theme.inkSoft)
                                FlowChips(options: opts, selection: $draft.dose, color: draft.color)
                                if !opts.contains(draft.dose) || draft.dose.isEmpty {
                                    TextField("Or type it (e.g. 25 mg)", text: $draft.dose)
                                        .textFieldStyle(.plain).font(.system(.body, design: .rounded)).padding(14)
                                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                                        .accessibilityIdentifier("medDose")
                                } else {
                                    Button("A different dose? Type it") { draft.dose = "" }
                                        .font(.system(.footnote, design: .rounded, weight: .semibold)).foregroundStyle(draft.color.deep)
                                        .padding(.bottom, 8)
                                }
                            } else {
                                Text("Dose on your label").font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(Theme.inkSoft)
                                TextField("Dose (e.g. 20 mg)", text: $draft.dose)
                                    .textFieldStyle(.plain).font(.system(.body, design: .rounded)).padding(14)
                                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                                    .accessibilityIdentifier("medDose")
                            }
                            TextField("What it's for (optional)", text: $draft.reason)
                                .textFieldStyle(.plain).font(.system(.body, design: .rounded)).padding(14)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                        }

                        if draft.isPack, let pt = draft.packType, pt.isProgestinOnly {
                            group("Your pack") {
                                packRow(pt, selected: true, interactive: false)
                                Text(pt == .progestinOnly24
                                     ? "Recognised Slynd from the brand name: 24 active, then 4 white reminder pills, and a 24‑hour window."
                                     : "Mini pills are all active, no placebo row. If your pack says Slynd, type it above and Pip will switch to 24 + 4.")
                                    .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                            }
                        } else if draft.isPack {
                            group("Which pack?") {
                                if brandRecognised, let pt = draft.packType {
                                    Label("Set from “\(draft.displayName)”: \(pt.shortTitle). Change it if your pack looks different.", systemImage: "sparkles")
                                        .font(.system(.footnote, design: .rounded, weight: .semibold)).foregroundStyle(draft.color.deep)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .accessibilityIdentifier("packAutoDetected")
                                }
                                ForEach(PillType.allCases.filter { !$0.isProgestinOnly }) { type in
                                    Button { draft.packType = type; packChosenManually = true } label: {
                                        packRow(type, selected: draft.packType == type, interactive: true)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("pack-\(type.rawValue)")
                                }
                            }
                        }

                        if !draft.isPack, let choices = template?.scheduleChoices, choices.count > 1 {
                            group("How do you take it?") {
                                HStack(spacing: 8) { ForEach(choices, id: \.self) { scheduleChip($0) } }
                                Text(scheduleHint)
                                    .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        switch draft.schedule {
                        case .asNeeded:
                            group("Limits from your label") {
                                limitRow(title: "Wait at least", value: draft.minHoursBetween.map { "\(UserMedication.hoursText($0)) between doses" } ?? "No minimum set", id: "limitHours") {
                                    Stepper("Hours between doses", value: Binding(get: { draft.minHoursBetween ?? 0 }, set: { draft.minHoursBetween = $0 <= 0 ? nil : $0 }), in: 0...72, step: 1).labelsHidden()
                                }
                                limitRow(title: "No more than", value: draft.maxDosesPerDay.map { "\($0) in 24 hours" } ?? "No maximum set", id: "limitMax") {
                                    Stepper("Doses in 24 hours", value: Binding(get: { draft.maxDosesPerDay ?? 0 }, set: { draft.maxDosesPerDay = $0 <= 0 ? nil : $0 }), in: 0...12).labelsHidden()
                                }
                                Text("Set these from your label or package. Pip warns you before logging a dose that breaks them; it never stops you.")
                                    .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                                foodRows
                            }
                        case .weekly:
                            group("When do you take it?") {
                                HStack {
                                    Text("Day").font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink)
                                    Spacer()
                                    Picker("Day", selection: Binding(get: { Calendar.current.component(.weekday, from: draft.startDate) },
                                                                     set: { draft.startDate = Self.nextDate(onWeekday: $0); tookToday = nil })) {
                                        ForEach(orderedWeekdays, id: \.self) { w in Text(Calendar.current.weekdaySymbols[w - 1]).tag(w) }
                                    }
                                    .pickerStyle(.menu).tint(draft.color.deep)
                                    .accessibilityIdentifier("weekdayPicker")
                                }
                                .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                                singleTimeRow("At")
                                Callout(symbol: "calendar.badge.exclamationmark", tint: draft.color.deep, title: "Once a week, not every day",
                                        text: "Pip reminds you on \(weekdayName)s only. Don't take it on other days to catch up unless your prescriber tells you to.")
                                    .accessibilityIdentifier("weeklyCallout")
                                foodRows
                            }
                        case .interval:
                            if isEdit {
                                group("When is the next one due?") {
                                    DatePicker("Next dose", selection: $nextDue, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                                        .font(.system(.body, design: .rounded, weight: .semibold)).tint(draft.color.deep)
                                        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                                        .accessibilityIdentifier("nextDueDate")
                                    singleTimeRow("Remind me at")
                                }
                            } else {
                                group("Have you had one before?") {
                                    HStack(spacing: 8) {
                                        yesNoChip("Yes, I've had one", on: hadOneBefore, id: "shot-before") { hadOneBefore = true }
                                        yesNoChip("This is my first", on: !hadOneBefore, id: "shot-first") { hadOneBefore = false }
                                    }
                                    if hadOneBefore {
                                        HStack {
                                            DatePicker("Date of your last one", selection: $lastShot, in: ...Calendar.current.startOfDay(for: Date()), displayedComponents: .date)
                                                .font(.system(.body, design: .rounded, weight: .semibold)).tint(draft.color.deep)
                                                .accessibilityIdentifier("lastShotDate")
                                        }
                                        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                                        .onChange(of: lastShot) { _, _ in lastShotPicked = true; lastShotConfirmed = false }
                                        if !lastShotPicked {
                                            Button("It was today") { lastShot = Calendar.current.startOfDay(for: Date()); lastShotPicked = true }
                                                .font(.system(.footnote, design: .rounded, weight: .semibold)).foregroundStyle(draft.color.deep)
                                                .accessibilityIdentifier("lastShotToday")
                                        }
                                        Toggle(isOn: $lastShotConfirmed) {
                                            Text(lastShotPicked ? "My last one was on \(lastShot.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))" : "Pick the date of your last one first")
                                                .font(.system(.body, design: .rounded, weight: .semibold))
                                        }
                                        .disabled(!lastShotPicked)
                                        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                                        .accessibilityIdentifier("lastShotConfirm")
                                    } else {
                                        DatePicker("Date of your first one", selection: $nextDue, in: Calendar.current.startOfDay(for: Date())..., displayedComponents: .date)
                                            .font(.system(.body, design: .rounded, weight: .semibold)).tint(draft.color.deep)
                                            .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                                            .accessibilityIdentifier("nextDueDate")
                                    }
                                    singleTimeRow("Remind me at")
                                    Callout(symbol: "calendar.badge.clock", tint: draft.color.deep,
                                            title: (!hadOneBefore || lastShotPicked) ? "Next one: \(nextIntervalDose.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))" : "Next one: pick your last date first",
                                            text: "Pip reminds you a week before and on the day. Book it before you leave the clinic. If it's late, use condoms and ask about a pregnancy test.")
                                        .accessibilityIdentifier("nextShotCallout")
                                }
                            }
                        default:
                        group("When do you take it?") {
                            ForEach(Array(draft.times.sorted().enumerated()), id: \.element) { i, t in
                                HStack {
                                    Text(draft.times.count == 1 ? "Every day at" : "Dose \(i + 1)")
                                        .font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink)
                                    Spacer()
                                    DatePicker("", selection: Binding(
                                        get: { t.date(on: Date()) },
                                        set: { d in
                                            var ts = draft.times.sorted(); ts[i] = TimeOfDay(d); draft.times = ts
                                        }), displayedComponents: .hourAndMinute)
                                        .labelsHidden().datePickerStyle(.compact).tint(draft.color.deep)
                                    if draft.times.count > 1 && !draft.isPack {
                                        Button { draft.times.remove(at: draft.times.sorted().firstIndex(of: t).map { idx in draft.times.firstIndex(of: draft.times.sorted()[idx]) ?? 0 } ?? 0) } label: {
                                            Image(systemName: "minus.circle.fill").foregroundStyle(Theme.danger)
                                        }
                                    }
                                }
                                .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                            }
                            if !draft.isPack && draft.times.count < 4 {
                                Button {
                                    let last = draft.times.sorted().last ?? TimeOfDay(hour: 8, minute: 0)
                                    draft.times.append(TimeOfDay(hour: min(23, last.hour + 8), minute: last.minute))
                                } label: { Label("Add another time", systemImage: "plus.circle") }
                                .font(.system(.subheadline, design: .rounded, weight: .semibold)).foregroundStyle(draft.color.deep)
                            }
                            foodRows
                        }
                        }

                        if draft.schedule != .asNeeded && draft.schedule != .interval {
                        group(draft.isPack ? "When did you start this pack?" : (draft.schedule == .daily ? "Started and finishing" : "Course")) {
                            if draft.isPack || draft.schedule == .daily {
                            DatePicker(draft.isPack ? "First pill of this pack" : "Started", selection: $draft.startDate, in: ...Date(), displayedComponents: .date)
                                .font(.system(.body, design: .rounded, weight: .semibold)).tint(draft.color.deep)
                                .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                            }
                            if asksAboutToday {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Already took today's \(draft.primaryTime.label) dose?")
                                        .font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink)
                                    HStack(spacing: 10) {
                                        choice("Yes, took it", value: true, id: "tookToday-yes")
                                        choice("Not yet", value: false, id: "tookToday-no")
                                    }
                                    Text(tookToday == true ? "Pip will log it as taken, so today starts on a win."
                                         : (tookToday == false ? "It'll show as due now, not overdue. Take it when you can." : "So the first thing you see isn't an overdue pill."))
                                        .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                            }
                            if !draft.isPack {
                                Toggle("This is a course with an end date", isOn: $hasEnd).font(.system(.body, design: .rounded, weight: .semibold))
                                    .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                                    .onChange(of: hasEnd) { _, on in
                                        draft.endDate = on ? (draft.endDate ?? Calendar.current.date(byAdding: .day, value: courseDays ?? 30, to: draft.startDate)) : nil
                                    }
                                if hasEnd {
                                    DatePicker("Ends", selection: Binding(get: { draft.endDate ?? Date() }, set: { draft.endDate = $0 }), in: draft.startDate..., displayedComponents: .date)
                                        .font(.system(.body, design: .rounded, weight: .semibold)).tint(draft.color.deep)
                                        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                                    if let t = template, let post = t.postCourseContraceptionDays, let e = draft.endDate,
                                       let until = Calendar.current.date(byAdding: .day, value: post, to: e) {
                                        Callout(symbol: "calendar.badge.exclamationmark", tint: Theme.danger, title: "Birth control until \(until.formatted(date: .abbreviated, time: .omitted))",
                                                text: "Keep using two forms for \(post) days after your last dose. Pip will keep reminding you.")
                                    }
                                }
                                if let c = template?.education?.courseNote { Text(c).font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft) }
                            }
                        }

                        }

                        if draft.isAsNeeded {
                            Callout(symbol: "bell.slash.fill", tint: draft.color.deep, title: "No reminders for as\u{2011}needed medicines",
                                    text: "Tap “Took one” on Today whenever you take a dose. Pip keeps count against your limits.")
                        } else {
                        group("Reminders") {
                            Toggle("Remind me for each dose", isOn: $draft.remindersEnabled).font(.system(.body, design: .rounded, weight: .semibold))
                                .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                            if draft.schedule != .interval {
                                Toggle("Nag me if I haven't logged it", isOn: $draft.nudges).font(.system(.body, design: .rounded, weight: .semibold))
                                    .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                                    .disabled(!draft.remindersEnabled)
                            }
                            Text(reminderFootnote).font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft)
                        }
                        }

                        Button { save() } label: {
                            Text(isEdit ? "Save changes" : "Add \(ctaName)").lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 24)
                        }
                            .buttonStyle(.primary(draft.color))
                            .disabled(needsShotConfirmation)
                            .opacity(needsShotConfirmation ? 0.5 : 1)
                            .accessibilityIdentifier("saveMedication")
                            .padding(.top, 4)
                        if needsShotConfirmation {
                            Text("Confirm the date of your last one above so Pip can count forward from it.")
                                .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft).frame(maxWidth: .infinity)
                        }
                    }
                    .padding(20)
                }
            }
            .tint(draft.color.main)
            .onChange(of: draft.dose) { _, dose in
                guard !draft.isPack, let choices = template?.scheduleChoices, choices.count > 1 else { return }
                let d = dose.lowercased()
                if d.contains("week"), choices.contains(.weekly), draft.schedule != .weekly { withAnimation { setSchedule(.weekly) } }
                else if d.contains("daily"), choices.contains(.daily), draft.schedule == .weekly { withAnimation { setSchedule(.daily) } }
            }
            .onChange(of: draft.dose) { _, dose in
                // Label ceilings differ by strength (Tylenol 325 mg vs 1000 mg).
                if let limit = template?.doseLimits?[dose] { draft.maxDosesPerDay = limit }
            }
            .onChange(of: draft.dose) { _, dose in
                // "15 mg twice a day (first 21 days)" means two reminders; "Severe kidney pack: once a day" means one.
                guard draft.schedule == .daily else { return }
                let d = dose.lowercased()
                let phrase: Int? = d.contains("once a day") ? 1 : d.contains("twice a day") ? 2 : d.contains("3 times a day") ? 3 : nil
                let defaults = (template?.scheduleType == .daily ? template?.defaultTimes : nil) ?? []
                var target: [TimeOfDay]?
                if let phrase {
                    let presets: [Int: [TimeOfDay]] = [1: [TimeOfDay(hour: 8, minute: 0)],
                                                       2: [TimeOfDay(hour: 8, minute: 0), TimeOfDay(hour: 20, minute: 0)],
                                                       3: [TimeOfDay(hour: 8, minute: 0), TimeOfDay(hour: 14, minute: 0), TimeOfDay(hour: 20, minute: 0)]]
                    target = defaults.count == phrase ? defaults : presets[phrase]
                } else if template?.doseOptions.contains(dose) == true, !defaults.isEmpty {
                    // A plain chip ("20 mg") after a "twice a day" one must not keep the extra reminder.
                    target = defaults
                }
                guard let target, target.count != draft.times.count else { return }
                withAnimation { draft.times = target }
                tookToday = nil
            }
            .onChange(of: nextDue) { _, d in
                draft.startDate = Calendar.current.startOfDay(for: d)
                tookToday = nil
            }
            .onChange(of: draft.displayName) { _, name in
                guard draft.isPack, !packChosenManually else { return }
                draft.packType = PillType.defaultType(brand: name, catalogId: draft.catalogId)
            }
            .navigationTitle(isEdit ? "Edit" : "Set it up")
            .toolbarTitleDisplayMode(.inline)
            .toolbarBackground(draft.color.soft, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
            c()
        }
    }

    @ViewBuilder
    private var foodRows: some View {
        if !isInjection && !emptyStomach {
            Toggle("Take with food", isOn: $draft.withFood).font(.system(.body, design: .rounded, weight: .semibold))
                .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
        }
        if let f = template?.foodNote { Text(f).font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft) }
    }

    private var isInjection: Bool { template?.symbol == "syringe.fill" || draft.schedule == .interval }

    /// Medicines taken on an empty stomach (alendronate, levothyroxine) don't get a "Take with food" switch.
    private var emptyStomach: Bool {
        let note = (template?.foodNote ?? "").lowercased()
        return ["empty stomach", "before any food", "before breakfast", "before food"].contains { note.contains($0) }
    }

    /// Says exactly what NotificationManager will do.
    private var reminderFootnote: String {
        if draft.schedule == .interval { return "Pip reminds you a week before and on the day it's due. No nags." }
        if template?.controlledSchedule != nil { return "One check-in 30 minutes after a dose you haven't logged." }
        return "Nudges come 30 minutes and 2 hours after a dose you haven't logged."
    }

    private var ctaName: String {
        let typed = draft.displayName.trimmingCharacters(in: .whitespaces)
        // The prefilled generic name ("Levonorgestrel (Emergency Contraception)") is too long for a button; prefer the brand.
        if !typed.isEmpty && typed != template?.displayName { return typed }
        return template?.brandNames.first ?? (typed.isEmpty ? (template?.displayName ?? "medication") : typed)
    }

    private var needsShotConfirmation: Bool { !isEdit && draft.schedule == .interval && hadOneBefore && !lastShotConfirmed }

    /// Next dose for a new every-few-weeks medicine: last one + interval, or the first one's date.
    private var nextIntervalDose: Date {
        if hadOneBefore { return Calendar.current.date(byAdding: .day, value: draft.repeatDays, to: lastShot) ?? lastShot }
        return nextDue
    }

    private func yesNoChip(_ label: String, on: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.spring(duration: 0.25)) { action() } } label: {
            Text(label).font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(on ? .white : draft.color.deep)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 10).padding(.vertical, 9).frame(maxWidth: .infinity)
                .background(Capsule().fill(on ? draft.color.gradient : LinearGradient(colors: [draft.color.soft, draft.color.soft], startPoint: .top, endPoint: .bottom)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func singleTimeRow(_ label: String) -> some View {
        HStack {
            Text(label).font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink)
            Spacer()
            DatePicker("", selection: Binding(get: { draft.primaryTime.date(on: Date()) }, set: { draft.times = [TimeOfDay($0)]; tookToday = nil }),
                       displayedComponents: .hourAndMinute)
                .labelsHidden().datePickerStyle(.compact).tint(draft.color.deep)
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
    }

    private func limitRow<C: View>(title: String, value: String, id: String, @ViewBuilder control: () -> C) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(Theme.inkSoft)
                Text(value).font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
            }
            Spacer()
            control()
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
        .accessibilityIdentifier(id)
    }

    private var scheduleHint: String {
        switch draft.schedule {
        case .asNeeded: return "No reminders. You log each dose, and Pip tracks it against the limits on your label."
        case .weekly: return "One reminder a week, on the day you pick."
        case .interval: return "One reminder each time a dose is due."
        default: return "Reminders at the times you pick."
        }
    }

    private func scheduleChip(_ s: ScheduleType) -> some View {
        let on = draft.schedule == s
        return Button { withAnimation(.spring(duration: 0.25)) { setSchedule(s) } } label: {
            Text(s.choiceLabel).font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(on ? .white : draft.color.deep)
                .lineLimit(1).minimumScaleFactor(0.8)
                .padding(.horizontal, 10).padding(.vertical, 9).frame(maxWidth: .infinity)
                .background(Capsule().fill(on ? draft.color.gradient : LinearGradient(colors: [draft.color.soft, draft.color.soft], startPoint: .top, endPoint: .bottom)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("schedule-\(s.rawValue)")
    }

    private func packRow(_ type: PillType, selected: Bool, interactive: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: type.symbol).foregroundStyle(selected ? .white : draft.color.deep)
                .frame(width: 36, height: 36).background(Circle().fill(selected ? draft.color.deep : draft.color.soft))
            VStack(alignment: .leading, spacing: 3) {
                Text(type.title).font(.system(.body, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                Text(type.detail).font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if interactive {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").foregroundStyle(selected ? Theme.mint : Theme.blush)
            }
        }
        .padding(12).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(selected ? draft.color.main : Theme.blush, lineWidth: selected ? 2 : 1))
    }

    private func choice(_ label: String, value: Bool, id: String) -> some View {
        let on = tookToday == value
        return Button { withAnimation(.spring(duration: 0.25)) { tookToday = value } } label: {
            Text(label).font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(on ? .white : draft.color.deep)
                .padding(.horizontal, 14).padding(.vertical, 9).frame(maxWidth: .infinity)
                .background(Capsule().fill(on ? draft.color.gradient : LinearGradient(colors: [draft.color.soft, draft.color.soft], startPoint: .top, endPoint: .bottom)))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func save() {
        var m = draft
        if m.displayName.trimmingCharacters(in: .whitespaces).isEmpty { m.displayName = template?.displayName ?? m.catalogId }
        if m.isPack || m.isIntervalDosing { m.times = [m.primaryTime] }
        if m.isAsNeeded { m.remindersEnabled = false; m.nudges = false }
        let recordLastShot = !isEdit && m.schedule == .interval && hadOneBefore
        if recordLastShot { m.startDate = Calendar.current.startOfDay(for: lastShot) }
        if isEdit { store.update(m) } else { store.add(m) }
        if recordLastShot, let slot = store.slots(for: m, on: m.startDate).first {
            // The last shot anchors the cycle; record it so it isn't counted as missed.
            store.log(slot, .taken, at: slot.scheduledDate)
        }
        if !isEdit, tookToday == true {
            let now = Date()
            for s in store.slots(for: m, on: now) where s.scheduledDate <= now { store.log(s, .taken, at: now) }
            Analytics.shared.track("setup_logged_today", ["catalog_id": m.catalogId])
        }
        dismiss()
        onDone?()
    }
}

/// Wrapping row of selectable chips.
struct FlowChips: View {
    let options: [String]
    @Binding var selection: String
    let color: MedColor
    var body: some View {
        let longest = options.map(\.count).max() ?? 0
        let minWidth: CGFloat = longest > 18 ? 300 : (longest > 10 ? 150 : 72)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minWidth), spacing: 8)], spacing: 8) {
            ForEach(options, id: \.self) { o in
                Button { selection = o } label: {
                    Text(o).font(.system(.subheadline, design: .rounded, weight: .bold))
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .foregroundStyle(selection == o ? .white : color.deep)
                        .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity)
                        .background(Capsule().fill(selection == o ? color.gradient : LinearGradient(colors: [color.soft, color.soft], startPoint: .top, endPoint: .bottom)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
