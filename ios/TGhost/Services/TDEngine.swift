import Foundation
import TDLibFramework

/// Single-account JSON transport. Callbacks are serialized on sendQueue.
/// A shared global receiver is required before multiple engines can coexist.
final class TDEngine {
    private var clientId: Int32 = 0
    private let lifecycleLock = NSLock()
    private var receiving = false
    private let receiveQueue = DispatchQueue(label: "com.testlab.tghost.tdlib.receive", qos: .userInitiated)
    private let sendQueue = DispatchQueue(label: "com.testlab.tghost.tdlib.send", qos: .userInitiated)
    private var ledger = TDRequestLedger()
    private var timeoutTimer: DispatchSourceTimer?
    var onUpdate: (([String: Any]) -> Void)?
    var onResult: ((String, [String: Any]) -> Void)?

    private var isReceiving: Bool {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        return receiving
    }

    func start() {
        lifecycleLock.lock()
        guard !receiving else { lifecycleLock.unlock(); return }
        clientId = td_create_client_id()
        receiving = true
        lifecycleLock.unlock()

        sendQueue.async { [weak self] in
            guard let self else { return }
            let timer = DispatchSource.makeTimerSource(queue: self.sendQueue)
            timer.schedule(deadline: .now() + 1, repeating: 1)
            timer.setEventHandler { [weak self] in
                guard let self else { return }
                for context in self.ledger.expire(at: ProcessInfo.processInfo.systemUptime) {
                    self.onResult?(context, ["@type": "error", "code": 408,
                        "message": "Время ожидания ответа истекло. Проверьте соединение. Запрос мог быть принят сервером; автоматическая повторная отправка отключена."])
                }
            }
            self.timeoutTimer = timer
            timer.resume()
        }
        // TDLib emits no authorization updates until the first request.
        send(["@type": "getOption", "name": "version", "@extra": "library:version"])
        receiveQueue.async { [weak self] in
            while self?.isReceiving == true {
                guard let pointer = td_receive(1.0) else { continue }
                let json = String(cString: pointer)
                guard let data = json.data(using: .utf8),
                      let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { continue }
                self?.sendQueue.async { [weak self] in self?.route(object) }
            }
        }
    }

    func stop() {
        send(["@type": "close", "@extra": "close"])
    }

    func send(_ payload: [String: Any]) {
        sendQueue.async { [weak self] in
            guard let self, self.isReceiving else { return }
            var request = payload
            let context = request["@extra"] as? String ?? "request:" + (request["@type"] as? String ?? "unknown")
            let token = self.ledger.register(context: context, now: ProcessInfo.processInfo.systemUptime, timeout: 45)
            request["@extra"] = token
            guard JSONSerialization.isValidJSONObject(request),
                  let data = try? JSONSerialization.data(withJSONObject: request),
                  let json = String(data: data, encoding: .utf8) else {
                _ = self.ledger.resolve(token)
                self.onResult?(context, ["@type": "error", "code": 400, "message": "Не удалось подготовить запрос"])
                return
            }
            td_send(self.clientId, json)
        }
    }

    private func route(_ object: [String: Any]) {
        if let extra = object["@extra"] as? String {
            // Late or duplicate responses must not complete a newer request.
            guard let context = ledger.resolve(extra) else { return }
            onResult?(context, object)
        } else {
            onUpdate?(object)
        }
        if object.string("@type") == "updateAuthorizationState",
           object.dict("authorization_state")?.string("@type") == "authorizationStateClosed" {
            lifecycleLock.lock()
            receiving = false
            lifecycleLock.unlock()
            timeoutTimer?.cancel()
            timeoutTimer = nil
            _ = ledger.cancelAll()
        }
    }

    deinit { timeoutTimer?.cancel() }
}
