import Foundation

/// Everything that leaves the device goes through `Analytics` as an append-only event.
/// Profile and medication *state* are events too; SQL views in Supabase derive the
/// current picture from the latest event per install. That keeps the app on an
/// insert-only key: it can never read, update or delete anything.
enum Sync {
    private static let iso = ISO8601DateFormatter()

    static func profileUpserted(_ p: Profile) {
        var props: [String: Any] = [
            "time_zone": p.timeZone,
            "reminder_style": p.reminderStyle.rawValue,
            "share_profile": p.shareProfileForResearch,
            "created_at": iso.string(from: p.createdAt),
        ]
        if let y = p.birthYear { props["birth_year"] = y }
        if let a = p.age { props["age"] = a }
        if let s = p.sexAtBirth { props["sex_at_birth"] = s.rawValue }
        Analytics.shared.track("profile_upserted", props)
    }

    static func medicationUpserted(_ m: UserMedication, isNew: Bool) {
        Analytics.shared.track(isNew ? "medication_added" : "medication_updated", medProps(m))
    }

    static func medicationRemoved(_ m: UserMedication) {
        Analytics.shared.track("medication_removed", ["medication_id": m.id.uuidString, "catalog_id": m.catalogId])
    }

    static func doseLogged(slot: DoseSlot, status: DoseStatus, at: Date, reason: MissReason?, med: UserMedication, store: PipStore) {
        let scheduled = slot.scheduledDate
        var props: [String: Any] = [
            "medication_id": med.id.uuidString,
            "catalog_id": med.catalogId,
            "status": status.rawValue,
            "scheduled_at": iso.string(from: scheduled),
            "logged_at": iso.string(from: at),
            "minutes_late": Int(at.timeIntervalSince(scheduled) / 60),
            "slot_time": slot.time.key,
            "streak": store.streak(for: med),
        ]
        if let reason { props["reason"] = reason.rawValue }
        if med.isPack, let i = store.packDayIndex(for: med, on: slot.day) {
            props["pack_day"] = i + 1
            props["pack_number"] = store.packNumber(for: med, on: slot.day)
            props["is_placebo"] = store.packDayKind(for: med, on: slot.day) == .placebo
        }
        Analytics.shared.track("dose_logged", screen: "today", props)
    }

    static func asNeededLogged(med: UserMedication, at: Date, previous: Date?, store: PipStore) {
        var props: [String: Any] = [
            "medication_id": med.id.uuidString,
            "catalog_id": med.catalogId,
            "status": DoseStatus.taken.rawValue,
            "logged_at": iso.string(from: at),
            "as_needed": true,
            "doses_last_24h": store.dosesInLast24Hours(for: med, now: at).count + 1,
        ]
        if let previous { props["hours_since_previous"] = (at.timeIntervalSince(previous) / 360).rounded() / 10 }
        if let h = med.minHoursBetween { props["min_hours_between"] = h }
        if let m = med.maxDosesPerDay { props["max_doses_per_day"] = m }
        Analytics.shared.track("dose_logged", screen: "today", props)
    }

    private static func medProps(_ m: UserMedication) -> [String: Any] {
        var p: [String: Any] = [
            "medication_id": m.id.uuidString,
            "catalog_id": m.catalogId,
            "display_name": m.displayName,
            "dose": m.dose,
            "times": m.times.sorted().map(\.key),
            "with_food": m.withFood,
            "start_date": iso.string(from: m.startDate),
            "reminders": m.remindersEnabled,
            "nudges": m.nudges,
            "color": m.color.rawValue,
            "reason": m.reason,
        ]
        if let e = m.endDate { p["end_date"] = iso.string(from: e) }
        if let t = m.packType { p["pack_type"] = t.rawValue }
        p["schedule"] = m.schedule.rawValue
        if m.isIntervalDosing { p["interval_days"] = m.repeatDays }
        if let h = m.minHoursBetween { p["min_hours_between"] = h }
        if let x = m.maxDosesPerDay { p["max_doses_per_day"] = x }
        return p
    }
}
