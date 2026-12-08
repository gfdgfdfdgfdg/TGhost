import Foundation

// MARK: - JSON helpers

extension Dictionary where Key == String, Value == Any {
    func dict(_ key: String) -> [String: Any]? { self[key] as? [String: Any] }

    func string(_ key: String) -> String { self[key] as? String ?? "" }

    func int64(_ key: String) -> Int64 {
        if let number = self[key] as? NSNumber { return number.int64Value }
        if let value = self[key] as? Int64 { return value }
        if let value = self[key] as? String { return Int64(value) ?? 0 }
        return 0
    }

    func int(_ key: String) -> Int { Int(int64(key)) }

    func bool(_ key: String) -> Bool {
        if let number = self[key] as? NSNumber { return number.boolValue }
        return self[key] as? Bool ?? false
    }

    func array(_ key: String) -> [[String: Any]] {
        self[key] as? [[String: Any]] ?? []
    }

    func int64Array(_ key: String) -> [Int64] {
        (self[key] as? [Any] ?? []).compactMap {
            if let number = $0 as? NSNumber { return number.int64Value }
            if let string = $0 as? String { return Int64(string) }
            return nil
        }
    }
}
