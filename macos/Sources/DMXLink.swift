import Darwin
import Foundation

/// Wired DMX through an FTDI USB cable (Open DMX style) into the master lamp, set to A001 and 10CH.
/// The master relays the signal to the slaves over its wireless DMX.
///
/// DMX carries levels, not commands, so this link keeps the lamp's state and streams it about
/// 40 times a second. The built-in programs are rendered here, on the colour channels.
final class DMXLink: LampLink {
    private let queue = DispatchQueue(label: "lamp.dmx")
    private var timer: DispatchSourceTimer?
    private var fd: Int32 = -1
    private var lastScan = Date.distantPast

    // Lamp state, touched only on `queue`

    private var on = true
    private var level = 100
    private var color = Channels()
    private var effect: Int?
    private var effectStart = Date()
    private var speed = 50

    private(set) var connected = false {
        didSet {
            if connected != oldValue {
                DispatchQueue.main.async { self.onStatus?(self.connected) }
            }
        }
    }

    var onStatus: ((Bool) -> Void)?

    func connect() {
        queue.async { [weak self] in
            guard let self, timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: queue)
            timer.schedule(deadline: .now(), repeating: .milliseconds(25))
            timer.setEventHandler { [weak self] in self?.tick() }
            timer.resume()
            self.timer = timer
        }
    }

    /// Closes the port; the next tick looks for the adapter again.
    func reconnect() {
        queue.async {
            self.close()
            self.lastScan = .distantPast
        }
    }

    func disconnect() {
        queue.async {
            self.timer?.cancel()
            self.timer = nil
            self.close()
        }
    }

    func send(_ commands: [LampCommand]) {
        queue.async { commands.forEach(self.apply) }
    }

    private func apply(_ command: LampCommand) {
        switch command {
        case .power(let value): on = value
        case .brightness(let value): level = value
        case .speed(let value): speed = value
        case .rgb(let r, let g, let b):
            color = Channels(r: r, g: g, b: b)
            effect = nil
        case .white(let amber, let cold):
            color = Channels(white: cold * 255 / 100, amber: amber * 255 / 100)
            effect = nil
        case .effect(let code):
            effect = code
            effectStart = Date()
        }
    }

    // MARK: Output

    private func tick() {
        if fd < 0 {
            guard Date().timeIntervalSince(lastScan) > 1 else { return }
            lastScan = Date()
            open()
            guard fd >= 0 else { return }
        }
        let c = effect.map { Effects.render($0, at: Date().timeIntervalSince(effectStart), speed: speed) } ?? color
        let dimmer = on ? level * 255 / 100 : 0

        // 10CH: dimmer, red, green, blue, white, amber, UV, strobe, program, speed

        var frame = [UInt8](repeating: 0, count: 513)
        for (i, value) in [dimmer, c.r, c.g, c.b, c.white, c.amber].enumerated() {
            frame[1 + i] = UInt8(max(0, min(255, value)))
        }
        if !write(frame) { close() }
    }

    private func write(_ frame: [UInt8]) -> Bool {

        // A break of at least 88 µs and a mark of 8 µs start every frame.

        guard Darwin.ioctl(fd, Self.TIOCSBRK) == 0 else { return false }
        usleep(150)
        guard Darwin.ioctl(fd, Self.TIOCCBRK) == 0 else { return false }
        usleep(20)
        let written = frame.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
        tcdrain(fd)
        return written == frame.count
    }

    // MARK: Serial port

    private static let TIOCSBRK: UInt = 0x2000_747B
    private static let TIOCCBRK: UInt = 0x2000_747A
    private static let IOSSIOSPEED: UInt = 0x8008_5402

    /// The first FTDI-style serial port, e.g. /dev/cu.usbserial-BH00S4J3.
    private static func findPort() -> String? {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: "/dev")) ?? []
        return names.filter { $0.hasPrefix("cu.usbserial") }.sorted().first.map { "/dev/" + $0 }
    }

    /// Opens the port at 250 kBd, 8 data bits, 2 stop bits, no parity.
    private func open() {
        guard let path = Self.findPort() else { return }
        let fd = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard fd >= 0 else { return }
        var tty = termios()
        tcgetattr(fd, &tty)
        cfmakeraw(&tty)
        tty.c_cflag = tcflag_t(CS8 | CSTOPB | CLOCAL | CREAD)
        var speed = speed_t(250_000)
        guard fcntl(fd, F_SETFL, 0) == 0,
              tcsetattr(fd, TCSANOW, &tty) == 0,
              Darwin.ioctl(fd, Self.IOSSIOSPEED, &speed) == 0
        else {
            Darwin.close(fd)
            return
        }
        self.fd = fd
        connected = true
    }

    private func close() {
        if fd >= 0 { Darwin.close(fd) }
        fd = -1
        connected = false
    }
}

/// Colour channel levels, 0–255.
struct Channels {
    var r = 0, g = 0, b = 0, white = 0, amber = 0

    static func * (c: Channels, k: Double) -> Channels {
        Channels(r: Int(Double(c.r) * k), g: Int(Double(c.g) * k), b: Int(Double(c.b) * k))
    }

    static func mix(_ a: Channels, _ b: Channels, _ f: Double) -> Channels {
        a * (1 - f) + b * f
    }

    static func + (a: Channels, b: Channels) -> Channels {
        Channels(r: a.r + b.r, g: a.g + b.g, b: a.b + b.b)
    }
}

/// The lamp's built-in programs, redrawn on the colour channels.
enum Effects {
    private static let red = Channels(r: 255), green = Channels(g: 255), blue = Channels(b: 255)
    private static let yellow = Channels(r: 255, g: 255), cyan = Channels(g: 255, b: 255)
    private static let magenta = Channels(r: 255, b: 255), white = Channels(r: 255, g: 255, b: 255)

    /// The seven-colour cycle, also the order of the single-colour pulse and strobe programs.
    private static let seven = [red, green, blue, yellow, cyan, magenta, white]

    /// Seconds per step at the given speed: `slow` at 0, a tenth of it at 100.
    private static func period(_ slow: Double, _ speed: Int) -> Double {
        slow * pow(0.1, Double(speed) / 100)
    }

    static func render(_ code: Int, at t: Double, speed: Int) -> Channels {
        switch code {
        case 0x87: jump([red, green, blue], t, period(1.2, speed))
        case 0x88: jump(seven, t, period(1.2, speed))
        case 0x89: fade([red, green, blue], t, period(3, speed))
        case 0x8A: fade(seven, t, period(3, speed))
        case 0x92: fade([red, green], t, period(3, speed))
        case 0x93: fade([red, blue], t, period(3, speed))
        case 0x94: fade([green, blue], t, period(3, speed))
        case 0x8B...0x91: pulse(seven[code - 0x8B], t, period(3, speed))
        case 0x95: strobe(seven, t, period(0.6, speed))
        case 0x96...0x9C: strobe([seven[code - 0x96]], t, period(0.6, speed))
        default: white
        }
    }

    private static func jump(_ colors: [Channels], _ t: Double, _ step: Double) -> Channels {
        colors[Int(t / step) % colors.count]
    }

    private static func fade(_ colors: [Channels], _ t: Double, _ step: Double) -> Channels {
        let i = Int(t / step), f = t / step - Double(i)
        return .mix(colors[i % colors.count], colors[(i + 1) % colors.count], f)
    }

    private static func pulse(_ color: Channels, _ t: Double, _ cycle: Double) -> Channels {
        color * ((1 - cos(2 * .pi * t / cycle)) / 2)
    }

    private static func strobe(_ colors: [Channels], _ t: Double, _ cycle: Double) -> Channels {
        let i = Int(t / cycle)
        return t / cycle - Double(i) < 0.3 ? colors[i % colors.count] : Channels()
    }
}
