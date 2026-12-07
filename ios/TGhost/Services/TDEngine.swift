import Foundation
import TDLibFramework

/// Тонкая обёртка над tdjson C-API.
/// Вся логика — в JSON, как в PoC: setOption(online:false),
/// viewMessages(forceRead:false), setTdlibParameters(deviceModel:"Android").
final class TDEngine {
    private var clientId: Int32 = 0
    private var running = false
    private let receiveQueue = DispatchQueue(label: "com.testlab.tghost.tdlib.receive", qos: .userInitiated)
    private let sendQueue = DispatchQueue(label: "com.testlab.tghost.tdlib.send", qos: .userInitiated)

    /// Асинхронные обновления TDLib (без @extra).
    var onUpdate: (([String: Any]) -> Void)?
    /// Ответы на запросы с @extra.
    var onResult: ((String, [String: Any]) -> Void)?

    func start() {
        guard !running else { return }
        running = true
        clientId = td_create_client_id()

        receiveQueue.async { [weak self] in
            guard let self else { return }
            while self.running {
                guard let pointer = td_receive(1.0) else { continue }
                let json = String(cString: pointer)
                guard let data = json.data(using: .utf8),
                      let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
                else { continue }
                self.route(object)
            }
        }
    }

    func stop() {
        running = false
        td_send(clientId, #"{"@type":"close"}"#)
    }

    func send(_ payload: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else { return }
        let id = clientId
        sendQueue.async {
            td_send(id, json)
        }
    }

    private func route(_ object: [String: Any]) {
        if let extra = object["@extra"] as? String {
            onResult?(extra, object)
        } else {
            onUpdate?(object)
        }
    }
}

// MARK: - JSON helpers

extension Dictionary where Key == String, Value == Any {
    func dict(_ key: String) -> [String: Any]? { self[key] as? [String: Any] }

    func string(_ key: String) -> String { self[key] as? String ?? "" }

    func int64(_ key: String) -> Int64 {
        if let number = self[key] as? NSNumber { return number.int64Value }
        if let value = self[key] as? Int64 { return value }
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
        (self[key] as? [NSNumber])?.map(\.int64Value) ?? []
    }
}
