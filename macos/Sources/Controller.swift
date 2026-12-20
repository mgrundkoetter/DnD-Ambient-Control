import Foundation

/// A UI request, and also what a scene stores. Absent fields are left unchanged.
struct Command: Codable {
    var on: Bool?
    var kind: String?
    var rgb: [Int]?
    var white: [Int]?
    var effect: Int?
    var speed: Int?
    var brightness: Int?
    var ambience: String?
    var scene: String?
    var sound: String?  // soundscape played by the UI, stored with scenes only

    // Requests only

    var fade: Bool?
    var moment: String?
    var countdown: Int?
}

struct LampState: Codable {
    var on = true
    var kind = "color"
    var rgb = [255, 255, 255]
    var white = [0, 100]
    var brightness = 100
    var effect = 0x89
    var speed = 50
    var ambience: String?
}

struct Scene: Codable {
    var id: String
    var name: String
    var builtin: Bool?
    var state: Command
}

// MARK: - Catalog (display names live in the UI)

let ambiences: Set = ["fire", "candle", "lightning", "heartbeat", "portal"]

let builtinScenes: [Scene] = [
    ("taverne", Command(kind: "white", white: [100, 35], brightness: 70)),
    ("markt", Command(kind: "white", white: [30, 100], brightness: 90)),
    ("kamin", Command(kind: "ambience", speed: 50, brightness: 80, ambience: "fire")),
    ("lager", Command(kind: "ambience", speed: 40, brightness: 50, ambience: "fire")),
    ("kerzen", Command(kind: "ambience", speed: 40, brightness: 45, ambience: "candle")),
    ("morgen", Command(kind: "white", white: [100, 10], brightness: 30)),
    ("tag", Command(kind: "white", white: [20, 100], brightness: 100)),
    ("wald", Command(kind: "color", rgb: [40, 160, 20], brightness: 55)),
    ("tempel", Command(kind: "color", rgb: [255, 190, 60], brightness: 80)),
    ("dungeon", Command(kind: "color", rgb: [20, 30, 110], brightness: 25)),
    ("unterreich", Command(kind: "effect", effect: 0x8F, speed: 15, brightness: 35)),
    ("unterwasser", Command(kind: "effect", effect: 0x94, speed: 20, brightness: 60)),
    ("schiff", Command(kind: "color", rgb: [30, 80, 140], brightness: 50)),
    ("magie", Command(kind: "effect", effect: 0x90, speed: 35, brightness: 70)),
    ("portal", Command(kind: "ambience", speed: 50, brightness: 80, ambience: "portal")),
    ("gift", Command(kind: "color", rgb: [90, 255, 0], brightness: 40)),
    ("gewitter", Command(kind: "ambience", speed: 50, brightness: 100, ambience: "lightning")),
    ("herzschlag", Command(kind: "ambience", speed: 50, brightness: 80, ambience: "heartbeat")),
    ("kampf", Command(kind: "effect", effect: 0x8B, speed: 65, brightness: 100)),
    ("boss", Command(kind: "effect", effect: 0x93, speed: 80, brightness: 100)),
].map { id, state in
    var state = state
    state.sound = id
    return Scene(id: id, name: id, builtin: true, state: state)
}

/// Moments: short light cues over the running scene, as (r, g, b, seconds) steps
typealias Step = (r: Int, g: Int, b: Int, hold: Double)

let moments: [String: [Step]] = [
    "fireball": [(255, 120, 0, 0.08), (255, 200, 60, 0.08), (255, 80, 0, 0.15), (200, 40, 0, 0.2), (120, 20, 0, 0.3), (60, 10, 0, 0.4)],
    "heal": [(60, 50, 10, 0.15), (140, 120, 30, 0.15), (220, 190, 60, 0.2), (255, 220, 90, 0.5), (200, 170, 60, 0.3), (120, 100, 30, 0.3), (60, 50, 15, 0.3)],
    "trap": Array(repeating: [(255, 0, 0, 0.06), (0, 0, 0, 0.06)] as [Step], count: 5).flatMap { $0 } + [(255, 60, 0, 0.3)],
    "teleport": [(150, 0, 255, 0.07), (0, 0, 0, 0.05), (200, 100, 255, 0.07), (0, 0, 0, 0.05), (150, 0, 255, 0.1), (255, 255, 255, 0.08), (40, 0, 80, 0.3)],
    "nat20": [(255, 200, 40, 0.1), (255, 255, 255, 0.08), (255, 180, 0, 0.12), (255, 255, 200, 0.08), (255, 200, 40, 0.4), (255, 160, 0, 0.5)],
    "nat1": [(80, 80, 120, 0.4), (50, 50, 90, 0.4), (30, 30, 60, 0.5), (10, 10, 30, 0.6)],

    // Spells, one per damage type
    "lightningbolt": [(220, 230, 255, 0.05), (0, 0, 0, 0.04), (255, 255, 255, 0.06), (40, 60, 160, 0.08), (200, 220, 255, 0.05), (20, 30, 90, 0.3), (5, 10, 40, 0.4)],
    "witchbolt": Array(repeating: [(170, 80, 255, 0.06), (60, 20, 160, 0.05), (220, 180, 255, 0.04), (90, 30, 200, 0.07)] as [Step], count: 5).flatMap { $0 } + [(50, 10, 120, 0.3), (15, 0, 40, 0.4)],
    "poisonspray": [(60, 255, 0, 0.1), (120, 255, 20, 0.15), (80, 200, 0, 0.3), (50, 160, 10, 0.4), (30, 100, 0, 0.5), (10, 40, 0, 0.5)],
    "acidsplash": [(200, 255, 0, 0.08), (160, 220, 0, 0.12), (220, 255, 40, 0.06), (120, 180, 0, 0.3), (60, 90, 0, 0.4), (20, 30, 0, 0.4)],
    "coneofcold": [(200, 240, 255, 0.08), (120, 200, 255, 0.15), (60, 160, 255, 0.3), (40, 120, 220, 0.4), (20, 70, 140, 0.5), (10, 30, 60, 0.5)],
    "tidalwave": [(0, 20, 60, 0.3), (0, 50, 130, 0.3), (20, 110, 200, 0.2), (200, 255, 255, 0.08), (120, 230, 255, 0.12), (30, 140, 160, 0.3), (10, 80, 100, 0.4), (0, 30, 40, 0.5)],
    "thunderwave": [(255, 255, 255, 0.06), (150, 170, 255, 0.1), (60, 70, 180, 0.2), (30, 30, 100, 0.3), (10, 10, 40, 0.4)],
    "magicmissile": Array(repeating: [(120, 80, 255, 0.08), (10, 0, 30, 0.1)] as [Step], count: 3).flatMap { $0 } + [(60, 30, 160, 0.3), (15, 5, 40, 0.3)],
    "guidingbolt": [(255, 250, 220, 0.08), (255, 255, 255, 0.1), (255, 220, 120, 0.3), (255, 200, 80, 0.4), (120, 90, 30, 0.4), (40, 30, 10, 0.4)],
    "chilltouch": [(80, 140, 110, 0.15), (140, 200, 170, 0.2), (60, 110, 90, 0.3), (30, 60, 50, 0.4), (10, 20, 20, 0.5)],
    "chainlightning": [(230, 240, 255, 0.05), (0, 0, 0, 0.03), (255, 255, 255, 0.05), (60, 80, 200, 0.1), (10, 15, 60, 0.3)],
    "icestorm": Array(repeating: [(220, 240, 255, 0.04), (20, 40, 80, 0.09), (200, 230, 255, 0.03), (30, 60, 110, 0.13), (240, 250, 255, 0.04), (20, 40, 90, 0.07)] as [Step], count: 4).flatMap { $0 }
        + [(30, 70, 130, 0.4), (10, 25, 50, 0.5)],
    "earthquake": Array(repeating: [(140, 70, 20, 0.08), (60, 25, 5, 0.06), (180, 90, 30, 0.07), (40, 15, 0, 0.09)] as [Step], count: 8).flatMap { $0 } + [(80, 40, 10, 0.5), (25, 10, 0, 0.6)],
    "viciousmockery": [(255, 0, 180, 0.1), (60, 0, 50, 0.08), (255, 40, 200, 0.1), (40, 0, 40, 0.08), (200, 0, 255, 0.15), (80, 0, 90, 0.3), (20, 0, 25, 0.4)],
]
/// How a moment travels between lamps, with seconds per step: a wave goes round the room from lamp to lamp,
/// a chain jumps between them in random order, a scatter starts each lamp at a random moment within the time
enum Travel {
    case wave(Double), chain(Double), scatter(Double)
}

let momentTravel: [String: Travel] = [
    "fireball": .wave(0.12), "teleport": .wave(0.07), "nat20": .wave(0.08),
    "lightningbolt": .wave(0.05), "coneofcold": .wave(0.1), "thunderwave": .wave(0.06),
    "magicmissile": .wave(0.1), "tidalwave": .wave(0.15),
    "chainlightning": .chain(0.14), "icestorm": .scatter(0.4), "earthquake": .scatter(0.15),
]

let countdownFinale: [Step] = [(255, 255, 255, 0.08), (255, 60, 0, 0.15), (255, 0, 0, 0.1), (0, 0, 0, 0.06), (255, 0, 0, 0.1), (120, 0, 0, 0.4), (40, 0, 0, 0.5)]

struct Snapshot: Encodable {
    let state: LampState
    let connected: Bool
    let link: String
    let lamps: [Int]
    let scenes: [Scene]
    let playlists: [String: String]
    let countdown: Double?  // seconds left
}

// MARK: - Controller

/// Owns lamp state, scenes and their Spotify playlists. Runs on the main thread.
final class Controller {
    private(set) var lamp: LampLink
    private(set) var link: String  // "wifi" or "dmx" (USB cable into the master)
    private(set) var lamps: [Int]  // DMX start addresses, in order around the room
    var onStatus: ((Bool) -> Void)?  // connectivity of the current link
    var onCue: ((String, Int) -> Void)?  // light moments the sound follows: "flash" (count), "beat", "surge"
    private(set) var state = LampState()
    private var scenes: [Scene]
    private var playlists: [String: String]  // scene id → Spotify URI
    private var countdown: (start: Date, end: Date)?

    // Pending work checks its token on wake-up; bumping a token cancels that work.

    private var animationToken = 0  // ambiences, moments, countdown
    private var fadeToken = 0  // brightness ramps of scene transitions

    private static let dataDir: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DnD-Ambient-Control", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()
    private static let scenesFile = dataDir.appendingPathComponent("scenes.json")
    private static let playlistsFile = dataDir.appendingPathComponent("playlists.json")

    init() {
        let own = (try? Data(contentsOf: Self.scenesFile))
            .flatMap { try? JSONDecoder().decode([Scene].self, from: $0) } ?? []
        scenes = builtinScenes + own
        playlists = (try? Data(contentsOf: Self.playlistsFile))
            .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        link = UserDefaults.standard.string(forKey: "link") == "dmx" ? "dmx" : "wifi"
        lamps = UserDefaults.standard.array(forKey: "lamps") as? [Int] ?? [1]
        lamp = Self.makeLink(link)
        startLink()
    }

    var snapshot: Snapshot {
        let left = countdown?.end.timeIntervalSinceNow ?? 0
        return Snapshot(state: state, connected: lamp.connected, link: link, lamps: lamps, scenes: scenes, playlists: playlists,
                        countdown: left > 0 ? (left * 10).rounded() / 10 : nil)
    }

    // Link

    func setLink(_ name: String) {
        guard name != link, name == "wifi" || name == "dmx" else { return }
        link = name
        UserDefaults.standard.set(name, forKey: "link")
        lamp.onStatus = nil
        lamp.disconnect()
        lamp = Self.makeLink(name)
        startLink()
    }

    /// Lamps at A001, A011, A021 … around the room. One lamp means the slaves mirror the master.
    func setLampCount(_ count: Int) {
        lamps = (0..<clamp(count, 1, 12)).map { 1 + 10 * $0 }
        UserDefaults.standard.set(lamps, forKey: "lamps")
        lamp.send(.layout(lamps))
        restore()
    }

    /// Lamps the app lights one by one: over Wi-Fi only the master, which the slaves mirror.
    private var lampCount: Int { link == "dmx" ? lamps.count : 1 }

    private static func makeLink(_ name: String) -> LampLink {
        name == "dmx" ? DMXLink() : WiFiLink()
    }

    /// DMX streams levels from the first frame on, so a new link gets the whole state at once.
    private func startLink() {
        lamp.onStatus = { [weak self] in self?.onStatus?($0) }
        lamp.connect()
        if link == "dmx" {
            lamp.send(.layout(lamps))
            restore()
        }
    }

    // Scenes

    func addScene(named name: String, sound: String?) {
        var snap = Command(kind: state.kind, speed: state.speed, brightness: state.brightness, sound: sound)
        switch state.kind {
        case "color": snap.rgb = state.rgb
        case "white": snap.white = state.white
        case "effect": snap.effect = state.effect
        default: snap.ambience = state.ambience
        }
        let title = String(name.trimmingCharacters(in: .whitespaces).prefix(40))
        scenes.append(Scene(id: String(UUID().uuidString.prefix(8)).lowercased(),
                            name: title.isEmpty ? "Szene" : title, state: snap))
        saveScenes()
    }

    func deleteScene(id: String) {
        scenes.removeAll { $0.id == id && $0.builtin != true }
        saveScenes()
        setPlaylist(nil, for: id)
    }

    /// A nil or empty URI returns the scene to its synthesized soundscape.
    func setPlaylist(_ uri: String?, for sceneID: String) {
        playlists[sceneID] = uri?.isEmpty == false ? uri : nil
        save(playlists, to: Self.playlistsFile)
    }

    private func saveScenes() {
        save(scenes.filter { $0.builtin != true }, to: Self.scenesFile)
    }

    private func save(_ value: some Encodable, to file: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? encoder.encode(value).write(to: file)
    }

    // Commands

    func apply(_ req: Command) {
        if let id = req.scene {
            guard var cmd = scenes.first(where: { $0.id == id })?.state else { return }
            cmd.on = true
            return req.fade == true ? fadeIn(cmd) : apply(cmd)
        }
        if let name = req.moment, let steps = moments[name] { return playMoment(steps, travel: momentTravel[name]) }
        if let seconds = req.countdown { return startCountdown(seconds) }

        var commands: [LampCommand] = []

        if let on = req.on {
            fadeToken += 1
            state.on = on
            if !on { stopAmbience() }
            commands.append(.power(on))
        }
        if let rgb = req.rgb, rgb.count == 3 {
            stopAmbience()
            state.kind = "color"
            state.rgb = rgb.map { clamp($0, 0, 255) }
            commands.append(.rgb(state.rgb[0], state.rgb[1], state.rgb[2]))
        }
        if let white = req.white, white.count == 2 {
            stopAmbience()
            state.kind = "white"
            state.white = white.map { clamp($0, 0, 100) }
            commands.append(.white(amber: state.white[0], cold: state.white[1]))
        }
        if let effect = req.effect {
            stopAmbience()
            state.kind = "effect"
            state.effect = clamp(effect, 0x87, 0x9C)
            commands.append(.effect(state.effect))
            if req.speed == nil { commands.append(.speed(state.speed)) }
        }
        if let speed = req.speed {
            state.speed = clamp(speed, 0, 100)
            if state.kind == "effect" { commands.append(.speed(state.speed)) }
        }
        if let brightness = req.brightness {
            fadeToken += 1
            state.brightness = clamp(brightness, 0, 100)
            commands.append(.brightness(state.brightness))
        }

        if !commands.isEmpty { lamp.send(commands) }

        if let name = req.ambience, ambiences.contains(name) {
            startAmbience(name)
        }
    }

    // MARK: Transitions

    /// Dips to dark and back into the scene; after a blackout, the scene fades in slowly.
    private func fadeIn(_ scene: Command) {
        var target = scene
        let level = target.brightness ?? state.brightness
        target.brightness = nil
        let reveal = !state.on
        let land = {
            if reveal { self.lamp.send(.brightness(0)) }
            self.apply(target)
            self.state.brightness = level
            self.ramp(from: 0, to: level, seconds: reveal ? 4 : 0.8)
        }
        if reveal { land() } else { ramp(from: state.brightness, to: 0, seconds: 0.4, then: land) }
    }

    private func ramp(from start: Int, to end: Int, seconds: Double, then done: (() -> Void)? = nil) {
        fadeToken += 1
        let token = fadeToken, steps = max(1, Int(seconds / 0.05))
        func step(_ i: Int) {
            lamp.send(.brightness(start + (end - start) * i / steps))
            guard i < steps else { done?(); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds / Double(steps)) { [weak self] in
                if self?.fadeToken == token { step(i + 1) }
            }
        }
        step(1)
    }

    // MARK: Moments and the countdown borrow the light, then hand it back to the scene

    private func playMoment(_ steps: [Step], travel: Travel?) {
        fadeToken += 1
        animationToken += 1
        lamp.send(.power(true), .brightness(100))
        run(steps, travel: travel, animationToken) { self.restore() }
    }

    private func startCountdown(_ seconds: Int) {
        fadeToken += 1
        animationToken += 1
        guard seconds > 0 else {
            countdown = nil
            return restore()
        }
        countdown = (Date(), Date() + Double(seconds))
        runCountdown()
    }

    private func runCountdown() {
        lamp.send(.power(true), .brightness(100))
        countdownTick(animationToken, phase: 0)
    }

    /// Glows from dim orange to bright red, pulsing faster towards zero, then bursts.
    private func countdownTick(_ token: Int, phase: Double) {
        guard let (start, end) = countdown else { return }
        let left = end.timeIntervalSinceNow
        guard left > 0 else { return run(countdownFinale, token) { self.restore() } }
        let p = 1 - left / end.timeIntervalSince(start)
        let k = (0.35 + 0.65 * p) * (0.6 + 0.4 * cos(2 * .pi * phase))
        paint(Int(255 * k), Int(110 * (1 - p) * k), 0)
        after(0.1, token) { self.countdownTick(token, phase: phase + 0.1 / (2 - 1.6 * p)) }
    }

    /// Plays (r, g, b, seconds) steps on every lamp, all at once or travelling as in `momentTravel`;
    /// lamps not yet reached stay dark.
    private func run(_ steps: [Step], travel: Travel? = nil, _ token: Int, then done: @escaping () -> Void) {
        let delays = delays(for: travel)
        let length = steps.reduce(0) { $0 + $1.hold } + (delays.max() ?? 0)
        let start = Date()
        var shown: [Color] = []
        func tick() {
            let t = Date().timeIntervalSince(start)
            let colors = delays.map { Self.color(of: steps, at: t - $0) }
            if colors != shown {
                paint(colors)
                shown = colors
            }
            if t >= length { return done() }
            after(0.02, token, tick)
        }
        tick()
    }

    /// Seconds each lamp starts late. A wave starts at a random lamp and goes round in a random direction.
    private func delays(for travel: Travel?) -> [Double] {
        let count = lampCount
        switch travel {
        case nil:
            return Array(repeating: 0, count: count)
        case .scatter(let spread):
            return (0..<count).map { _ in Double.random(in: 0...spread) }
        case .chain(let gap):
            return (0..<count).shuffled().map { Double($0) * gap }
        case .wave(let gap):
            let first = Int.random(in: 0..<count), direction = Bool.random() ? 1 : -1
            return (0..<count).map { Double((((($0 - first) * direction) % count) + count) % count) * gap }
        }
    }

    private static func color(of steps: [Step], at t: Double) -> Color {
        guard t >= 0, let last = steps.last else { return Color() }
        var end = 0.0
        let step = steps.first { end += $0.hold; return t < end } ?? last
        return Color(r: step.r, g: step.g, b: step.b)
    }

    /// One colour per lamp in layout order; a single colour lights them all.
    private func paint(_ colors: [Color]) {
        guard let first = colors.first else { return }
        lamp.send(colors.allSatisfy { $0 == first } ? .rgb(first.r, first.g, first.b) : .colors(colors))
    }

    private func paint(_ r: Int, _ g: Int, _ b: Int) { paint([Color(r: r, g: g, b: b)]) }

    /// Re-sends the current state and resumes a running countdown or ambience.
    private func restore() {
        animationToken += 1
        guard state.on else { return lamp.send(.power(false)) }
        var commands: [LampCommand] = [.brightness(state.brightness)]
        switch state.kind {
        case "color": commands.append(.rgb(state.rgb[0], state.rgb[1], state.rgb[2]))
        case "white": commands.append(.white(amber: state.white[0], cold: state.white[1]))
        case "effect": commands += [.effect(state.effect), .speed(state.speed)]
        default: break
        }
        lamp.send(commands)
        if let countdown, countdown.end > Date() {
            runCountdown()
        } else if state.kind == "ambience", let name = state.ambience {
            startAmbience(name)
        }
    }

    // MARK: Ambiences — animations the lamp has no built-in program for

    /// A new light choice ends the ambience and the countdown.
    private func stopAmbience() {
        animationToken += 1
        state.ambience = nil
        countdown = nil
    }

    private func startAmbience(_ name: String) {
        stopAmbience()
        state.kind = "ambience"
        state.ambience = name
        let token = animationToken
        switch name {
        case "fire": flicker(token, green: 60...105, intensity: 0.7...1.0, delay: 0.08...0.22)
        case "candle": flicker(token, green: 85...120, intensity: 0.75...1.0, delay: 0.12...0.35)
        case "lightning": lightning(token)
        case "heartbeat": heartbeat(token)
        case "portal": portal(token, phase: 0)
        default: break
        }
    }

    /// Speed 0 halves the tempo, 100 doubles it.
    private var pace: Double { pow(2, Double(50 - state.speed) / 50) }

    private func after(_ seconds: Double, _ token: Int, _ work: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            if self?.animationToken == token { work() }
        }
    }

    /// Each lamp flickers on its own.
    private func flicker(_ token: Int, green: ClosedRange<Int>, intensity: ClosedRange<Double>, delay: ClosedRange<Double>) {
        paint((0..<lampCount).map { _ in
            let k = Double.random(in: intensity)
            return Color(r: Int(255 * k), g: Int(Double(Int.random(in: green)) * k))
        })
        after(Double.random(in: delay) * pace, token) {
            self.flicker(token, green: green, intensity: intensity, delay: delay)
        }
    }

    private static let night = Color(r: 8, g: 12, b: 55)

    private func lightning(_ token: Int) {
        paint([Self.night])
        after(Double.random(in: 3...12) * pace, token) {
            let flashes = Int.random(in: 1...3)
            self.onCue?("flash", flashes)
            self.flash(token, remaining: flashes, at: Int.random(in: 0..<self.lampCount))
        }
    }

    /// Strikes at one lamp, lights its neighbours faintly, and may jump to a neighbour for the next flash.
    private func flash(_ token: Int, remaining: Int, at strike: Int) {
        guard remaining > 0 else { return lightning(token) }
        let count = lampCount
        paint((0..<count).map { i in
            let distance = min(abs(i - strike), count - abs(i - strike))
            return distance == 0 ? Color(r: 255, g: 255, b: 255) : distance == 1 ? Color(r: 95, g: 97, b: 110) : Self.night
        })
        after(Double.random(in: 0.04...0.1), token) {
            self.paint([Self.night])
            let next = ((strike + Int.random(in: -1...1)) % count + count) % count
            self.after(Double.random(in: 0.06...0.2), token) { self.flash(token, remaining: remaining - 1, at: next) }
        }
    }

    /// Lub-dub: a strong and a weaker red pulse, each fading in two steps, then a rest.
    private func heartbeat(_ token: Int) {
        onCue?("beat", 1)
        let steps: [Step] = [255, 150].flatMap { peak in [(peak, 0, 0, 0.07), (peak * 2 / 5, 0, 0, 0.07), (40, 0, 0, 0.12)] }
        run(steps, token) { self.after(0.6 * self.pace, token) { self.heartbeat(token) } }
    }

    /// Swirls between violet and cyan around the room, with a bright surge now and then.
    private func portal(_ token: Int, phase: Double) {
        if Double.random(in: 0..<1) < 0.012 {
            onCue?("surge", 1)
            paint(220, 200, 255)
            return after(0.08, token) { self.portal(token, phase: phase) }
        }
        let count = lampCount
        paint((0..<count).map { i in
            let k = (sin(phase + 2 * .pi * Double(i) / Double(count)) + 1) / 2
            return Color(r: Int(150 * (1 - k)), g: Int(200 * k), b: 255)
        })
        after(0.1, token) { self.portal(token, phase: phase + 0.1 / self.pace) }
    }
}

private func clamp(_ value: Int, _ lo: Int, _ hi: Int) -> Int { max(lo, min(hi, value)) }
