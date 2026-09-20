import Foundation

/// Debug-only launch arguments so screens and states can be opened deterministically
/// (used by the screenshot gauntlet). Compiled out of Release.
///
///   -screen welcome|profile|addmeds|reminders|consent|done|today|meds|med:<catalogId>|settings
///   -seed   fresh|typical|accutane|missed|allmeds|streak|pop|slynd|showcase|schedules
enum DebugLaunch {
    #if DEBUG
    static let screen: String? = value(for: "-screen")
    static let seed: String? = value(for: "-seed")
    #else
    static let screen: String? = nil
    static let seed: String? = nil
    #endif

    static var onboardingPage: Int? {
        guard let screen else { return nil }
        switch screen {
        case "welcome": return 0
        case "profile": return 1
        case "addmeds": return 2
        case "reminders": return 3
        case "consent": return 4
        case "done": return 5
        default: return nil
        }
    }

    static var tab: MainTab? {
        guard let screen else { return nil }
        if screen.hasPrefix("med:") { return .meds }
        return MainTab(rawValue: screen)
    }

    static var openMedicationCatalogId: String? {
        guard let screen, screen.hasPrefix("med:") else { return nil }
        return String(screen.dropFirst(4))
    }

    private static func value(for flag: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static func applySeed(to store: PipStore) {
        guard let seed else { return }
        let cal = PipStore.calendar
        let today = cal.startOfDay(for: Date())
        func daysAgo(_ n: Int) -> Date { cal.date(byAdding: .day, value: -n, to: today) ?? today }
        func at(_ d: Date, _ t: TimeOfDay, jitter: Int = 0) -> Date { t.date(on: d).addingTimeInterval(TimeInterval(jitter * 60)) }

        store.resetAll()
        var profile = Profile()
        profile.birthYear = 2003
        profile.sexAtBirth = .female
        store.profile = profile

        /// `start` is days ago (negative = in the future, for weekly/interval anchors). `created` defaults to `start`.
        func med(_ id: String, name: String? = nil, dose: String? = nil, start: Int, end: Int? = nil,
                 times: [TimeOfDay]? = nil, pack: PillType? = nil, created: Int? = nil) -> UserMedication {
            let t = Catalog.shared.template(id: id)
            var m = UserMedication(
                catalogId: id,
                displayName: name ?? t?.displayName ?? id,
                dose: dose ?? t?.defaultDose ?? "1 tablet",
                times: times ?? t?.defaultTimes ?? [TimeOfDay(hour: 8, minute: 0)],
                withFood: t?.withFood ?? false,
                startDate: daysAgo(start),
                endDate: end.map { cal.date(byAdding: .day, value: $0, to: today) ?? today },
                packType: pack ?? (t?.scheduleType == .pack ? PillType.defaultType(brand: name ?? "", catalogId: id) : nil),
                color: t?.color ?? .gray,
                reason: "",
                createdAt: daysAgo(max(0, created ?? start))
            )
            switch t?.scheduleType {
            case .weekly?, .interval?:
                m.intervalDays = t?.repeatDays(for: t!.scheduleType)
                m.times = [m.primaryTime]
            case .asNeeded?:
                m.asNeeded = true
                m.minHoursBetween = t?.minHoursBetween
                m.maxDosesPerDay = t?.doseLimits?[m.dose] ?? t?.maxDosesPerDay
                m.remindersEnabled = false
                m.nudges = false
            default:
                break
            }
            return m
        }

        /// Log every slot from `from` days ago to yesterday as taken, except the days listed.
        func fill(_ m: UserMedication, from: Int, skipping missed: Set<Int> = [], late: [Int: Int] = [:]) {
            for d in stride(from: from, through: 1, by: -1) where !missed.contains(d) {
                for s in store.slots(for: m, on: daysAgo(d)) {
                    store.log(s, .taken, at: at(daysAgo(d), s.time, jitter: late[d] ?? Int.random(in: -3...12)))
                }
            }
            for d in missed {
                for s in store.slots(for: m, on: daysAgo(d)) { store.log(s, .missed, at: at(daysAgo(d), s.time, jitter: 300), reason: .forgot) }
            }
        }

        switch seed {
        case "fresh":
            break
        case "typical":
            let oc = med("combined_oral_contraceptive", name: "Sprintec", start: 11)
            let iso = med("isotretinoin", name: "Accutane", dose: "40 mg", start: 40, end: 110)
            store.add(oc); store.add(iso)
            fill(oc, from: 11, skipping: [4, 7])
            fill(iso, from: 40, skipping: [9, 22])
        case "accutane":
            let oc = med("combined_oral_contraceptive", name: "Sprintec", start: 3)
            let iso = med("isotretinoin", name: "Accutane", dose: "40 mg", start: 3, end: 147)
            store.add(oc); store.add(iso)
            fill(oc, from: 3); fill(iso, from: 3)
        case "missed":
            let oc = med("combined_oral_contraceptive", name: "Sprintec", start: 20)
            store.add(oc)
            fill(oc, from: 20, skipping: [1, 2, 6, 13])
            if let s = store.slots(for: oc, on: today).first { store.log(s, .missed, reason: .forgot) }
        case "pop":
            let pop = med("progestin_only_pill", name: "Errin", start: 19, pack: .progestinOnly)
            store.add(pop)
            fill(pop, from: 19, skipping: [5])
        case "slynd":
            let pop = med("progestin_only_pill", name: "Slynd", start: 19)
            store.add(pop)
            fill(pop, from: 19)
        case "allmeds":
            let a = med("atorvastatin", name: "Lipitor", dose: "20 mg", start: 60)
            let l = med("lisinopril", name: "Lisinopril", dose: "10 mg", start: 60)
            let m = med("metformin", name: "Metformin", dose: "500 mg", start: 60)
            let oc = med("combined_oral_contraceptive", name: "Yaz", start: 15)
            let iso = med("isotretinoin", name: "Absorica", dose: "30 mg", start: 15, end: 135)
            for x in [a, l, m, oc, iso] { store.add(x) }
            fill(a, from: 60, skipping: [3, 17, 33]); fill(l, from: 60, skipping: [3]); fill(m, from: 60, skipping: [3, 8, 25, 41])
            fill(oc, from: 15); fill(iso, from: 15, skipping: [2])
        case "showcase":
            // Marketing state: five meds, this morning's doses already logged, evening doses still ahead.
            let a = med("atorvastatin", name: "Lipitor", dose: "20 mg", start: 60)
            let l = med("lisinopril", name: "Lisinopril", dose: "10 mg", start: 60)
            let m = med("metformin", name: "Metformin", dose: "500 mg", start: 60)
            let oc = med("combined_oral_contraceptive", name: "Yaz", start: 15)
            let iso = med("isotretinoin", name: "Accutane", dose: "40 mg", start: 15, end: 135)
            for x in [a, l, m, oc, iso] { store.add(x) }
            fill(a, from: 60); fill(l, from: 60, skipping: [3]); fill(m, from: 60, skipping: [8]); fill(oc, from: 15); fill(iso, from: 15)
            for x in [l, m, oc] {
                if let s = store.slots(for: x, on: today).first(where: { $0.time.hour < 12 }) { store.log(s, .taken, at: at(today, s.time, jitter: 3)) }
            }
        case "schedules":
            // A weekly shot due today, a weekly pill in 3 days, a 13-week shot in 9 days,
            // two as-needed medicines (one taken 2 hours ago, so the next is too soon) and one daily.
            let sert = med("sertraline", name: "Zoloft", start: 30)
            let tirz = med("tirzepatide", name: "Mounjaro", start: 21)
            let mtx = med("methotrexate", name: "Methotrexate", start: -3, created: 10)
            let depo = med("medroxyprogesterone_injection", name: "Depo-Provera", start: -9, created: 10)
            var norco = med("hydrocodone_acetaminophen", name: "Norco", start: 5)
            if norco.minHoursBetween == nil { norco.minHoursBetween = 4 }
            let ibu = med("ibuprofen", name: "Advil", start: 20)
            let tizan = med("tizanidine", name: "Zanaflex", start: 10)
            let tylenol = med("acetaminophen", name: "Tylenol Extra Strength", dose: "1000 mg", start: 10)
            let adderall = med("amphetamine_dextroamphetamine", name: "Adderall", dose: "10 mg", start: 30, times: [TimeOfDay(hour: 7, minute: 30)])
            for x in [sert, adderall, tirz, mtx, depo, norco, ibu, tizan, tylenol] { store.add(x) }
            fill(sert, from: 30); fill(tirz, from: 21); fill(adderall, from: 30)
            let now = Date()
            store.logAsNeeded(norco, at: now.addingTimeInterval(-9 * 3600))
            store.logAsNeeded(norco, at: now.addingTimeInterval(-2 * 3600))
            store.logAsNeeded(ibu, at: now.addingTimeInterval(-26 * 3600))
            // At its daily limit (3 in 24 h, each at least 6 h apart).
            for h in [20.0, 13.0, 6.5] { store.logAsNeeded(tizan, at: now.addingTimeInterval(-h * 3600)) }
            // 2,000 mg of Tylenol plus 650 mg from Norco: one more Tylenol crosses the acetaminophen ceiling.
            for h in [20.0, 12.0] { store.logAsNeeded(tylenol, at: now.addingTimeInterval(-h * 3600)) }
        case "streak":
            let oc = med("combined_oral_contraceptive", name: "Sprintec", start: 27)
            store.add(oc); fill(oc, from: 27)
        default:
            break
        }
        store.hasOnboarded = onboardingPage == nil
    }
}

enum MainTab: String, Hashable {
    case today, meds, settings
}
