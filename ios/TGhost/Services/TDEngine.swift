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
        var request = payload
        if request["@extra"] == nil { request["@extra"] = "request:" + UUID().uuidString }
        guard let data = try? JSONSerialization.data(withJSONObject: request),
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
