import SwiftUI

// As-needed ("PRN") medications: no schedule, no reminders, no streaks.
// The person logs each dose; Pip keeps count against the limits from their label
// and asks before logging one that breaks them. It records reality either way.

private let nbsp = "\u{00A0}"

extension UserMedication {
    /// "At least 4 h apart · up to 6 in 24 h" with non-breaking spaces so numbers never split from their units.
    var limitsLine: String? {
        var parts: [String] = []
        if let h = minHoursBetween, h > 0 { parts.append("At least \(Self.hoursText(h))\(nbsp)apart".replacingOccurrences(of: " h", with: "\(nbsp)h")) }
        if let m = maxDosesPerDay, m > 0 { parts.append("up\(nbsp)to\(nbsp)\(m)\(nbsp)in\(nbsp)24\(nbsp)h") }
        guard !parts.isEmpty else { return nil }
        var s = parts.joined(separator: " · ")
        s = s.prefix(1).uppercased() + s.dropFirst()
        return s
    }

    /// The dose without a trailing frequency word ("15 mg weekly" -> "15 mg") for places that say the frequency separately.
    var shortDose: String {
        var d = dose
        for word in [" weekly", " once a week", " every 13 weeks"] {
            if let r = d.range(of: word, options: [.caseInsensitive, .backwards]) { d.removeSubrange(r) }
        }
        if d.count > 18, let r = d.range(of: #"^[0-9][0-9.,/ ]*\s*(mg|mcg|units?|mL|IU)"#, options: .regularExpression) {
            return String(d[r])   // "150 mg shot in the muscle" -> "150 mg"
        }
        return d.count > 28 ? String(d.prefix(26)) + "…" : d
    }
}

/// Asks before logging a dose that's too soon, over the daily limit, or over the acetaminophen ceiling.
private struct AsNeededConfirm: ViewModifier {
    @Environment(PipStore.self) private var store
    let med: UserMedication
    @Binding var pending: PipStore.AsNeededCheck?
    var onLogged: () -> Void = {}

    func body(content: Content) -> some View {
        content.alert(title, isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            Button("Cancel", role: .cancel) { pending = nil }
                .keyboardShortcut(.defaultAction)
            Button("Log it anyway", role: .destructive) {
                store.logAsNeeded(med)
                Analytics.shared.track("as_needed_limit_overridden", ["catalog_id": med.catalogId, "reason": reason])
                pending = nil
                onLogged()
            }
            .accessibilityIdentifier("prn-log-anyway")
        } message: {
            Text(message)
        }
    }

    private var reason: String {
        switch pending {
        case .tooSoon: return "too_soon"
        case .atLimit: return "at_limit"
        case .acetaminophen: return "acetaminophen"
        default: return "ok"
        }
    }

    private var title: String {
        switch pending {
        case .atLimit: return "That's over your daily limit"
        case .acetaminophen: return "That's a lot of acetaminophen"
        default: return "Too soon for your label"
        }
    }

    private var message: String {
        let poison = "Took more than you should? Call Poison Control: 1-800-222-1222. Trouble breathing: call 911."
        switch pending {
        case .tooSoon(let next):
            let gap = med.minHoursBetween.map { UserMedication.hoursText($0) } ?? "the gap on your label"
            return "Your limit for \(med.displayName) is at least \(gap) between doses. The earliest next dose is \(next.formatted(date: .omitted, time: .shortened)). Log one now anyway?\n\n\(poison)"
        case .atLimit(let count, let max, let next):
            return "Your limit for \(med.displayName) is \(max) in 24 hours, and \(count) are already logged. The earliest next dose is \(next.formatted(date: .omitted, time: .shortened)). Log another anyway?\n\n\(poison)"
        case .acetaminophen(let total, let products):
            let list = ListFormatter.localizedString(byJoining: products)
            return "Another dose would put you at about \(total.formatted()) mg of acetaminophen in 24 hours from \(list). Most labels say no more than 3,000 to 4,000 mg a day from all products, and too much can badly damage your liver. Log it anyway?\n\n\(poison)"
        default:
            return ""
        }
    }
}

extension View {
    func asNeededConfirm(med: UserMedication, pending: Binding<PipStore.AsNeededCheck?>, onLogged: @escaping () -> Void = {}) -> some View {
        modifier(AsNeededConfirm(med: med, pending: pending, onLogged: onLogged))
    }
}

/// Where an as-needed medication stands right now: a short state line and a time line, both allowed to wrap.
struct AsNeededStatus: View {
    @Environment(PipStore.self) private var store
    let med: UserMedication

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let now = context.date
            let check = store.asNeededCheck(for: med, now: now)
            let recent = store.dosesInLast24Hours(for: med, now: now).count
            let last = store.asNeededDoses(for: med).last?.at
            let apap = store.acetaminophenPerDose(med) == nil ? nil : store.acetaminophenLast24Hours(now: now).mg
            VStack(alignment: .leading, spacing: 3) {
                let (headline, color, symbol) = state(check: check, recent: recent, last: last)
                Label(headline, systemImage: symbol)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(color)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = timeLine(check: check, last: last, now: now) {
                    Text(detail)
                        .font(.system(.caption, design: .rounded, weight: .semibold))
                        .foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let apap, apap >= 2000, check.isAcetaminophen == false {
                    // Shown on every product that contains acetaminophen, not just the one being logged.
                    Label("Acetaminophen, 24\u{00A0}h: \(Int(apap).formatted())\u{00A0}of \(Int(PipStore.acetaminophenCeilingMg).formatted())\u{00A0}mg",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(apap >= PipStore.acetaminophenCeilingMg * 0.8 ? Theme.danger : Theme.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("prn-apap-\(med.catalogId)")
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("prn-status-\(med.catalogId)")
        }
    }

    private func state(check: PipStore.AsNeededCheck, recent: Int, last: Date?) -> (String, Color, String) {
        if case .acetaminophen(let total, _) = check {
            return ("One more would be \(total.formatted())\u{00A0}mg acetaminophen in 24\u{00A0}h", Theme.danger, "exclamationmark.triangle.fill")
        }
        switch check {
        case .tooSoon:
            return (count(recent) ?? "Too soon for another", Theme.warning, "hourglass")
        case .atLimit(let n, let max, _):
            return ("\(n) of \(max) in 24\u{00A0}h · limit reached", Theme.danger, "exclamationmark.circle.fill")
        case .acetaminophen:
            return ("Near the acetaminophen limit", Theme.danger, "exclamationmark.triangle.fill")
        case .ok:
            if recent > 0, let c = count(recent) { return (c, Theme.inkSoft, "checkmark.circle") }
            return (last == nil ? "None logged yet" : "None in the last 24\u{00A0}h", Theme.inkSoft, last == nil ? "circle.dashed" : "clock")
        }
    }

    private func count(_ recent: Int) -> String? {
        guard recent > 0 else { return nil }
        if let max = med.maxDosesPerDay { return "\(recent) of \(max) in 24\u{00A0}h" }
        return "\(recent) in 24\u{00A0}h"
    }

    private func timeLine(check: PipStore.AsNeededCheck, last: Date?, now: Date) -> String? {
        switch check {
        case .tooSoon(let next), .atLimit(_, _, let next):
            return "Wait until \(next.formatted(date: .omitted, time: .shortened))"
        default:
            guard let last else { return nil }
            let when = Calendar.current.isDate(last, inSameDayAs: now)
                ? last.formatted(date: .omitted, time: .shortened)
                : last.formatted(.dateTime.weekday(.abbreviated).hour().minute())
            return "Last \(when)"
        }
    }
}

/// Small lock shown next to controlled substances.
struct ControlledBadge: View {
    var body: some View {
        Image(systemName: "lock.fill")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Theme.inkSoft)
            .accessibilityLabel("Controlled substance")
    }
}

/// Row on the Today tab.
struct AsNeededRow: View {
    @Environment(PipStore.self) private var store
    let med: UserMedication
    @State private var pending: PipStore.AsNeededCheck?
    @State private var logged = 0
    @State private var editing = false

    private var template: MedicationTemplate? { Catalog.shared.template(id: med.catalogId) }

    var body: some View {
        let last = store.asNeededDoses(for: med).last
        let canUndo = last.map { Date().timeIntervalSince($0.at) < 12 * 3600 } ?? false
        HStack(alignment: .center, spacing: 14) {
            MedDot(color: med.color, symbol: template?.symbol ?? "pills.fill", size: 44)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(med.displayName)
                        .font(.system(.body, design: .rounded, weight: .bold))
                        .foregroundStyle(Theme.ink)
                    if template?.controlledSchedule != nil { ControlledBadge() }
                }
                Text(med.dose)
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
                if let limits = med.limitsLine {
                    Text(limits)
                        .font(.system(.footnote, design: .rounded))
                        .foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if med.maxDosesPerDay == nil {
                    Button { editing = true } label: {
                        Label("Add your label's daily limit", systemImage: "plus.circle.fill")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(Theme.warning)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("prn-addlimit-\(med.catalogId)")
                }
                AsNeededStatus(med: med)
            }
            Spacer(minLength: 8)
            VStack(spacing: 4) {
                Button { attempt() } label: {
                    Text("Took one")
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .foregroundStyle(med.color.deep)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Capsule().fill(med.color.soft))
                        .overlay(Capsule().strokeBorder(med.color.main.opacity(0.35), lineWidth: 1))
                }
                .accessibilityIdentifier("prn-take-\(med.catalogId)")
                // Space for Undo is always reserved so the button doesn't jump when it appears.
                Button("Undo") { if let last { withAnimation { store.undoAsNeeded(last, med: med) } } }
                    .font(.system(.caption, design: .rounded, weight: .semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .opacity(canUndo ? 1 : 0)
                    .disabled(!canUndo)
                    .accessibilityHidden(!canUndo)
                    .accessibilityIdentifier("prn-undo-\(med.catalogId)")
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white)
            .shadow(color: med.color.deep.opacity(0.08), radius: 12, y: 5))
        .overlay(alignment: .leading) {
            // Dashed rail: as needed, not on a schedule.
            Rectangle().fill(.clear).frame(width: 5).padding(.vertical, 14).padding(.leading, 4)
                .overlay(Capsule().stroke(med.color.main, style: StrokeStyle(lineWidth: 3, dash: [4, 4])).frame(width: 3))
        }
        .sensoryFeedback(.impact(weight: .light), trigger: logged)
        .asNeededConfirm(med: med, pending: $pending) { logged += 1 }
        .sheet(isPresented: $editing) { MedSetupView(mode: .edit(med)) }
    }

    private func attempt() {
        let check = store.asNeededCheck(for: med)
        if check == .ok {
            withAnimation { _ = store.logAsNeeded(med) }
            logged += 1
        } else {
            pending = check
        }
    }
}

/// Card at the top of an as-needed medication's page.
struct AsNeededCard: View {
    @Environment(PipStore.self) private var store
    let med: UserMedication
    @State private var pending: PipStore.AsNeededCheck?
    @State private var logged = 0

    var body: some View {
        let recent = store.dosesInLast24Hours(for: med)
        let week = store.asNeededDoses(for: med, since: Date().addingTimeInterval(-7 * 24 * 3600))
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("As needed").font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                AsNeededStatus(med: med)
            }
            if let limits = med.limitsLine {
                Label(limits, systemImage: "gauge.with.dots.needle.33percent")
                    .font(.system(.footnote, design: .rounded, weight: .semibold)).foregroundStyle(med.color.deep)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if med.maxDosesPerDay == nil {
                Text("No daily limit set. Add the one on your label with Edit so Pip can warn you.")
                    .font(.system(.footnote, design: .rounded, weight: .semibold)).foregroundStyle(Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if recent.isEmpty {
                Text("Nothing logged in the last 24 hours.")
                    .font(.system(.subheadline, design: .rounded)).foregroundStyle(Theme.inkSoft)
            } else {
                ForEach(recent.reversed()) { dose in
                    HStack {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.mint)
                        Text(dose.at.formatted(date: .omitted, time: .shortened))
                            .font(.system(.body, design: .rounded, weight: .semibold)).foregroundStyle(Theme.ink)
                        Text(dose.at.formatted(.relative(presentation: .named)))
                            .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft)
                        Spacer()
                        if dose == recent.last {
                            Button("Undo") { withAnimation { store.undoAsNeeded(dose, med: med) } }
                                .font(.system(.footnote, design: .rounded, weight: .semibold)).foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
            }
            Button { attempt() } label: { Label("Took one", systemImage: "plus") }
                .buttonStyle(.primary(med.color))
                .accessibilityIdentifier("prn-detail-take")
            Text("\(week.count) in the last 7 days")
                .font(.system(.footnote, design: .rounded)).foregroundStyle(Theme.inkSoft)
        }
        .card()
        .sensoryFeedback(.impact(weight: .light), trigger: logged)
        .asNeededConfirm(med: med, pending: $pending) { logged += 1 }
    }

    private func attempt() {
        let check = store.asNeededCheck(for: med)
        if check == .ok {
            withAnimation { _ = store.logAsNeeded(med) }
            logged += 1
        } else {
            pending = check
        }
    }
}

/// Weekly and every-few-weeks medications on days they aren't due.
struct ComingUpRow: View {
    let med: UserMedication
    let slot: DoseSlot

    private var template: MedicationTemplate? { Catalog.shared.template(id: med.catalogId) }

    var body: some View {
        HStack(spacing: 12) {
            MedDot(color: med.color, symbol: template?.symbol ?? "pills.fill", size: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(med.displayName).font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(Theme.ink)
                Text("\(med.shortDose) · \(med.frequencyLabel)")
                    .font(.system(.caption, design: .rounded)).foregroundStyle(Theme.inkSoft)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text(dayText).font(.system(.subheadline, design: .rounded, weight: .heavy)).foregroundStyle(med.color.deep)
                Text(slot.time.label).font(.system(.caption, design: .rounded)).foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(med.color.soft.opacity(0.55)))
        .accessibilityIdentifier("comingup-\(med.catalogId)")
    }

    private var dayText: String { Self.dayText(slot.day) }

    /// "Tomorrow", "Sat 19", "Thu 25": one format everywhere a next dose is named.
    static func dayText(_ day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Today" }
        if cal.isDateInTomorrow(day) { return "Tomorrow" }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: day).day ?? 0
        return days < 7 ? day.formatted(.dateTime.weekday(.abbreviated).day()) : day.formatted(.dateTime.month(.abbreviated).day())
    }
}
