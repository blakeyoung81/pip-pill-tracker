import Foundation
import Observation
import UserNotifications

// MARK: - Pack-based pill types (birth control)

enum PillType: String, Codable, CaseIterable, Identifiable {
    case combined28
    case combined24
    case combined21
    case progestinOnly
    case progestinOnly24
    case extended91

    var id: String { rawValue }

    var title: String {
        switch self {
        case .combined28: return "28‑day pack · 21 active + 7 placebo"
        case .combined24: return "28‑day pack · 24 active + 4 placebo"
        case .combined21: return "21‑day pack · 7‑day break"
        case .progestinOnly: return "Mini pill · 28 active"
        case .progestinOnly24: return "Slynd · 24 active + 4 placebo"
        case .extended91: return "91‑day pack · 84 active + 7 placebo"
        }
    }

    var shortTitle: String {
        switch self {
        case .combined28: return "21 + 7 pack"
        case .combined24: return "24 + 4 pack"
        case .combined21: return "21‑day pack"
        case .progestinOnly: return "Mini pill"
        case .progestinOnly24: return "Slynd 24 + 4"
        case .extended91: return "91‑day extended"
        }
    }

    var detail: String {
        switch self {
        case .combined28:
            return "21 hormone pills, then 7 reminder (placebo) pills. Sprintec, Yasmin, Junel, Apri, Aviane and most generics. Take one every day, including the placebo week, so you never lose the habit."
        case .combined24:
            return "24 hormone pills, then 4 reminder (placebo) pills. Yaz, Beyaz, Gianvi, Loryna, Nikki, Lo Loestrin Fe. Fewer placebo days, so the last row is shorter."
        case .combined21:
            return "21 hormone pills, then a 7-day break with no pills. Start the next pack on day 29, even if you're still bleeding."
        case .progestinOnly:
            return "28 hormone pills, no breaks, no placebo. Timing matters most with this one: take it within the same 3‑hour window every day."
        case .progestinOnly24:
            return "24 drospirenone pills, then 4 white reminder pills. Slynd gives you a 24‑hour window instead of 3."
        case .extended91:
            return "84 hormone pills, then 7 placebo pills. You get one period every three months."
        }
    }

    var symbol: String {
        switch self {
        case .combined28: return "calendar"
        case .combined24: return "calendar.badge.checkmark"
        case .combined21: return "calendar.badge.minus"
        case .progestinOnly: return "clock.badge.exclamationmark"
        case .progestinOnly24: return "clock.arrow.circlepath"
        case .extended91: return "calendar.badge.clock"
        }
    }

    var packLength: Int { self == .extended91 ? 91 : 28 }

    var activeDays: Int {
        switch self {
        case .combined28, .combined21: return 21
        case .combined24, .progestinOnly24: return 24
        case .progestinOnly: return 28
        case .extended91: return 84
        }
    }

    /// Days at the end of the pack that are not hormone pills (placebo pills, or the break for a 21-day pack).
    var placeboDays: Int { packLength - activeDays }

    var isProgestinOnly: Bool { self == .progestinOnly || self == .progestinOnly24 }

    /// True when the pack physically contains reminder pills to take (not a pill-free break).
    var hasPlaceboPills: Bool { self != .combined21 && placeboDays > 0 }

    /// How late a pill can be before it counts as missed (mini pills are strict).
    var windowHours: Int { self == .progestinOnly ? 3 : 24 }

    enum DayKind: Equatable { case active, placebo, breakDay }

    func kind(ofDay index: Int) -> DayKind {
        if index < activeDays { return .active }
        return self == .combined21 ? .breakDay : .placebo
    }

    /// Brands sold as 24 active + 4 inert.
    static let twentyFourBrands = ["yaz", "beyaz", "gianvi", "loryna", "nikki", "vestura", "jasmiel", "lo loestrin", "lo-loestrin", "loestrin 24",
                                   "minastrin", "taytulla", "generess", "kaitlib", "layolis", "mibelas", "larin 24", "junel fe 24",
                                   "microgestin 24", "blisovi 24", "hailey 24", "tarina 24", "charlotte 24", "merzee"]
    /// Brands sold as 84 active + 7 inert.
    static let extendedBrands = ["seasonique", "seasonale", "jolessa", "quartette", "camrese", "amethia", "introvale", "setlakin",
                                 "ashlyna", "daysee", "simpesse", "quasense", "rivelsa", "fayosim", "jaimiess", "iclevia"]

    /// Best guess from the brand on the pack. Combination pills default to 21 + 7 unless the brand is a known 24 + 4 or 91-day;
    /// mini pills are all-active unless it's Slynd.
    static func defaultType(brand: String, catalogId: String) -> PillType {
        let b = brand.lowercased()
        if catalogId == "progestin_only_pill" {
            return b.contains("slynd") ? .progestinOnly24 : .progestinOnly
        }
        if extendedBrands.contains(where: { b.contains($0) }) { return .extended91 }
        if twentyFourBrands.contains(where: { b.contains($0) }) { return .combined24 }
        return .combined28
    }

    /// True when the brand alone told us the pack type (so setup can say so).
    static func brandIsRecognised(_ brand: String, catalogId: String) -> Bool {
        defaultType(brand: brand, catalogId: catalogId) != (catalogId == "progestin_only_pill" ? .progestinOnly : .combined28)
    }
}

// MARK: - Store

@Observable
final class PipStore {
    static let calendar = Calendar.current

    private static let profileKey = "pip.profile"
    private static let medsKey = "pip.medications"
    private static let logKey = "pip.doseLog"
    private static let onboardedKey = "pip.onboarded"

    private static let keyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// How long after the scheduled time a dose is still "due" before it reads as overdue.
    static let graceHours: Double = 6

    var profile: Profile {
        didSet {
            guard profile != oldValue else { return }
            persist()
            Analytics.shared.isEnabled = profile.analyticsEnabled
            NotificationManager.shared.reschedule()
            if profile.shareProfileForResearch { Sync.profileUpserted(profile) }
        }
    }

    private(set) var medications: [UserMedication] {
        didSet { persist() }
    }

    private(set) var doseLog: [String: DoseRecord] {
        didSet { persist() }
    }

    var hasOnboarded: Bool {
        didSet { persist() }
    }

    private(set) var today: Date = PipStore.calendar.startOfDay(for: Date())
    var notificationStatus: UNAuthorizationStatus = .notDetermined

    init() {
        let d = UserDefaults.standard
        let dec = JSONDecoder()
        profile = (d.data(forKey: Self.profileKey)).flatMap { try? dec.decode(Profile.self, from: $0) } ?? Profile()
        medications = (d.data(forKey: Self.medsKey)).flatMap { try? dec.decode([UserMedication].self, from: $0) } ?? []
        doseLog = (d.data(forKey: Self.logKey)).flatMap { try? dec.decode([String: DoseRecord].self, from: $0) } ?? [:]
        hasOnboarded = d.bool(forKey: Self.onboardedKey)
        Analytics.shared.isEnabled = profile.analyticsEnabled
        migrateIntervalDosing()
    }

    /// 1.0 had no weekly schedules, so weekly injections (Ozempic, prescription vitamin D, Depo-Provera) were saved as
    /// every-day medications and reminded daily. Anything whose dose or catalog entry says weekly becomes weekly,
    /// anchored on the day it was added.
    private func migrateIntervalDosing() {
        var changed: [(String, Int)] = []
        medications = medications.map { m in
            guard !m.isPack, m.intervalDays == nil, m.asNeeded == nil else { return m }
            let dose = m.dose.lowercased(), name = m.displayName.lowercased()
            var n: Int?
            if dose.contains("every 13 weeks") || dose.contains("every 12 weeks") { n = 91 }
            else if dose.contains("weekly") || dose.contains("once a week") || dose.contains("a week") { n = 7 }
            else if Catalog.shared.template(id: m.catalogId)?.scheduleType == .weekly, !name.contains("rybelsus") { n = 7 }
            guard let n else { return m }
            var x = m
            x.intervalDays = n
            x.times = [m.primaryTime]
            changed.append((m.catalogId, n))
            return x
        }
        guard !changed.isEmpty else { return }
        persist()
        for (id, n) in changed { Analytics.shared.track("schedule_migrated", ["catalog_id": id, "interval_days": n]) }
    }

    private func persist() {
        let d = UserDefaults.standard
        let enc = JSONEncoder()
        if let x = try? enc.encode(profile) { d.set(x, forKey: Self.profileKey) }
        if let x = try? enc.encode(medications) { d.set(x, forKey: Self.medsKey) }
        if let x = try? enc.encode(doseLog) { d.set(x, forKey: Self.logKey) }
        d.set(hasOnboarded, forKey: Self.onboardedKey)
    }

    // MARK: Keys & time

    static func key(for date: Date) -> String { keyFormatter.string(from: date) }

    static func time(hour: Int, minute: Int) -> Date {
        var c = calendar.dateComponents([.year, .month, .day], from: Date())
        c.hour = hour; c.minute = minute
        return calendar.date(from: c) ?? Date()
    }

    func refreshToday() {
        let now = Self.calendar.startOfDay(for: Date())
        if now != today { today = now }
    }

    // MARK: Medications

    var activeMedications: [UserMedication] {
        medications.filter(\.isActive).sorted { $0.createdAt < $1.createdAt }
    }

    func medication(id: UUID) -> UserMedication? {
        medications.first { $0.id == id }
    }

    func template(for med: UserMedication) -> MedicationTemplate? {
        Catalog.shared.template(id: med.catalogId)
    }

    func add(_ med: UserMedication) {
        medications.append(med)
        NotificationManager.shared.reschedule()
        Sync.medicationUpserted(med, isNew: true)
    }

    func update(_ med: UserMedication) {
        guard let i = medications.firstIndex(where: { $0.id == med.id }) else { return }
        medications[i] = med
        NotificationManager.shared.reschedule()
        Sync.medicationUpserted(med, isNew: false)
    }

    func remove(id: UUID) {
        guard let med = medication(id: id) else { return }
        medications.removeAll { $0.id == id }
        doseLog = doseLog.filter { !$0.key.hasPrefix(id.uuidString) }
        NotificationManager.shared.reschedule()
        Sync.medicationRemoved(med)
    }

    // MARK: Slots

    func slots(for med: UserMedication, on date: Date) -> [DoseSlot] {
        let day = Self.calendar.startOfDay(for: date)
        guard day >= Self.calendar.startOfDay(for: med.startDate) else { return [] }
        if let end = med.endDate, day > Self.calendar.startOfDay(for: end) { return [] }
        if med.isAsNeeded { return [] }
        if med.isPack, packDayKind(for: med, on: day) == .breakDay { return [] }
        if med.isIntervalDosing, daysSincePackStart(med, day) % med.repeatDays != 0 { return [] }
        return med.times.sorted().map { DoseSlot(medicationId: med.id, day: day, time: $0) }
    }

    var scheduledMedications: [UserMedication] { activeMedications.filter { !$0.isAsNeeded } }
    var asNeededMedications: [UserMedication] { activeMedications.filter(\.isAsNeeded) }

    /// The next dose that still needs taking: today's if it isn't logged yet, otherwise the next scheduled one.
    func nextSlot(for med: UserMedication, now: Date = Date()) -> DoseSlot? {
        guard !med.isAsNeeded else { return nil }
        let startDay = Self.calendar.startOfDay(for: now)
        for offset in 0...(med.repeatDays * 2 + 2) {
            guard let day = Self.calendar.date(byAdding: .day, value: offset, to: startDay) else { return nil }
            if let end = med.endDate, day > Self.calendar.startOfDay(for: end) { return nil }
            if let s = slots(for: med, on: day).first(where: { !state(of: $0, now: now).isLogged }) { return s }
        }
        return nil
    }

    /// Scheduled doses strictly in the future, soonest first (used for notifications).
    func futureSlots(for med: UserMedication, withinDays: Int, limit: Int, now: Date = Date()) -> [DoseSlot] {
        var out: [DoseSlot] = []
        for offset in 0..<withinDays {
            guard let day = Self.calendar.date(byAdding: .day, value: offset, to: today) else { break }
            for s in slots(for: med, on: day) where s.scheduledDate > now {
                out.append(s)
                if out.count >= limit { return out }
            }
        }
        return out
    }

    // MARK: As-needed doses

    struct AsNeededDose: Identifiable, Equatable {
        let id: String      // doseLog key
        let at: Date
    }

    enum AsNeededCheck: Equatable {
        case ok
        case tooSoon(nextOK: Date)
        case atLimit(count: Int, max: Int, nextOK: Date)
        /// Another dose would push acetaminophen from every product past the daily ceiling.
        case acetaminophen(totalAfter: Int, products: [String])

        var isAcetaminophen: Bool { if case .acetaminophen = self { return true }; return false }
    }

    /// Conservative ceiling used across products (most labels say 3,000 to 4,000 mg a day).
    static let acetaminophenCeilingMg = 3000.0

    /// Milligrams of acetaminophen in one logged dose of this medication, or nil if it has none.
    func acetaminophenPerDose(_ med: UserMedication) -> Double? {
        guard let t = template(for: med), t.genericName.lowercased().contains("acetaminophen") else { return nil }
        let dose = med.dose.lowercased()
        func number(_ pattern: String) -> Double? {
            guard let r = dose.range(of: pattern, options: .regularExpression) else { return nil }
            let digits = dose[r].filter { $0.isNumber || $0 == "." }
            return Double(digits)
        }
        if t.id == "acetaminophen" { return number(#"[0-9][0-9,.]*\s*mg"#) }
        return number(#"/\s*[0-9][0-9.]*\s*mg"#)   // "10 mg/325 mg" -> 325
    }

    /// Acetaminophen from every medication logged in the 24 hours before `now`.
    func acetaminophenLast24Hours(now: Date = Date()) -> (mg: Double, products: [String]) {
        let since = now.addingTimeInterval(-24 * 3600)
        var total = 0.0, names: [String] = []
        for med in medications {
            guard let per = acetaminophenPerDose(med) else { continue }
            let prefix = med.id.uuidString + "|"
            let count = doseLog.filter { $0.key.hasPrefix(prefix) && $0.value.status == .taken && $0.value.at > since && $0.value.at <= now }.count
            if count > 0 { total += per * Double(count); names.append(med.displayName) }
        }
        return (total, names)
    }

    /// Every logged dose of an as-needed medication, oldest first.
    func asNeededDoses(for med: UserMedication, since: Date? = nil) -> [AsNeededDose] {
        let prefix = med.id.uuidString + "|"
        return doseLog.compactMap { key, r -> AsNeededDose? in
            guard key.hasPrefix(prefix), r.status == .taken else { return nil }
            if let since, r.at < since { return nil }
            return AsNeededDose(id: key, at: r.at)
        }
        .sorted { $0.at < $1.at }
    }

    func dosesInLast24Hours(for med: UserMedication, now: Date = Date()) -> [AsNeededDose] {
        asNeededDoses(for: med, since: now.addingTimeInterval(-24 * 3600)).filter { $0.at <= now }
    }

    /// Whether another dose right now is inside the limits the person set from their label.
    func asNeededCheck(for med: UserMedication, now: Date = Date()) -> AsNeededCheck {
        let recent = dosesInLast24Hours(for: med, now: now)
        var gapOK: Date?
        if let h = med.minHoursBetween, h > 0, let last = recent.last ?? asNeededDoses(for: med).last {
            let next = last.at.addingTimeInterval(h * 3600)
            if next > now { gapOK = next }
        }
        if let max = med.maxDosesPerDay, max > 0, recent.count >= max {
            // The window frees up when enough old doses age out of the last 24 hours.
            let freeing = recent[recent.count - max].at.addingTimeInterval(24 * 3600)
            return .atLimit(count: recent.count, max: max, nextOK: Swift.max(freeing, gapOK ?? freeing))
        }
        if let per = acetaminophenPerDose(med) {
            let so_far = acetaminophenLast24Hours(now: now)
            if so_far.mg + per > Self.acetaminophenCeilingMg {
                var products = so_far.products
                if !products.contains(med.displayName) { products.append(med.displayName) }
                return .acetaminophen(totalAfter: Int(so_far.mg + per), products: products)
            }
        }
        if let gapOK { return .tooSoon(nextOK: gapOK) }
        return .ok
    }

    @discardableResult
    func logAsNeeded(_ med: UserMedication, at date: Date = Date()) -> AsNeededDose {
        let day = Self.calendar.startOfDay(for: date)
        var total = TimeOfDay(date).hour * 60 + TimeOfDay(date).minute
        var slot = DoseSlot(medicationId: med.id, day: day, time: TimeOfDay(date))
        var tries = 0
        while doseLog[slot.id] != nil && tries < 1440 {   // two doses in the same minute: nudge the key, keep the real time
            total = (total + 1) % 1440; tries += 1
            slot = DoseSlot(medicationId: med.id, day: day, time: TimeOfDay(hour: total / 60, minute: total % 60))
        }
        let previous = asNeededDoses(for: med).last
        doseLog[slot.id] = DoseRecord(status: .taken, at: date)
        Sync.asNeededLogged(med: med, at: date, previous: previous?.at, store: self)
        return AsNeededDose(id: slot.id, at: date)
    }

    func undoAsNeeded(_ dose: AsNeededDose, med: UserMedication) {
        doseLog.removeValue(forKey: dose.id)
        Analytics.shared.track("dose_unlogged", ["medication": med.id.uuidString, "as_needed": true])
    }

    func slots(on date: Date) -> [DoseSlot] {
        activeMedications.flatMap { slots(for: $0, on: date) }
            .sorted { ($0.time, $0.medicationId.uuidString) < ($1.time, $1.medicationId.uuidString) }
    }

    var todaySlots: [DoseSlot] { slots(on: today) }

    func record(for slot: DoseSlot) -> DoseRecord? { doseLog[slot.id] }

    func state(of slot: DoseSlot, now: Date = Date()) -> SlotState {
        if let r = doseLog[slot.id] {
            switch r.status {
            case .taken: return .taken(r.at)
            case .missed: return .missed(r.reason)
            case .skipped: return .skipped(r.reason)
            }
        }
        let scheduled = slot.scheduledDate
        let dayIsToday = Self.calendar.isDate(slot.day, inSameDayAs: now)
        if !dayIsToday {
            return slot.day < Self.calendar.startOfDay(for: now) ? .overdue : .future
        }
        if now < scheduled { return .upcoming }
        if now.timeIntervalSince(scheduled) <= graceHours(for: slot) * 3600 { return .due }
        // A medication added today shouldn't open with "Overdue" for a time that passed before it existed.
        if let med = medication(id: slot.medicationId), Self.calendar.isDate(med.createdAt, inSameDayAs: slot.day), med.createdAt > scheduled {
            return .due
        }
        return .overdue
    }

    /// Mini pills (norethindrone) lose protection after 3 hours, so they turn overdue sooner.
    func graceHours(for slot: DoseSlot) -> Double {
        guard let med = medication(id: slot.medicationId), let type = med.packType else { return Self.graceHours }
        return min(Self.graceHours, Double(type.windowHours))
    }

    func isControlled(_ med: UserMedication) -> Bool { template(for: med)?.controlledSchedule != nil }

    func log(_ slot: DoseSlot, _ status: DoseStatus, at date: Date = Date(), reason: MissReason? = nil) {
        doseLog[slot.id] = DoseRecord(status: status, at: date, reason: reason)
        NotificationManager.shared.reschedule()
        if let med = medication(id: slot.medicationId) {
            Sync.doseLogged(slot: slot, status: status, at: date, reason: reason, med: med, store: self)
        }
    }

    func clear(_ slot: DoseSlot) {
        doseLog.removeValue(forKey: slot.id)
        NotificationManager.shared.reschedule()
        Analytics.shared.track("dose_unlogged", ["medication": slot.medicationId.uuidString])
    }

    /// Convenience for the common case of a once-a-day med.
    func primarySlot(for med: UserMedication, on date: Date? = nil) -> DoseSlot? {
        slots(for: med, on: date ?? today).first
    }

    var todayProgress: (done: Int, total: Int) {
        let s = todaySlots
        return (s.filter { state(of: $0).isTaken }.count, s.count)
    }

    // MARK: Pack helpers (birth control)

    private func daysSincePackStart(_ med: UserMedication, _ date: Date) -> Int {
        let start = Self.calendar.startOfDay(for: med.startDate)
        let day = Self.calendar.startOfDay(for: date)
        return Self.calendar.dateComponents([.day], from: start, to: day).day ?? 0
    }

    func packDayIndex(for med: UserMedication, on date: Date) -> Int? {
        guard let type = med.packType else { return nil }
        let days = daysSincePackStart(med, date)
        guard days >= 0 else { return nil }
        return days % type.packLength
    }

    func packNumber(for med: UserMedication, on date: Date) -> Int {
        guard let type = med.packType else { return 1 }
        let days = daysSincePackStart(med, date)
        return days < 0 ? 1 : days / type.packLength + 1
    }

    func currentPackStart(for med: UserMedication) -> Date {
        guard let type = med.packType else { return med.startDate }
        let offset = max(0, daysSincePackStart(med, today)) / type.packLength * type.packLength
        let start = Self.calendar.startOfDay(for: med.startDate)
        return Self.calendar.date(byAdding: .day, value: offset, to: start) ?? start
    }

    func date(forPackDay index: Int, med: UserMedication) -> Date {
        let s = currentPackStart(for: med)
        return Self.calendar.date(byAdding: .day, value: index, to: s) ?? s
    }

    func packDayKind(for med: UserMedication, on date: Date) -> PillType.DayKind {
        guard let type = med.packType, let i = packDayIndex(for: med, on: date) else { return .active }
        return type.kind(ofDay: i)
    }

    func todayPackDay(for med: UserMedication) -> Int { packDayIndex(for: med, on: today) ?? 0 }

    func startNewPack(for med: UserMedication, on date: Date = Date()) {
        var m = med
        m.startDate = Self.calendar.startOfDay(for: date)
        update(m)
        Analytics.shared.track("pack_started", ["medication": med.catalogId, "pack_type": med.packType?.rawValue ?? ""])
    }

    // MARK: Stats

    /// Consecutive days (ending today, or yesterday if today isn't done) on which every slot for this med was taken.
    func streak(for med: UserMedication) -> Int {
        guard !med.isAsNeeded else { return 0 }
        var count = 0
        var cursor = today
        let todaySlots = slots(for: med, on: cursor)
        let todayDone = !todaySlots.isEmpty && todaySlots.allSatisfy { state(of: $0).isTaken }
        if !todayDone {
            guard let y = Self.calendar.date(byAdding: .day, value: -1, to: cursor) else { return 0 }
            cursor = y
        }
        while count < 3650 {
            if cursor < Self.calendar.startOfDay(for: med.startDate) { return count }
            let s = slots(for: med, on: cursor)
            if s.isEmpty {
                // break day: neutral
            } else if s.allSatisfy({ state(of: $0).isTaken }) {
                count += 1
            } else {
                return count
            }
            guard let p = Self.calendar.date(byAdding: .day, value: -1, to: cursor) else { return count }
            cursor = p
        }
        return count
    }

    /// Fraction of slots in the last `days` days that were taken. Today counts as soon as it has been logged, so the stat agrees with the grid.
    func adherence(for med: UserMedication, days: Int = 30) -> Double? {
        var taken = 0, total = 0
        for offset in 0..<days {
            guard let day = Self.calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            if day < Self.calendar.startOfDay(for: med.startDate) { break }
            for s in slots(for: med, on: day) {
                let st = state(of: s)
                if offset == 0 && !st.isLogged { continue }
                total += 1
                if st.isTaken { taken += 1 }
            }
        }
        return total == 0 ? nil : Double(taken) / Double(total)
    }

    func missedCount(for med: UserMedication, days: Int = 30) -> Int {
        var n = 0
        for offset in 0..<days {
            guard let day = Self.calendar.date(byAdding: .day, value: -offset, to: today) else { continue }
            if day < Self.calendar.startOfDay(for: med.startDate) { break }
            for s in slots(for: med, on: day) {
                switch state(of: s) {
                case .missed, .skipped: n += 1
                case .overdue: if offset > 0 { n += 1 }
                default: break
                }
            }
        }
        return n
    }

    /// Days in a row, ending on `day` (default today), on which this medication was missed: logged as missed or skipped,
    /// or a past day that was never logged. Today only counts once it has been logged. Stops at `since`, at a break day, or at the start date.
    func consecutiveMisses(for med: UserMedication, endingOn day: Date? = nil, since: Date? = nil) -> Int {
        var cursor = Self.calendar.startOfDay(for: day ?? today)
        let floor = Self.calendar.startOfDay(for: since ?? med.startDate)
        var n = 0
        while n < 366 {
            if cursor < floor || cursor < Self.calendar.startOfDay(for: med.startDate) { break }
            let s = slots(for: med, on: cursor)
            if s.isEmpty { break }
            let missed = s.allSatisfy { slot in
                switch state(of: slot) {
                case .missed, .skipped: return true
                case .overdue: return cursor < today
                default: return false
                }
            }
            if !missed { break }
            n += 1
            guard let p = Self.calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = p
        }
        return n
    }

    // MARK: Missed-dose advice

    /// The medication's own rule for a run of `run` missed days, with the pack's real hormone-week boundary
    /// substituted for the catalog's generic "last week" sentence. Returns nil when the catalog has no rules.
    func missedAdvice(for med: UserMedication, run: Int) -> String? {
        guard let rules = template(for: med)?.education?.missedDose, let first = rules.first else { return nil }
        guard run >= 2, rules.count > 1 else { return first.detail }
        // Only birth control packs have a fixed "missed two or more" slot. Everything else must say so in the rule title,
        // or a regimen-specific rule (a flare dose, a different formulation) would be shown as the catch-up plan.
        guard med.isPack || Self.multipleMissedRule(in: rules) != nil else { return nil }
        var text = med.isPack ? rules[1].detail : (Self.multipleMissedRule(in: rules)?.detail ?? first.detail)
        if let type = med.packType, !type.isProgestinOnly {
            // Drop the generic sentence; say what applies to this pack today.
            if let r = text.range(of: " If it happened in the last week") { text = String(text[..<r.lowerBound]) }
            let lastWeekStart = type.activeDays - 6
            let today = todayPackDay(for: med) + 1
            let tail = type == .combined21 ? "skip the 7‑day break and start a new pack the day after pill \(type.activeDays)"
                                           : "skip the \(type.placeboDays) placebo pills and start a new pack"
            if today >= lastWeekStart && today <= type.activeDays {
                text += " You're in the last hormone week (days \(lastWeekStart)–\(type.activeDays)), so \(tail)."
            } else if today > type.activeDays {
                text += " You're past the hormone pills, so \(tail) now."
            } else {
                text += " Days \(lastWeekStart)–\(type.activeDays) are this pack's last hormone week; a run of misses there means \(tail)."
            }
        }
        return text
    }

    static func multipleMissedRule(in rules: [Rule]) -> Rule? {
        let pattern = #"(two or more|2 or more|several|more than one|a few days|in a row|back to back|days in a row|missed (\d+|two|a few) days|missed days)"#
        let about = #"(miss|ran out|skipp|stopped)"#
        return rules.first {
            $0.title.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
                && $0.title.range(of: about, options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    // MARK: Reset

    func resetAll() {
        Analytics.shared.track("reset_everything", ["medications": medications.count, "doses_logged": doseLog.count])
        doseLog = [:]
        medications = []
        profile = Profile()
        hasOnboarded = false
    }
}
