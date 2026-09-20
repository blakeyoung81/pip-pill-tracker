import Foundation
import UIKit

/// Pseudonymous product analytics for Pill Buddy.
///
/// Design rules, in order of importance:
/// 1. **Opt-out is absolute.** When the user turns analytics off, nothing is sent
///    and the pending queue is thrown away.
/// 2. **No identifiers that follow a person.** `installId` is a random UUID minted
///    on first launch and kept in UserDefaults. It is not the IDFV, not the IDFA,
///    and not derived from anything about the device or the user. Deleting the app
///    destroys it.
/// 3. **Never gets in the way.** Every send is fire-and-forget on a background task.
///    Failures are retried later and then dropped; the app never blocks, never
///    shows an error, and never crashes because analytics had a bad day.
/// 4. **Only the publishable key ships.** It can INSERT into `app_events` (the
///    Medical Apps project's shared event table, same one the esketamine timer
///    uses) and nothing else. Reads use the secret key, which lives on the server side.
final class Analytics: @unchecked Sendable {
    static let shared = Analytics()

    // Medical Apps project, shared `app_events` table (app, install_id, session_id, name, occurred_at, props).
    // The publishable key is insert-only by RLS policy.
    private let baseURL = URL(string: "https://pfiksmvxsnxnxmbkolqr.supabase.co/rest/v1/app_events")!
    private let publishableKey = "sb_publishable_nL3Z9rYQfScDffUZ72zd8g_Uger_Y_x"
    private let appSlug = "pip"

    private let installIdKey = "pillbuddy.analytics.installId"
    private let queueKey = "pillbuddy.analytics.queue"
    private let maxQueued = 300

    /// All mutable state below is touched only on this queue, so the client is
    /// safe to call from any thread or actor.
    private let work = DispatchQueue(label: "com.blakeyoung.pillbuddy.analytics")
    private var sessionId = UUID().uuidString
    private var queue: [[String: Any]] = []
    private var flushing = false
    private var flushTask: Task<Void, Never>?
    private var enabledStorage = true

    /// Set by PillStore; when false nothing leaves the device.
    var isEnabled: Bool {
        get { work.sync { enabledStorage } }
        set {
            let changed: Bool = work.sync {
                guard enabledStorage != newValue else { return false }
                enabledStorage = newValue
                if !newValue {
                    queue.removeAll()
                    persistQueueLocked()
                }
                return true
            }
            if changed && newValue { track("analytics_opted_in") }
        }
    }

    private var installId: String {
        let defaults = UserDefaults.standard
        if let existing = defaults.string(forKey: installIdKey) { return existing }
        let fresh = UUID().uuidString
        defaults.set(fresh, forKey: installIdKey)
        return fresh
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    /// "iPhone17,1" style identifier. Model only — nothing unique to this device.
    private var deviceModel: String {
        var info = utsname()
        uname(&info)
        return withUnsafePointer(to: &info.machine) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: 1) { String(validatingUTF8: $0) ?? "unknown" }
        }
    }

    private init() {
        if let saved = UserDefaults.standard.array(forKey: queueKey) as? [[String: Any]] {
            queue = saved
        }
    }

    // MARK: - Public API

    func newSession() {
        work.sync { sessionId = UUID().uuidString }
    }

    func track(_ event: String, screen: String? = nil, _ properties: [String: Any] = [:]) {
        let (enabled, session) = work.sync { (enabledStorage, sessionId) }
        guard enabled else { return }

        var props = Self.plistSafe(properties)
        props["device_os"] = "iOS \(UIDevice.current.systemVersion)"
        props["device_model"] = deviceModel
        props["app_version"] = appVersion
        if let screen { props["screen"] = screen }
        let row: [String: Any] = [
            "app": appSlug,
            "install_id": installId,
            "session_id": session,
            "name": event,
            "occurred_at": ISO8601DateFormatter().string(from: Date()),
            "props": props,
        ]

        work.sync {
            queue.append(row)
            if queue.count > maxQueued { queue.removeFirst(queue.count - maxQueued) }
            persistQueueLocked()
        }
        scheduleFlush()
    }

    /// Send immediately — used when the app is heading to the background.
    func flushNow() {
        work.sync { flushTask?.cancel() }
        Task { await flush() }
    }

    // MARK: - Sending

    private func scheduleFlush() {
        work.sync {
            flushTask?.cancel()
            flushTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(3))
                guard !Task.isCancelled else { return }
                await self?.flush()
            }
        }
    }

    private func flush() async {
        let batch: [[String: Any]]? = work.sync {
            guard enabledStorage, !flushing, !queue.isEmpty else { return nil }
            flushing = true
            return queue
        }
        guard let batch else { return }
        defer { work.sync { flushing = false } }

        guard let body = try? JSONSerialization.data(withJSONObject: batch) else {
            work.sync { queue.removeAll(); persistQueueLocked() }
            return
        }

        var request = URLRequest(url: baseURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue(publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(publishableKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        request.httpBody = body

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if (200..<300).contains(code) || (400..<500).contains(code) {
                // 2xx: delivered. 4xx: rejected, and retrying forever would never help.
                work.sync {
                    queue.removeFirst(min(batch.count, queue.count))
                    persistQueueLocked()
                }
            }
            // 5xx or offline: keep the queue and try again next time.
        } catch {
            // Offline. Events stay queued on disk for the next launch.
        }
    }

    /// UserDefaults and JSON only accept property-list types. Optionals, enums and
    /// anything else get unwrapped or stringified; nils are dropped.
    static func plistSafe(_ dict: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (k, v) in dict {
            if let sv = plistSafe(value: v) { out[k] = sv }
        }
        return out
    }

    private static func plistSafe(value: Any) -> Any? {
        switch value {
        case let s as String: return s
        case let b as Bool: return b
        case let i as Int: return i
        case let d as Double: return d
        case let f as Float: return Double(f)
        case let date as Date: return ISO8601DateFormatter().string(from: date)
        case let arr as [Any]: return arr.compactMap { plistSafe(value: $0) }
        case let dict as [String: Any]: return plistSafe(dict)
        case is NSNull: return nil
        default:
            let m = Mirror(reflecting: value)
            if m.displayStyle == .optional {
                guard let child = m.children.first else { return nil }
                return plistSafe(value: child.value)
            }
            return String(describing: value)
        }
    }

    /// Caller must already be on `work`.
    private func persistQueueLocked() {
        UserDefaults.standard.set(queue, forKey: queueKey)
    }
}
