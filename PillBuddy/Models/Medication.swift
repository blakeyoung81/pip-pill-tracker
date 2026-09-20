import Foundation
import SwiftUI

// MARK: - Small value types

struct TimeOfDay: Codable, Hashable, Comparable {
    var hour: Int
    var minute: Int

    static func < (a: TimeOfDay, b: TimeOfDay) -> Bool {
        (a.hour, a.minute) < (b.hour, b.minute)
    }

    var label: String {
        var c = DateComponents(); c.hour = hour; c.minute = minute
        let d = Calendar.current.date(from: c) ?? Date()
        return d.formatted(date: .omitted, time: .shortened)
    }

    var key: String { String(format: "%02d:%02d", hour, minute) }

    func date(on day: Date, calendar: Calendar = .current) -> Date {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    init(hour: Int, minute: Int) { self.hour = hour; self.minute = minute }
    init(_ date: Date) {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        hour = c.hour ?? 8; minute = c.minute ?? 0
    }
}

enum SexAtBirth: String, Codable, CaseIterable, Identifiable {
    case female, male, intersex, preferNotToSay
    var id: String { rawValue }
    var label: String {
        switch self {
        case .female: return "Female"
        case .male: return "Male"
        case .intersex: return "Intersex"
        case .preferNotToSay: return "Prefer not to say"
        }
    }
}

enum ReminderStyle: String, Codable, CaseIterable, Identifiable {
    case bannerAndSound, bannerOnly, quiet
    var id: String { rawValue }
    var label: String {
        switch self {
        case .bannerAndSound: return "Banner + sound"
        case .bannerOnly: return "Banner only"
        case .quiet: return "Quiet (badge only)"
        }
    }
    var detail: String {
        switch self {
        case .bannerAndSound: return "Shows on your lock screen and makes a sound. Best if you actually want to remember."
        case .bannerOnly: return "Shows on your lock screen, no sound."
        case .quiet: return "No banner. A badge on the app icon and that's it."
        }
    }
}

// MARK: - Profile

/// Pseudonymous. Nothing here can identify a person; it exists so adherence
/// patterns can be looked at by age band, sex and time zone.
struct Profile: Codable, Equatable {
    var birthYear: Int? = nil
    var sexAtBirth: SexAtBirth? = nil
    var timeZone: String = TimeZone.current.identifier
    var reminderStyle: ReminderStyle = .bannerAndSound
    var analyticsEnabled: Bool = false
    var shareProfileForResearch: Bool = false
    var createdAt: Date = Date()

    var age: Int? {
        guard let birthYear else { return nil }
        return Calendar.current.component(.year, from: Date()) - birthYear
    }
}

// MARK: - A medication the user takes

struct UserMedication: Codable, Identifiable, Equatable, Hashable {
    var id: UUID = UUID()
    var catalogId: String
    var displayName: String
    var dose: String
    var times: [TimeOfDay]
    var withFood: Bool
    var startDate: Date
    var endDate: Date? = nil
    var remindersEnabled: Bool = true
    var nudges: Bool = true
    var packType: PillType? = nil          // set only for pack-based pills (birth control)
    var color: MedColor
    var reason: String = ""
    var createdAt: Date = Date()
    // Added in 1.1. Optional so medications saved by 1.0 still decode.
    /// nil = every day. 7 = weekly. Larger = every N days (Depo-Provera is 91). Anchored on `startDate`.
    var intervalDays: Int? = nil
    /// true = no schedule and no reminders; each dose is logged when it's taken.
    var asNeeded: Bool? = nil
    var minHoursBetween: Double? = nil
    var maxDosesPerDay: Int? = nil

    var isPack: Bool { packType != nil }
    var isAsNeeded: Bool { asNeeded == true }
    /// Days between scheduled doses (1 for every day).
    var repeatDays: Int { max(1, intervalDays ?? 1) }
    /// Weekly or every-few-weeks.
    var isIntervalDosing: Bool { !isPack && !isAsNeeded && repeatDays > 1 }

    var schedule: ScheduleType {
        if isPack { return .pack }
        if isAsNeeded { return .asNeeded }
        if repeatDays == 7 { return .weekly }
        if repeatDays > 1 { return .interval }
        return .daily
    }

    /// "Every day", "Twice a day", "Every Monday", "Every 13 weeks", "As needed".
    var frequencyLabel: String {
        switch schedule {
        case .pack: return "Every day"
        case .asNeeded: return "As needed"
        case .weekly: return "Every \(startDate.formatted(.dateTime.weekday(.wide)))"
        case .interval:
            if repeatDays == 7 { return "Every week" }
            return repeatDays % 7 == 0 ? "Every \(repeatDays / 7) weeks" : "Every \(repeatDays) days"
        case .daily:
            switch times.count {
            case 1: return "Every day"
            case 2: return "Twice a day"
            case 3: return "3 times a day"
            default: return "\(times.count) times a day"
            }
        }
    }

    /// "At least 6 h apart · up to 4 in 24 h", or nil when no limits are set.
    var limitsLabel: String? {
        var parts: [String] = []
        if let h = minHoursBetween, h > 0 { parts.append("At least \(Self.hoursText(h)) apart") }
        if let m = maxDosesPerDay, m > 0 { parts.append("up to \(m) in 24 h") }
        guard !parts.isEmpty else { return nil }
        var s = parts.joined(separator: " · ")
        s = s.prefix(1).uppercased() + s.dropFirst()
        return s
    }

    static func hoursText(_ h: Double) -> String {
        if h < 1 { return "\(Int((h * 60).rounded())) min" }
        return h == h.rounded() ? "\(Int(h)) h" : String(format: "%.1f h", h)
    }

    var primaryTime: TimeOfDay { times.sorted().first ?? TimeOfDay(hour: 8, minute: 0) }

    var isActive: Bool {
        guard let endDate else { return true }
        return Calendar.current.startOfDay(for: Date()) <= Calendar.current.startOfDay(for: endDate)
    }

    var daysRemaining: Int? {
        guard let endDate else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: endDate)).day
    }
}

// MARK: - Dose logging

enum DoseStatus: String, Codable {
    case taken, missed, skipped
}

enum MissReason: String, Codable, CaseIterable, Identifiable {
    case forgot, ranOut, sideEffects, feltFine, travelling, other
    var id: String { rawValue }
    var label: String {
        switch self {
        case .forgot: return "Forgot"
        case .ranOut: return "Ran out"
        case .sideEffects: return "Side effects"
        case .feltFine: return "Felt fine, didn't need it"
        case .travelling: return "Travelling / schedule off"
        case .other: return "Something else"
        }
    }
}

struct DoseRecord: Codable, Equatable {
    var status: DoseStatus
    var at: Date
    var reason: MissReason? = nil
}

/// One scheduled dose of one medication on one day.
struct DoseSlot: Identifiable, Hashable {
    let medicationId: UUID
    let day: Date          // start of day
    let time: TimeOfDay

    var id: String { "\(medicationId.uuidString)|\(PipStore.key(for: day))|\(time.key)" }
    var scheduledDate: Date { time.date(on: day) }
}

/// What the UI shows for a slot, combining the log with the clock.
enum SlotState: Equatable {
    case taken(Date)
    case missed(MissReason?)     // explicitly logged by the user
    case skipped(MissReason?)
    case due                     // scheduled time is here (or recently passed) and nothing logged
    case overdue                 // well past the time, nothing logged — counts as missed
    case upcoming                // later today
    case future                  // another day

    var isTaken: Bool { if case .taken = self { return true }; return false }
    var isLogged: Bool {
        switch self { case .taken, .missed, .skipped: return true; default: return false }
    }
}
