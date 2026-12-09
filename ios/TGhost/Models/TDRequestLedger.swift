import Foundation

/// Confined to TDEngine's serial send queue. Uses monotonic uptime, not wall time.
struct TDRequestLedger {
    private struct Entry {
        let context: String
        let deadline: TimeInterval
    }
    private var entries: [String: Entry] = [:]

    mutating func register(context: String, now: TimeInterval, timeout: TimeInterval) -> String {
        let token = UUID().uuidString
        entries[token] = Entry(context: context, deadline: now + timeout)
        return token
    }

    mutating func resolve(_ token: String) -> String? {
        entries.removeValue(forKey: token)?.context
    }

    mutating func expire(at now: TimeInterval) -> [String] {
        let expired = entries.filter { $0.value.deadline <= now }
        for token in expired.keys { entries.removeValue(forKey: token) }
        return expired.values.map(\.context)
    }

    mutating func cancelAll() -> [String] {
        let contexts = entries.values.map(\.context)
        entries.removeAll()
        return contexts
    }
}
