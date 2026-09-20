import Foundation
import UserNotifications

final class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    static let doseCategory = "PIP_DOSE"
    static let takeAction = "TAKE"
    static let snoozeAction = "SNOOZE"
    static let missedAction = "MISSED"

    private let center = UNUserNotificationCenter.current()
    private weak var store: PipStore?
    private let horizonDays = 5   // iOS caps pending requests at 64; N meds × slots × days must stay under it

    func configure(store: PipStore) {
        self.store = store
        center.delegate = self
        let take = UNNotificationAction(identifier: Self.takeAction, title: "I took it ✓", options: [])
        let snooze = UNNotificationAction(identifier: Self.snoozeAction, title: "Remind me in 30 min", options: [])
        let missed = UNNotificationAction(identifier: Self.missedAction, title: "I missed it", options: [.destructive])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.doseCategory, actions: [take, snooze, missed], intentIdentifiers: [], options: [])
        ])
        refreshStatus()
    }

    func refreshStatus() {
        center.getNotificationSettings { [weak self] s in
            DispatchQueue.main.async { self?.store?.notificationStatus = s.authorizationStatus }
        }
    }

    @discardableResult
    func requestAuthorization() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        refreshStatus()
        reschedule()
        return granted
    }

    // MARK: Scheduling

    func reschedule() {
        guard let store else { return }
        center.removeAllPendingNotificationRequests()
        let cal = PipStore.calendar
        let style = store.profile.reminderStyle
        var budget = 60
        // As-needed medications never get reminders.
        let meds = store.activeMedications.filter { $0.remindersEnabled && !$0.isAsNeeded }

        func add(_ slot: DoseSlot, _ med: UserMedication) {
            guard budget > 0, store.record(for: slot) == nil else { return }
            let fire = slot.scheduledDate
            schedule(id: "dose|\(slot.id)", title: title(for: med), body: body(for: med, store: store),
                     at: fire, med: med, slot: slot, style: style)
            budget -= 1
            if med.schedule == .interval {
                // Clinic shots: a week's notice to book it, no half-hour nags on the day.
                if med.repeatDays >= 28, budget > 0 {
                    let heads = fire.addingTimeInterval(-7 * 24 * 3600)
                    schedule(id: "heads|\(slot.id)", title: "\(med.displayName) is due in a week",
                             body: "Due \(slot.day.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())). Book it now if you haven't.",
                             at: heads, med: med, slot: slot, style: style)
                    budget -= 1
                }
                return
            }
            // Controlled substances get one gentle check, never "take it now".
            let nudges = store.isControlled(med) ? [(1, 30)] : [(1, 30), (2, 120)]
            if med.nudges {
                for (n, mins) in nudges where budget > 0 {
                    schedule(id: "nudge\(n)|\(slot.id)",
                             title: n == 1 ? "Did you take your \(med.displayName)?" : "Don't skip your \(med.displayName)",
                             body: n == 1 ? "Still waiting on this dose. Tap “I took it” when it's down." : "It only works if it's in you. Take it now, then tap “I took it”.",
                             at: fire.addingTimeInterval(TimeInterval(mins * 60)), med: med, slot: slot, style: style)
                    budget -= 1
                }
            }
        }

        // Weekly and every-few-weeks doses first: there are few of them, they can be far off, and missing one matters.
        for med in meds where med.isIntervalDosing {
            for slot in store.futureSlots(for: med, withinDays: med.repeatDays * 2 + 1, limit: 2) { add(slot, med) }
        }
        for offset in 0..<horizonDays {
            guard let day = cal.date(byAdding: .day, value: offset, to: store.today) else { continue }
            for med in meds where !med.isIntervalDosing {
                for slot in store.slots(for: med, on: day) { add(slot, med) }
            }
        }
    }

    private func title(for med: UserMedication) -> String {
        med.schedule == .interval ? "\(med.displayName) is due today" : "\(med.displayName) time"
    }

    private func body(for med: UserMedication, store: PipStore) -> String {
        var parts = ["Take \(med.isIntervalDosing ? med.shortDose : med.dose)"]
        if med.withFood { parts.append("with food") }
        if med.isPack, let i = store.packDayIndex(for: med, on: store.today) {
            parts.append("· pack day \(i + 1)")
            if store.packDayKind(for: med, on: store.today) == .placebo { parts.append("(placebo, take it anyway)") }
        }
        switch med.schedule {
        case .weekly: return parts.joined(separator: " ") + ". This one is once a week, not every day."
        case .interval: return "\(med.shortDose), \(med.frequencyLabel.lowercased()). If you haven't booked it, call your clinic today."
        default: return parts.joined(separator: " ") + ". Just this one dose."
        }
    }

    private func schedule(id: String, title: String, body: String, at date: Date, med: UserMedication, slot: DoseSlot, style: ReminderStyle) {
        guard date > Date() else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.categoryIdentifier = Self.doseCategory
        content.userInfo = ["slot": slot.id, "med": med.id.uuidString]
        switch style {
        case .bannerAndSound: content.sound = .default; content.interruptionLevel = .timeSensitive
        case .bannerOnly: content.interruptionLevel = .active
        case .quiet: content.interruptionLevel = .passive
        }
        let comps = PipStore.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
    }

    private func snooze(slotId: String, medName: String) {
        let content = UNMutableNotificationContent()
        content.title = "\(medName) — snoozed reminder"
        content.body = "30 minutes are up. Take it now."
        content.sound = .default
        content.categoryIdentifier = Self.doseCategory
        content.userInfo = ["slot": slotId]
        center.add(UNNotificationRequest(identifier: "snooze|\(slotId)", content: content,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: 30 * 60, repeats: false)))
    }

    // MARK: Delegate

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        DispatchQueue.main.async { [weak self] in
            defer { completionHandler() }
            guard let self, let store = self.store,
                  let slotId = info["slot"] as? String,
                  let slot = self.slot(fromId: slotId, store: store) else { return }
            store.refreshToday()
            switch response.actionIdentifier {
            case Self.takeAction:
                store.log(slot, .taken)
                Analytics.shared.track("notification_action", ["action": "take"])
            case Self.missedAction:
                store.log(slot, .missed, reason: .forgot)
                Analytics.shared.track("notification_action", ["action": "missed"])
            case Self.snoozeAction:
                self.snooze(slotId: slotId, medName: store.medication(id: slot.medicationId)?.displayName ?? "Medication")
                Analytics.shared.track("notification_action", ["action": "snooze"])
            default:
                Analytics.shared.track("notification_opened")
            }
        }
    }

    private func slot(fromId id: String, store: PipStore) -> DoseSlot? {
        let parts = id.split(separator: "|").map(String.init)
        guard parts.count == 3, let medId = UUID(uuidString: parts[0]) else { return nil }
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        guard let day = f.date(from: parts[1]) else { return nil }
        let hm = parts[2].split(separator: ":").compactMap { Int($0) }
        guard hm.count == 2 else { return nil }
        return DoseSlot(medicationId: medId, day: PipStore.calendar.startOfDay(for: day), time: TimeOfDay(hour: hm[0], minute: hm[1]))
    }
}
