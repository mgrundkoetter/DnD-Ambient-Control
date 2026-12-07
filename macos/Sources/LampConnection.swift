import Foundation
import Network

struct Color: Equatable {
    var r = 0, g = 0, b = 0
}

/// What the controller asks of the lamps, independent of how it gets there.
enum LampCommand {
    case layout([Int])  // DMX start addresses, in order around the room
    case power(Bool)
    case rgb(Int, Int, Int)
    case colors([Color])  // one per lamp, in layout order
    case white(amber: Int, cold: Int)  // each 0–100
    case brightness(Int)  // 0–100
    case effect(Int)  // built-in program 0x87–0x9c
    case speed(Int)  // 0–100
}

/// A way to reach the master lamp.
protocol LampLink: AnyObject {
    var connected: Bool { get }
    var onStatus: ((Bool) -> Void)? { get set }
    func connect()
    func reconnect()
    func disconnect()
    func send(_ commands: [LampCommand])
}

extension LampLink {
    func send(_ commands: LampCommand...) { send(commands) }
}

/// Frames for the Oloaxolx ZQ01248EU master lamp: 7e ff <6 payload bytes, padded with ff> ef
enum Frame {
    static func make(_ payload: Int...) -> Data {
        let body = payload.map(UInt8.init) + Array(repeating: 0xFF, count: 6 - payload.count)
        return Data([0x7E, 0xFF] + body + [0xEF])
    }

    /// Wi-Fi reaches only the master, which the slaves mirror: per-lamp colours collapse to the first.
    static func encode(_ command: LampCommand) -> Data {
        switch command {
        case .layout: Data()
        case .power(let on): make(0x04, on ? 0x01 : 0x00)
        case .rgb(let r, let g, let b): make(0x05, 0x03, r, g, b, 0x01)
        case .colors(let colors): colors.first.map { make(0x05, 0x03, $0.r, $0.g, $0.b, 0x01) } ?? Data()
        case .white(let amber, let cold): make(0x05, 0x02, amber, cold)
        case .brightness(let level): make(0x01, level)
        case .effect(let code): make(0x03, code, 0x03)
        case .speed(let level): make(0x02, level)
        }
    }
}

/// Persistent TCP connection to the lamp's Wi-Fi; a failed send reconnects and retries once.
final class WiFiLink: LampLink {
    private let endpoint = NWEndpoint.hostPort(host: "192.168.2.3", port: 5000)
    private let queue = DispatchQueue(label: "lamp.wifi")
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

    func disconnect() {
        queue.async {
            if let connection = self.connection { self.drop(connection) }
        }
    }

    func send(_ commands: [LampCommand]) {
        let data = commands.map(Frame.encode).reduce(Data(), +)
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
