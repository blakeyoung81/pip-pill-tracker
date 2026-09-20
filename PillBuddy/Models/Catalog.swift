import Foundation

// MARK: - Catalog entry (bundled JSON: Catalog/medications.json)

enum ScheduleType: String, Codable, Hashable {
    case daily      // N times a day at fixed times
    case pack       // blister pack with active / placebo / break days (birth control)
    case weekly     // once every 7 days, same weekday (tirzepatide, methotrexate)
    case interval   // once every `intervalDays` days (Depo-Provera: 91)
    case asNeeded   // no schedule and no reminders; each dose is logged when taken

    /// How the choice reads in setup.
    var choiceLabel: String {
        switch self {
        case .daily: return "Every day"
        case .weekly: return "Once a week"
        case .interval: return "Every few weeks"
        case .asNeeded: return "Only when needed"
        case .pack: return "Pill pack"
        }
    }
}

struct QuizQuestion: Codable, Hashable, Identifiable {
    var id: String { question }
    let question: String
    let options: [String]
    let answerIndex: Int
    let explanation: String
}

struct Rule: Codable, Hashable, Identifiable {
    var id: String { title }
    let title: String
    let detail: String
    let symbol: String      // SF Symbol
}

struct Fact: Codable, Hashable, Identifiable {
    var id: String { title }
    let title: String
    let detail: String
    let symbol: String
}

struct Education: Codable, Hashable {
    let tagline: String                 // one line under the name
    let whatItIsFor: String             // plain-English purpose
    let howItWorks: [String]            // 2–4 short paragraphs, body-level mechanism
    let howToTake: [String]             // numbered steps
    let missedDose: [Rule]              // what to do
    let commonSideEffects: [String]
    let callDoctorIf: [String]          // red flags
    let doNots: [Rule]
    let facts: [Fact]                   // "worth knowing" cards
    let quiz: [QuizQuestion]
    let animation: String               // key understood by MedicationHero
    let courseNote: String?             // e.g. "Usually 4–6 months, then 1 more month of birth control."
}

struct MedicationTemplate: Codable, Identifiable, Hashable {
    let id: String
    let genericName: String
    let brandNames: [String]
    let drugClass: String
    let color: MedColor
    let symbol: String
    let scheduleType: ScheduleType
    let defaultDose: String
    let doseOptions: [String]
    let defaultTimes: [TimeOfDay]
    let withFood: Bool
    let foodNote: String?
    let typicalDurationDays: Int?       // nil = ongoing
    let postCourseContraceptionDays: Int?
    let searchTerms: [String]
    let featured: Bool
    let education: Education?
    // Optional scheduling metadata (absent in older entries).
    let intervalDays: Int?              // required for .interval
    let allowedSchedules: [ScheduleType]?  // choices offered in setup; nil = only `scheduleType`
    let minHoursBetween: Double?        // as-needed: label minimum gap
    let maxDosesPerDay: Int?            // as-needed: label maximum in 24 hours
    let controlledSchedule: String?     // DEA schedule: II, III, IV, V
    let doseLimits: [String: Int]?      // as-needed: label max doses in 24 h for each dose chip

    var displayName: String { genericName.capitalized }
    var scheduleChoices: [ScheduleType] { allowedSchedules ?? [scheduleType] }

    /// Days between doses for a given schedule choice, nil for every day / as needed / packs.
    func repeatDays(for schedule: ScheduleType) -> Int? {
        switch schedule {
        case .weekly: return 7
        case .interval: return intervalDays ?? 7
        default: return nil
        }
    }
    var allNames: [String] { [genericName] + brandNames + searchTerms }
}

// MARK: - Loader + search

final class Catalog {
    static let shared = Catalog()

    let templates: [MedicationTemplate]
    private let byId: [String: MedicationTemplate]

    private init() {
        var loaded: [MedicationTemplate] = []
        if let url = Bundle.main.url(forResource: "medications", withExtension: "json"),
           let data = try? Data(contentsOf: url) {
            do {
                loaded = try JSONDecoder().decode([MedicationTemplate].self, from: data)
            } catch {
                assertionFailure("medications.json failed to decode: \(error)")
            }
        }
        templates = loaded
        byId = Dictionary(uniqueKeysWithValues: loaded.map { ($0.id, $0) })
    }

    func template(id: String) -> MedicationTemplate? { byId[id] }

    var featured: [MedicationTemplate] { templates.filter(\.featured) }

    /// Simple, forgiving search: exact beats prefix beats substring beats near-miss.
    func search(_ raw: String, limit: Int = 12) -> [MedicationTemplate] {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty {
            let rest = templates.filter { !$0.featured }
            let fill = max(0, limit - featured.count)
            return featured + Array(rest.prefix(fill))
        }
        var scored: [(MedicationTemplate, Int)] = []
        for t in templates {
            let sc = score(t, query: q)
            if sc > 0 { scored.append((t, sc)) }
        }
        // When something starts with the query, hide the mid-word and fuzzy matches ("spr" should not surface "asprin").
        if scored.contains(where: { $0.1 >= 80 }) { scored.removeAll { $0.1 < 70 } }
        // Ties: a hit in the generic or brand name beats one that only matched an extra search term
        // ("methotrexate" should list methotrexate before folic acid, which mentions it).
        func nameHit(_ t: MedicationTemplate) -> Int {
            if t.genericName.lowercased().contains(q) { return 2 }
            return t.brandNames.contains { $0.lowercased().contains(q) } ? 1 : 0
        }
        scored.sort { a, b in
            if a.1 != b.1 { return a.1 > b.1 }
            let na = nameHit(a.0), nb = nameHit(b.0)
            if na != nb { return na > nb }
            return a.0.genericName < b.0.genericName
        }
        return Array(scored.prefix(limit).map { $0.0 })
    }

    private func score(_ t: MedicationTemplate, query q: String) -> Int {
        var best = 0
        for raw in t.allNames {
            let name = raw.lowercased()
            var s = 0
            if name == q { s = 100 }
            else if name.hasPrefix(q) { s = 80 }
            else if name.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(q) }) { s = 70 }
            else if name.contains(q) { s = 50 }
            else if q.count >= 4 && name.commonPrefixLength(with: q) >= 4 { s = 40 }
            else if q.count >= 7 && editDistance(name, q) <= 2 { s = 30 }
            else if q.count >= 5 && editDistance(name, q) <= 1 { s = 30 }
            if s > best { best = s }
        }
        if t.featured && best > 0 { best += 5 }
        return best
    }

    private func editDistance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        if abs(a.count - b.count) > 2 { return 99 }
        var prev = Array(0...b.count)
        for i in 1...max(a.count, 1) where i <= a.count {
            var cur = [i] + Array(repeating: 0, count: b.count)
            for j in 1...max(b.count, 1) where j <= b.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[b.count]
    }
}

private extension String {
    func commonPrefixLength(with other: String) -> Int {
        zip(self, other).prefix { $0 == $1 }.count
    }
}
