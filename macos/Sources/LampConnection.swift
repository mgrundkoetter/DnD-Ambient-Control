import Foundation
import Network

/// Frames for the Oloaxolx ZQ01248EU master lamp: 7e ff <6 payload bytes, padded with ff> ef
enum Frame {
    static func make(_ payload: Int...) -> Data {
        let body = payload.map(UInt8.init) + Array(repeating: 0xFF, count: 6 - payload.count)
        return Data([0x7E, 0xFF] + body + [0xEF])
    }

    static func power(_ on: Bool) -> Data { make(0x04, on ? 0x01 : 0x00) }
    static func rgb(_ r: Int, _ g: Int, _ b: Int) -> Data { make(0x05, 0x03, r, g, b, 0x01) }

    /// Amber and white LEDs, each 0–100.
    static func white(_ amber: Int, _ cold: Int) -> Data { make(0x05, 0x02, amber, cold) }

    static func brightness(_ level: Int) -> Data { make(0x01, level) }
    static func effect(_ code: Int) -> Data { make(0x03, code, 0x03) }
    static func speed(_ level: Int) -> Data { make(0x02, level) }
}

/// Persistent TCP connection to the lamp; a failed send reconnects and retries once.
final class LampConnection {
    private let endpoint = NWEndpoint.hostPort(host: "192.168.2.3", port: 5000)
    private let queue = DispatchQueue(label: "lamp")
    private var connection: NWConnection?

    private(set) var connected = false {
        didSet {
            if connected != oldValue {
                DispatchQueue.main.async { self.onStatus?(self.connected) }
            }
        }
    }

    var onStatus: ((Bool) -> Void)?

    func connect() {
        queue.async { _ = self.ensureConnection() }
    }

    /// Drops any half-dead connection and dials again.
    func reconnect() {
        queue.async {
            if let connection = self.connection { self.drop(connection) }
            _ = self.ensureConnection()
        }
    }

    func send(_ frames: Data...) {
        let data = frames.reduce(Data(), +)
        queue.async { self.write(data, retry: true) }
    }

    private func write(_ data: Data, retry: Bool) {
        let conn = ensureConnection()
        conn.send(content: data, completion: .contentProcessed { error in
            guard error != nil else { return }
            self.queue.async {
                self.drop(conn)
                if retry { self.write(data, retry: false) }
            }
        })
    }

    private func ensureConnection() -> NWConnection {
        if let connection { return connection }
        let tcp = NWProtocolTCP.Options()
        tcp.noDelay = true
        tcp.connectionTimeout = 2
        let conn = NWConnection(to: endpoint, using: NWParameters(tls: nil, tcp: tcp))
        conn.stateUpdateHandler = { [weak self, weak conn] state in
            guard let self, let conn else { return }
            switch state {
            case .ready: self.connected = true
            case .failed, .waiting, .cancelled: self.drop(conn)
            default: break
            }
        }
        conn.start(queue: queue)
        connection = conn
        return conn
    }

    private func drop(_ conn: NWConnection) {
        guard conn === connection else { return }
        conn.stateUpdateHandler = nil
        conn.cancel()
        connection = nil
        connected = false
    }
}
