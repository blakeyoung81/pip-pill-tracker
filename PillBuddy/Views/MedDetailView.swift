import SwiftUI

struct MedDetailView: View {
    @Environment(PipStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let medId: UUID
    @State private var showEdit = false
    @State private var confirmRemove = false
    @State private var graduated = 0

    private var med: UserMedication? { store.medication(id: medId) }
    private var template: MedicationTemplate? { med.flatMap { Catalog.shared.template(id: $0.catalogId) } }

    var body: some View {
        if let med {
            let color = med.color
            let edu = template?.education
            ZStack {
                LinearGradient(colors: [color.soft, Theme.cream, Theme.cream], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
                ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        hero(med: med, edu: edu, color: color)
                        if med.isAsNeeded {
                            AsNeededCard(med: med).id("todayCard")
                        } else {
                            todayCard(med: med, color: color, proxy: proxy).id("todayCard")
                        }
                        if med.isPack { packCard(med: med, color: color) }
                        if let edu {
                            SectionCard(title: "How it works in your body", symbol: "waveform.path.ecg", tint: color.deep, startsExpanded: true, onOpen: { track("how_it_works", med) }) {
                                ForEach(edu.howItWorks, id: \.self) { LessonText($0) }
                            }
                            SectionCard(title: "How to take it", symbol: "checklist", tint: color.deep, onOpen: { track("how_to_take", med) }) {
                                ForEach(Array(edu.howToTake.enumerated()), id: \.offset) { i, s in StepRow(number: i + 1, text: s, tint: color.main) }
                                if let note = template?.foodNote { Callout(symbol: "fork.knife", tint: Theme.warning, title: "Food", text: note) }
                                if let c = edu.courseNote { Callout(symbol: "calendar", tint: color.deep, title: "How long", text: c) }
                            }
                            SectionCard(title: med.isAsNeeded ? "Timing and limits" : "Missed a dose?", symbol: med.isAsNeeded ? "hourglass" : "questionmark.circle.fill", tint: Theme.warning, onOpen: { track("missed_dose", med) }) {
                                ForEach(edu.missedDose) { r in IconRow(symbol: r.symbol, tint: Theme.warning, title: r.title, detail: r.detail) }
                            }
                            SectionCard(title: "Never do this", symbol: "xmark.octagon.fill", tint: Theme.danger, onOpen: { track("do_nots", med) }) {
                                if edu.animation == "oral_contraceptive" { WholePackAnimation().frame(maxWidth: .infinity) }
                                ForEach(edu.doNots) { r in IconRow(symbol: r.symbol, tint: Theme.danger, title: r.title, detail: r.detail) }
                            }
                            SectionCard(title: "What to expect", symbol: "stethoscope", tint: Theme.sky, onOpen: { track("side_effects", med) }) {
                                Text("Common and usually settle down").font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                                ForEach(edu.commonSideEffects, id: \.self) { bullet($0, tint: Theme.sky) }
                                Text("Call your doctor if").font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(Theme.danger).padding(.top, 4)
                                ForEach(edu.callDoctorIf, id: \.self) { bullet($0, tint: Theme.danger) }
                                if edu.animation == "oral_contraceptive" || edu.animation == "isotretinoin" {
                                    poisonControl(med: med)
                                }
                            }
                            SectionCard(title: "Worth knowing", symbol: "lightbulb.fill", tint: Theme.lavender, onOpen: { track("facts", med) }) {
                                ForEach(edu.facts) { f in IconRow(symbol: f.symbol, tint: Theme.lavender, title: f.title, detail: f.detail) }
                            }
                            QuizCard(questions: edu.quiz, color: color, medId: med.catalogId)
                        } else {
                            basicInfo(color: color)
                        }
                        scheduleCard(med: med, color: color)
                        Button(role: .destructive) { confirmRemove = true } label: {
                            Label("Remove this medication", systemImage: "trash")
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        }
                        .padding(.top, 8)
                        .accessibilityIdentifier("removeMedication")
                        Text("Pip is an educational reminder, not medical advice. Your prescriber, your pharmacist and the leaflet in the box always win.")
                            .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft).padding(.horizontal, 4)
                    }
                    .padding(.horizontal, 20).padding(.bottom, 32)
                }
                }
                ConfettiBurst(trigger: graduated, count: 64, duration: 2.4).frame(maxWidth: .infinity, maxHeight: .infinity).allowsHitTesting(false)
            }
            .sensoryFeedback(.success, trigger: graduated)
            .overlay(alignment: .top) {
                LinearGradient(colors: [color.soft, color.soft.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 22).allowsHitTesting(false)
            }
            .navigationTitle(med.displayName)
            .toolbarTitleDisplayMode(.inline)
            .toolbarBackground(color.soft, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .primaryAction) { Button("Edit") { showEdit = true }.accessibilityIdentifier("editMedication") } }
            .sheet(isPresented: $showEdit) { MedSetupView(mode: .edit(med)) }
            .alert("Remove \(med.displayName)?", isPresented: $confirmRemove) {
                Button("Remove", role: .destructive) { store.remove(id: med.id); dismiss() }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Its reminders stop and its history is deleted from this phone.") }
            .onAppear { Analytics.shared.track("medication_viewed", screen: "med_detail", ["catalog_id": med.catalogId]) }
        } else {
            EmptyState(symbol: "trash", title: "Removed", text: "")
        }
    }

    // MARK: Pieces

    private func hero(med: UserMedication, edu: Education?, color: MedColor) -> some View {
        VStack(spacing: 10) {
            MedicationHero(key: edu?.animation ?? "generic", color: color, placeboCount: med.packType.map { $0 == .combined21 ? 7 : $0.placeboDays },
                           variant: heroVariant(med))
                .frame(maxWidth: .infinity)
            VStack(spacing: 4) {
                Text(med.packType == .progestinOnly24 ? "One pill. Every day. 24‑hour window." : (edu?.tagline ?? (template?.drugClass ?? "")))
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                if let w = edu?.whatItIsFor {
                    Text(w).font(.system(.subheadline, design: .rounded)).foregroundStyle(Theme.inkSoft).multilineTextAlignment(.center)
                }
                Text("\(template?.genericName.capitalized ?? med.displayName) · \(template?.drugClass ?? "")")
                    .font(.system(.caption, design: .rounded, weight: .semibold)).foregroundStyle(color.deep)
                    .multilineTextAlignment(.center)
                    .padding(.top, 2)
            }
        }
        .padding(.top, 6)
    }

    /// The generic hero stays calm for as-needed and controlled medicines, shows a pen for shots, and a calendar for weekly doses.
    private func heroVariant(_ med: UserMedication) -> HeroVariant {
        if med.isAsNeeded || store.isControlled(med) { return .asNeeded }
        if med.isIntervalDosing { return template?.symbol == "syringe.fill" ? .injection : .weekly }
        if template?.symbol == "syringe.fill" { return .injection }
        return .standard
    }

    private struct Graduation {
        let packNo: Int; let key: String; let celebrated: Bool; let canGraduate: Bool; let isLastDay: Bool
    }

    private func graduation(for med: UserMedication) -> Graduation? {
        guard let type = med.packType else { return nil }
        let day = store.todayPackDay(for: med)
        let lastDay = type.packLength - 1
        let todayTaken = store.primarySlot(for: med).map { store.state(of: $0).isTaken } ?? false
        let packNo = store.packNumber(for: med, on: store.today)
        let key = "pip.graduated.\(med.id.uuidString).\(packNo)"
        let celebrated = UserDefaults.standard.bool(forKey: key)
        let can = day == lastDay && (todayTaken || type.kind(ofDay: day) == .breakDay) && !celebrated
        return Graduation(packNo: packNo, key: key, celebrated: celebrated, canGraduate: can, isLastDay: day == lastDay)
    }

    private func graduationBlock(_ g: Graduation, med: UserMedication, proxy: ScrollViewProxy) -> some View {
        Group {
            if g.canGraduate {
                Button {
                    UserDefaults.standard.set(true, forKey: g.key)
                    Analytics.shared.track("pack_graduated", ["pack_number": g.packNo, "catalog_id": med.catalogId])
                    withAnimation(.spring(duration: 0.4)) { graduated += 1 }
                    withAnimation(.easeInOut(duration: 0.45)) { proxy.scrollTo("todayCard", anchor: .top) }
                } label: { Label("Graduate this pack", systemImage: "graduationcap.fill") }
                .buttonStyle(.primary(med.color))
                .accessibilityIdentifier("graduatePack")
            } else if g.isLastDay && g.celebrated {
                HStack(spacing: 12) {
                    PillMascot(mood: .excited).frame(width: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Pack \(g.packNo) done.").font(.system(.body, design: .rounded, weight: .heavy)).foregroundStyle(Theme.ink)
                        Text("Pack \(g.packNo + 1) starts tomorrow, day 1. Same time, same habit.").font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft)
                    }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.mint.opacity(0.14)))
                .transition(.scale.combined(with: .opacity))
                .accessibilityIdentifier("graduatedCallout")
            }
        }
    }

    /// Consecutive missed days ending today, counted within the current pack (or the whole history for non-pack meds).
    private func missedRun(_ med: UserMedication) -> Int {
        store.consecutiveMisses(for: med, since: med.isPack ? store.currentPackStart(for: med) : nil)
    }

    /// The "missed two or more" rule with this pack's real hormone-week boundary (shared with the Today tab).
    private func missedRunText(_ med: UserMedication) -> String? {
        store.missedAdvice(for: med, run: missedRun(med))
    }

    private func todayCard(med: UserMedication, color: MedColor, proxy: ScrollViewProxy) -> some View {
        let slots = store.slots(for: med, on: store.today)
        let grad = graduation(for: med)
        let run = missedRun(med)
        return VStack(alignment: .leading, spacing: 12) {
            if let grad { graduationBlock(grad, med: med, proxy: proxy) }
            HStack {
                Text("Today").font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                if med.isIntervalDosing {
                    Text(med.frequencyLabel)
                        .font(.system(.caption, design: .rounded, weight: .heavy)).foregroundStyle(color.deep)
                        .padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(color.soft))
                        .accessibilityIdentifier("frequencyChip")
                }
                Spacer()
                let streak = store.streak(for: med)
                if streak > 0 && !store.isControlled(med) {
                    Text(med.isIntervalDosing ? "\(streak) in a row" : "\(streak) day streak")
                        .font(.system(.caption, design: .rounded, weight: .bold)).foregroundStyle(Theme.warning)
                        .padding(.horizontal, 10).padding(.vertical, 5).background(Capsule().fill(Theme.warning.opacity(0.12)))
                }
            }
            if slots.isEmpty {
                if med.isIntervalDosing, let next = store.nextSlot(for: med) {
                    HStack(spacing: 10) {
                        Image(systemName: "calendar.badge.clock").font(.system(size: 22, weight: .bold)).foregroundStyle(color.deep)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Not due today").font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                            Text("Next dose \(next.day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())) at \(next.time.label)")
                                .font(.system(.subheadline, design: .rounded)).foregroundStyle(Theme.inkSoft)
                        }
                    }
                    .accessibilityIdentifier("nextDose")
                } else {
                    Text(med.isPack ? "Break day. No pill today." : "Nothing scheduled today.")
                        .font(.system(.subheadline, design: .rounded)).foregroundStyle(Theme.inkSoft)
                }
            }
            ForEach(slots) { slot in
                let st = store.state(of: slot)
                HStack {
                    Text(slot.time.label).font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink)
                    StateChip(state: st)
                    Spacer()
                    if st.isTaken {
                        Button("Undo") { store.clear(slot) }.font(.system(.footnote, design: .rounded, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                    } else {
                        Button { store.log(slot, .taken) } label: {
                            Text("Took it").font(.system(.subheadline, design: .rounded, weight: .heavy)).foregroundStyle(.white)
                                .padding(.horizontal, 14).padding(.vertical, 8).background(Capsule().fill(color.gradient))
                        }
                    }
                }
            }
            if run >= 2, let text = missedRunText(med) {
                Callout(symbol: "exclamationmark.2", tint: Theme.warning, title: "Missed \(run) in a row. Here's the plan.", text: text)
                    .accessibilityIdentifier("missedRunCallout")
            }
            if let a = store.adherence(for: med) {
                HStack(spacing: 6) {
                    Image(systemName: "chart.bar.fill").foregroundStyle(color.deep)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(Int((a * 100).rounded()))% of doses taken in the last 30 days")
                        Text("\(store.missedCount(for: med)) missed")
                    }
                    .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft)
                }
            }
        }
        .card()
    }

    private func packCard(med: UserMedication, color: MedColor) -> some View {
        guard let type = med.packType else { return AnyView(EmptyView()) }
        let day = store.todayPackDay(for: med)
        let lastDay = type.packLength - 1
        let grad = graduation(for: med)
        let packNo = store.packNumber(for: med, on: store.today)
        let title = grad?.celebrated == true && day == lastDay ? "Pack \(packNo) complete" : "Pack \(packNo) · day \(day + 1) of \(type.packLength)"
        return AnyView(
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                            .contentTransition(.numericText())
                        Text(type.title).font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft)
                    }
                    Spacer()
                }
                PackGridView(med: med)
                HStack(spacing: 12) {
                    legend(Theme.mint, "Taken"); legend(color.main, "Today"); legend(Theme.danger, "Missed")
                    legend(color.soft, "Upcoming")
                    if type == .combined21 { legend(Color(hex: 0xD9D2D6), "Break") }
                    else if type.hasPlaceboPills { legend(Color(hex: 0xD9D2D6), "Placebo") }
                }
                let run = missedRun(med)
                if run >= 2, let text = missedRunText(med) {
                    Callout(symbol: "exclamationmark.2", tint: Theme.warning, title: "Missed \(run) in a row on this pack.", text: text)
                } else {
                    switch type {
                    case .combined21:
                        Callout(symbol: "moon.zzz.fill", tint: color.deep, title: "The last 7 days are a break.",
                                text: "No pills for 7 days, then start the next pack on day 29 even if you're still bleeding.")
                    case .progestinOnly:
                        Callout(symbol: "clock.badge.exclamationmark", tint: color.deep, title: "Every pill is active. No placebo row, no break.",
                                text: "Start the next pack the day after this one ends. Timing is what matters: same 3‑hour window every day. When you tap the last one, you graduate the pack.")
                    case .progestinOnly24:
                        Callout(symbol: "clock.arrow.circlepath", tint: color.deep, title: "24 active, then 4 white reminder pills.",
                                text: "Slynd is the one mini pill with a placebo row. Take the white ones too, then start the next pack the day after. Your window is 24 hours, not 3.")
                    case .combined24:
                        Callout(symbol: "circle.lefthalf.filled", tint: color.deep, title: "The last 4 pills are a different colour on purpose.",
                                text: "Days 25–28 are placebo pills: no hormone, just there to keep your daily habit going. Take them anyway. When you tap the last one, you graduate the pack.")
                    default:
                        Callout(symbol: "circle.lefthalf.filled", tint: color.deep, title: "The last row is a different colour on purpose.",
                                text: "Days \(type.activeDays + 1)–\(type.packLength) are placebo pills: no hormone, just there to keep your daily habit going. Take them anyway. When you tap the last one, you graduate the pack.")
                    }
                }
            }
            .card()
        )
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { Circle().fill(c).frame(width: 9, height: 9); Text(t).font(.system(.caption2, design: .rounded)).foregroundStyle(Theme.inkSoft) }
    }

    private func scheduleCard(med: UserMedication, color: MedColor) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Schedule").font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer()
                Button("Edit") { showEdit = true }.font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(color.deep)
            }
            row("Dose", med.dose)
            row("How often", med.frequencyLabel)
            if med.isAsNeeded {
                row("Limits", med.limitsLabel ?? "None set")
            } else {
                row(med.isIntervalDosing ? "Time" : "Times", med.times.sorted().map(\.label).joined(separator: ", "))
            }
            if med.isIntervalDosing, let next = store.nextSlot(for: med) {
                row("Next dose", next.day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
            }
            if let cs = template?.controlledSchedule {
                row("Controlled", "Schedule \(cs) · keep it locked up, never share")
            }
            row(med.startDate > Date() ? "First dose" : "Started", med.startDate.formatted(date: .abbreviated, time: .omitted))
            if let e = med.endDate { row("Ends", e.formatted(date: .abbreviated, time: .omitted) + (med.daysRemaining.map { " · \(max(0, $0)) days left" } ?? "")) }
            if let t = template, let post = t.postCourseContraceptionDays, let e = med.endDate,
               let until = Calendar.current.date(byAdding: .day, value: post, to: e) {
                row("Birth control until", until.formatted(date: .abbreviated, time: .omitted))
            }
            row("Reminders", med.remindersEnabled ? (med.nudges ? "On, with nudges" : "On") : "Off")
            if !med.reason.isEmpty { row("For", med.reason) }
        }
        .card()
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) {
            Text(k).font(.system(.subheadline, design: .rounded)).foregroundStyle(Theme.inkSoft).frame(width: 130, alignment: .leading)
            Text(v).font(.system(.subheadline, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink)
            Spacer()
        }
    }

    private func basicInfo(color: MedColor) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("About").font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
            if let t = template {
                row("Class", t.drugClass)
                if let f = t.foodNote { Callout(symbol: "fork.knife", tint: Theme.warning, title: "Food", text: f) }
            }
            Text("Full lessons for this one are coming. Until then: take it exactly as the label says, and ask your pharmacist anything you're unsure about.")
                .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft)
        }
        .card()
    }

    private func bullet(_ t: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle().fill(tint).frame(width: 7, height: 7).padding(.top, 7)
            Text(t).font(.system(.subheadline, design: .rounded)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func poisonControl(med: UserMedication) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Took too much?").font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
            if let url = URL(string: "tel:18002221222") {
                Link(destination: url) {
                    Label("Call Poison Control · 1-800-222-1222", systemImage: "phone.fill")
                        .font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 8).background(Capsule().fill(Theme.danger))
                }
                .simultaneousGesture(TapGesture().onEnded { Analytics.shared.track("poison_control_tapped", screen: "med_detail", ["catalog_id": med.catalogId]) })
            }
        }
        .padding(.top, 4)
    }

    private func track(_ section: String, _ med: UserMedication) {
        Analytics.shared.track("education_section_opened", screen: "med_detail", ["catalog_id": med.catalogId, "section": section])
    }
}

// MARK: - Quiz

struct QuizCard: View {
    let questions: [QuizQuestion]
    let color: MedColor
    let medId: String
    @State private var index = 0
    @State private var picked: Int?
    @State private var correct = 0
    @State private var done = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Image(systemName: "brain.head.profile").font(.system(size: 17, weight: .bold)).foregroundStyle(color.deep)
                    .frame(width: 38, height: 38).background(Circle().fill(color.soft))
                Text("Test yourself").font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                Spacer()
                Text("\(min(index + 1, questions.count))/\(questions.count)").font(.system(.caption, design: .rounded, weight: .bold)).foregroundStyle(Theme.inkSoft)
            }
            if done {
                VStack(spacing: 8) {
                    PillMascot(mood: correct == questions.count ? .excited : .happy).frame(width: 120)
                    Text(correct == questions.count ? "Perfect. You've got this one." : "\(correct) of \(questions.count). Read the answers above and try again tomorrow.")
                        .font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
                    Button("Try again") { index = 0; picked = nil; correct = 0; done = false }
                        .buttonStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            } else if questions.indices.contains(index) {
                let q = questions[index]
                Text(q.question).font(.system(.body, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                ForEach(Array(q.options.enumerated()), id: \.offset) { i, opt in
                    Button {
                        guard picked == nil else { return }
                        picked = i
                        if i == q.answerIndex { correct += 1 }
                        Analytics.shared.track("quiz_answered", ["catalog_id": medId, "question": index, "correct": i == q.answerIndex])
                    } label: {
                        HStack {
                            Text(opt).font(.system(.subheadline, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
                            Spacer()
                            if let p = picked {
                                if i == q.answerIndex { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.mint) }
                                else if i == p { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.danger) }
                            }
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(backgroundFor(i, q)))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(borderFor(i, q), lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("quiz-option-\(i)")
                }
                if picked != nil {
                    Text(q.explanation).font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft).fixedSize(horizontal: false, vertical: true)
                    Button(index + 1 < questions.count ? "Next question" : "See result") {
                        if index + 1 < questions.count { index += 1; picked = nil } else { done = true }
                    }
                    .buttonStyle(.secondary)
                    .accessibilityIdentifier("quiz-next")
                }
            }
        }
        .card(padding: 16)
        .animation(.spring(duration: 0.3), value: picked)
    }

    private func backgroundFor(_ i: Int, _ q: QuizQuestion) -> Color {
        guard let p = picked else { return Theme.cream }
        if i == q.answerIndex { return Theme.mint.opacity(0.12) }
        if i == p { return Theme.danger.opacity(0.1) }
        return Theme.cream
    }
    private func borderFor(_ i: Int, _ q: QuizQuestion) -> Color {
        guard let p = picked else { return Theme.blush }
        if i == q.answerIndex { return Theme.mint }
        if i == p { return Theme.danger }
        return Theme.blush
    }
}

// MARK: - Pack grid (birth control)

struct PackGridView: View {
    @Environment(PipStore.self) private var store
    let med: UserMedication
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 7)

    var body: some View {
        if let type = med.packType {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(0..<type.packLength, id: \.self) { i in
                    let date = store.date(forPackDay: i, med: med)
                    let kind = type.kind(ofDay: i)
                    let slot = store.slots(for: med, on: date).first
                    let state: SlotState? = slot.map { store.state(of: $0) }
                    PackDayCell(day: i + 1, kind: kind, state: kind == .breakDay ? nil : state, isToday: Calendar.current.isDate(date, inSameDayAs: store.today), color: med.color)
                        .onTapGesture {
                            guard let slot, date <= store.today else { return }
                            withAnimation(.spring(duration: 0.3)) {
                                if store.state(of: slot).isTaken { store.clear(slot) } else { store.log(slot, .taken, at: slot.scheduledDate) }
                            }
                        }
                        .accessibilityIdentifier("packDay-\(i + 1)")
                }
            }
        }
    }
}

struct PackDayCell: View {
    let day: Int
    let kind: PillType.DayKind
    let state: SlotState?
    let isToday: Bool
    let color: MedColor
    @State private var pulse = false

    private enum Look { case breakDay, taken, missed, today, upcoming }

    private var look: Look {
        if kind == .breakDay { return .breakDay }
        switch state {
        case .some(.taken): return .taken
        case .some(.missed), .some(.skipped): return .missed
        case .some(.overdue): return isToday ? .today : .missed
        default: return isToday ? .today : .upcoming
        }
    }

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                switch look {
                case .breakDay:
                    Circle().strokeBorder(Theme.inkSoft.opacity(0.4), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    Image(systemName: "moon.zzz.fill").font(.system(size: 11)).foregroundStyle(Theme.inkSoft.opacity(0.6))
                case .taken:
                    Circle().fill(kind == .placebo ? Color(hex: 0xD9D2D6) : Theme.mint)
                    if kind == .placebo { Circle().strokeBorder(Theme.mint, lineWidth: 2.5) }
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(kind == .placebo ? Theme.mint : .white)
                case .missed:
                    Circle().fill(Theme.danger.opacity(0.12)); Circle().strokeBorder(Theme.danger, lineWidth: 2)
                    Image(systemName: "exclamationmark").font(.system(size: 13, weight: .heavy)).foregroundStyle(Theme.danger)
                case .today:
                    Circle().fill(color.main.opacity(0.35)).scaleEffect(pulse ? 1.4 : 1).opacity(pulse ? 0 : 1)
                    Circle().fill(color.gradient)
                    Circle().strokeBorder(.white, lineWidth: 2.5).padding(2)
                    TabletGraphic(size: 15, color: .white, secondary: color.soft)
                case .upcoming:
                    Circle().fill(kind == .placebo ? Color(hex: 0xEDE7EA) : color.soft)
                    TabletGraphic(size: 15, color: kind == .placebo ? Color(hex: 0xC9BFC5) : color.main, secondary: kind == .placebo ? Color(hex: 0xE3DCE0) : color.soft).opacity(0.9)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            Text("\(day)").font(.system(size: 10, weight: isToday ? .heavy : .semibold, design: .rounded)).foregroundStyle(isToday ? color.deep : Theme.inkSoft)
        }
        .onAppear {
            guard look == .today else { return }
            withAnimation(.easeOut(duration: 1.4).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}
