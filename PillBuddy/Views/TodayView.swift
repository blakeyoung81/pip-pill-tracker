import SwiftUI

struct TodayView: View {
    @Environment(PipStore.self) private var store
    @State private var celebrate = 0
    @State private var quietLogged = 0
    @State private var mood: PillMascot.Mood = .happy
    @State private var missSheetSlot: DoseSlot?
    @State private var showAdd = false

    private var groups: [(time: TimeOfDay, slots: [DoseSlot])] {
        let s = store.todaySlots
        let times = Array(Set(s.map(\.time))).sorted()
        return times.map { t in (t, s.filter { $0.time == t }) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        header
                        if !store.scheduledMedications.isEmpty { progressCard }
                        if store.activeMedications.isEmpty {
                            EmptyState(symbol: "pills", title: "No medications yet",
                                       text: "Add what you're taking and Pip will build your daily plan, remind you, and teach you each one.")
                            Button { showAdd = true } label: { Label("Add a medication", systemImage: "plus") }
                                .buttonStyle(.primary)
                        } else {
                            if store.todaySlots.isEmpty && !store.scheduledMedications.isEmpty {
                                EmptyState(symbol: "moon.zzz.fill", title: "Nothing to take today",
                                           text: comingUp.isEmpty ? "Break day, or your courses are done. Enjoy it." : "Nothing scheduled today. Your next dose is below.")
                            }
                            ForEach(groups, id: \.time) { g in
                                timeGroup(g.time, g.slots)
                            }
                            if asNeededFirst {
                                asNeededSection
                                if !comingUp.isEmpty { comingUpSection }
                            } else {
                                if !comingUp.isEmpty { comingUpSection }
                                if !store.asNeededMedications.isEmpty { asNeededSection }
                            }
                        }
                    }
                    .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 32)
                }
                ConfettiBurst(trigger: celebrate, rightOnly: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
            }
            .toolbar(.hidden, for: .navigationBar)
            .statusBarBackdrop()
            .sheet(item: $missSheetSlot, onDismiss: {
                withAnimation { mood = .worried }
                Task { @MainActor in try? await Task.sleep(for: .seconds(1.8)); withAnimation { mood = .happy } }
            }) { slot in
                MissReasonSheet(slot: slot)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showAdd) { AddMedicationView() }
        }
        .sensoryFeedback(.success, trigger: celebrate)
        .sensoryFeedback(.impact(weight: .light), trigger: quietLogged)
    }

    // MARK: Header

    private var greeting: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        case 17..<22: return "Good evening"
        default: return "Burning the midnight oil?"
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting)
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Text(store.today, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.system(.subheadline, design: .rounded, weight: .medium))
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            if !store.activeMedications.isEmpty {
                PillMascot(mood: headerMood).frame(width: 84)
            }
        }
        .padding(.top, 8)
    }

    private var headerMood: PillMascot.Mood {
        if mood == .excited || mood == .worried { return mood }
        let p = store.todayProgress
        if p.total == 0 { return store.scheduledMedications.isEmpty ? .happy : .sleepy }
        if p.done == p.total { return .wink }
        if store.todaySlots.contains(where: { if case .overdue = store.state(of: $0) { return true }; return false }) { return .worried }
        return .happy
    }

    private var overdueCount: Int {
        store.todaySlots.filter { if case .overdue = store.state(of: $0) { return true }; return false }.count
    }

    /// Streaks never count controlled substances.
    private var streakMedications: [UserMedication] { store.scheduledMedications.filter { !store.isControlled($0) } }

    private var bestStreak: Int {
        streakMedications.map { store.streak(for: $0) }.max() ?? 0
    }

    private var asNeededFirst: Bool {
        store.asNeededMedications.contains { !store.dosesInLast24Hours(for: $0).isEmpty }
    }

    private var streakLine: String {
        let meds = streakMedications
        guard bestStreak > 0, let best = meds.max(by: { store.streak(for: $0) < store.streak(for: $1) }) else {
            let missedToday = store.todaySlots.contains { if case .missed = store.state(of: $0) { return true }; return false }
            return missedToday ? "Your next dose starts a new streak" : "Log every dose today to start a streak"
        }
        // Weekly medicines count doses, not days.
        if best.isIntervalDosing { return "\(bestStreak) \(best.displayName) doses in a row" }
        if meds.count == 1 { return "\(bestStreak)-day \(best.displayName) streak" }
        return "\(bestStreak)-day streak on \(best.displayName)"
    }

    /// Weekly and every-few-weeks doses due in the next two weeks, but not today.
    private var comingUp: [(med: UserMedication, slot: DoseSlot)] {
        store.scheduledMedications.filter(\.isIntervalDosing).compactMap { med in
            guard let slot = store.nextSlot(for: med), slot.day > store.today,
                  let days = PipStore.calendar.dateComponents([.day], from: store.today, to: slot.day).day, days <= 14 else { return nil }
            return (med, slot)
        }
        .sorted { $0.slot.scheduledDate < $1.slot.scheduledDate }
    }

    private var comingUpSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Coming up")
            ForEach(comingUp, id: \.slot.id) { item in ComingUpRow(med: item.med, slot: item.slot) }
        }
    }

    private var asNeededSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("As needed")
            ForEach(store.asNeededMedications) { med in AsNeededRow(med: med) }
            Text("No reminders for these. Tap “Took one” when you take a dose and Pip keeps count against your limits.")
                .font(.system(.caption, design: .rounded)).foregroundStyle(Theme.inkSoft).padding(.horizontal, 4)
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(.footnote, design: .rounded, weight: .bold))
            .foregroundStyle(Theme.inkSoft)
            .textCase(.uppercase)
            .padding(.leading, 4)
    }

    private var progressCard: some View {
        let p = store.todayProgress
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(p.total == 0 ? "No doses today" : (p.done == p.total ? "All done for today" : "\(p.done) of \(p.total) dose\(p.total == 1 ? "" : "s") taken"))
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if p.total > 0 && p.done == p.total {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.mint)
                } else if overdueCount > 0 {
                    Text("\(overdueCount) overdue")
                        .font(.system(.caption, design: .rounded, weight: .heavy)).foregroundStyle(Theme.danger)
                        .padding(.horizontal, 9).padding(.vertical, 4).background(Capsule().fill(Theme.danger.opacity(0.12)))
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.blush)
                    Capsule().fill(Theme.gradient)
                        .frame(width: p.total == 0 ? 0 : geo.size.width * CGFloat(p.done) / CGFloat(p.total))
                }
            }
            .frame(height: 10)
            .animation(.spring(duration: 0.5), value: p.done)
            HStack(spacing: 6) {
                Image(systemName: "flame.fill").foregroundStyle(bestStreak > 0 ? Theme.warning : Theme.inkSoft)
                Text(streakLine)
                    .font(.system(.footnote, design: .rounded, weight: .semibold)).foregroundStyle(Theme.inkSoft)
            }
        }
        .card()
        .accessibilityIdentifier("todayProgress")
    }

    // MARK: Groups

    private func timeGroup(_ time: TimeOfDay, _ slots: [DoseSlot]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(time.label)
                .font(.system(.footnote, design: .rounded, weight: .bold))
                .foregroundStyle(Theme.inkSoft)
                .textCase(.uppercase)
                .padding(.leading, 4)
            ForEach(slots) { slot in
                if let med = store.medication(id: slot.medicationId) {
                    DoseRow(med: med, slot: slot, state: store.state(of: slot),
                            packDay: med.isPack ? (store.packDayIndex(for: med, on: slot.day).map { $0 + 1 }) : nil,
                            isPlacebo: med.isPack && store.packDayKind(for: med, on: slot.day) == .placebo,
                            advice: advice(for: med, slot: slot),
                            onTake: { take(slot) },
                            onMissed: { missSheetSlot = slot },
                            onUndo: { store.clear(slot) })
                }
            }
        }
    }

    /// The one line that matters after a logged miss: this medication's own missed-dose rule, picked by how many days in a row were missed.
    private func advice(for med: UserMedication, slot: DoseSlot) -> String? {
        guard case .missed = store.state(of: slot) else { return nil }
        let run = store.consecutiveMisses(for: med, endingOn: slot.day, since: med.isPack ? store.currentPackStart(for: med) : nil)
        return store.missedAdvice(for: med, run: med.isPack ? run : min(run, 1))
    }

    private func take(_ slot: DoseSlot) {
        store.log(slot, .taken)
        // Controlled substances (stimulants, opioids, benzodiazepines) are logged, never celebrated.
        if let med = store.medication(id: slot.medicationId), store.isControlled(med) {
            quietLogged += 1
            return
        }
        withAnimation(.spring(duration: 0.35)) { mood = .excited }
        celebrate += 1
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            withAnimation { mood = .happy }
        }
    }
}

// MARK: - Dose row

struct DoseRow: View {
    let med: UserMedication
    let slot: DoseSlot
    let state: SlotState
    var packDay: Int?
    var isPlacebo: Bool
    var advice: String? = nil
    let onTake: () -> Void
    let onMissed: () -> Void
    let onUndo: () -> Void

    private var template: MedicationTemplate? { Catalog.shared.template(id: med.catalogId) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 14) {
            MedDot(color: med.color, symbol: template?.symbol ?? "pills.fill", size: 44)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(med.displayName)
                        .font(.system(.body, design: .rounded, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    if template?.controlledSchedule != nil { ControlledBadge() }
                }
                Text(subtitle)
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(2)
                StateChip(state: state)
            }
            Spacer(minLength: 8)
            if case .upcoming = state {
                Button(action: onTake) {
                    Text("Took it")
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .foregroundStyle(med.color.deep)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Capsule().fill(med.color.soft))
                        .overlay(Capsule().strokeBorder(med.color.main.opacity(0.35), lineWidth: 1))
                }
                .accessibilityIdentifier("dose-take-\(med.catalogId)")
            } else if state.isTaken {
                VStack(spacing: 4) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(Theme.mint)
                        .accessibilityIdentifier("dose-taken-\(med.catalogId)")
                    Button("Undo", action: onUndo)
                        .font(.system(.caption, design: .rounded, weight: .semibold))
                        .foregroundStyle(Theme.inkSoft)
                        .accessibilityIdentifier("dose-undo-\(med.catalogId)")
                }
            } else {
                VStack(spacing: 4) {
                    Button(action: onTake) {
                        Text("Took it")
                            .font(.system(.subheadline, design: .rounded, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .background(Capsule().fill(med.color.gradient))
                    }
                    .accessibilityIdentifier("dose-take-\(med.catalogId)")
                    if !state.isLogged {
                        Button("Missed it?", action: onMissed)
                            .font(.system(.caption, design: .rounded, weight: .semibold))
                            .foregroundStyle(Theme.inkSoft)
                            .accessibilityIdentifier("dose-miss-\(med.catalogId)")
                    }
                }
            }
        }
        if let advice {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "lightbulb.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.warning).padding(.top, 2)
                Text(advice)
                    .font(.system(.footnote, design: .rounded, weight: .semibold))
                    .foregroundStyle(Theme.ink.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 10).padding(.leading, 2)
            .transition(.opacity.combined(with: .move(edge: .top)))
            .accessibilityIdentifier("dose-advice-\(med.catalogId)")
        }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(isOverdue ? alert.opacity(0.06) : Color.white)
            .shadow(color: (isOverdue ? alert : med.color.deep).opacity(isOverdue ? 0.14 : 0.08), radius: 12, y: 5))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(isOverdue ? alert.opacity(0.35) : .clear, lineWidth: 1.5))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 3).fill(isOverdue ? alert : med.color.main).frame(width: 5).padding(.vertical, 14).padding(.leading, 4)
        }
        .opacity({ if case .upcoming = state { return 0.92 }; return 1 }())
    }

    private var isOverdue: Bool { if case .overdue = state { return true }; return false }
    /// Overdue chrome is red, except on red/coral medications where it would vanish into the card colour.
    private var alert: Color { Theme.danger }

    private var subtitle: String {
        var parts = [med.dose]
        if med.isIntervalDosing, !med.dose.lowercased().contains("week") { parts.append(med.frequencyLabel.lowercased()) }
        if med.withFood { parts.append("with food") }
        if let packDay { parts.append(isPlacebo ? "pack day \(packDay) · placebo, take it anyway" : "pack day \(packDay)") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Miss reason sheet

struct MissReasonSheet: View {
    @Environment(PipStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let slot: DoseSlot
    @State private var status: DoseStatus = .missed

    var body: some View {
        ZStack {
            Theme.background
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Log a missed dose").font(.system(.title3, design: .rounded, weight: .heavy)).foregroundStyle(Theme.ink)
                        Spacer()
                        Button("Cancel") { dismiss() }.font(.system(.body, design: .rounded, weight: .semibold))
                    }
                    Picker("", selection: $status) {
                        Text("I missed it").tag(DoseStatus.missed)
                        Text("Skipping on purpose").tag(DoseStatus.skipped)
                    }
                    .pickerStyle(.segmented)
                    Text("Why? (helps you spot patterns)")
                        .font(.system(.footnote, design: .rounded, weight: .semibold))
                        .foregroundStyle(Theme.inkSoft)
                    ForEach(MissReason.allCases) { r in
                        Button {
                            store.log(slot, status, reason: r)
                            dismiss()
                        } label: {
                            HStack {
                                Text(r.label).font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink)
                                Spacer()
                            }
                            .padding(14)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                        }
                        .accessibilityIdentifier("reason-\(r.rawValue)")
                    }
                    if let med = store.medication(id: slot.medicationId), let t = Catalog.shared.template(id: med.catalogId), let rule = t.education?.missedDose.first {
                        Callout(symbol: rule.symbol, tint: med.color.deep, title: "What to do now", text: rule.detail)
                    }
                }
                .padding(20)
            }
        }
    }
}
