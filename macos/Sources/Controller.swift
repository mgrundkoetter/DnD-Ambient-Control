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

struct Snapshot: Encodable {
    let state: LampState
    let connected: Bool
    let scenes: [Scene]
    let playlists: [String: String]
}

// MARK: - Controller

/// Owns lamp state, scenes and their Spotify playlists. Runs on the main thread.
final class Controller {
    let lamp = LampConnection()
    var onCue: ((String, Int) -> Void)?  // light moments the sound follows: "flash" (count), "beat", "surge"
    private(set) var state = LampState()
    private var scenes: [Scene]
    private var playlists: [String: String]  // scene id → Spotify URI
    private var ambienceToken = 0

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
        lamp.connect()
    }

    var snapshot: Snapshot {
        Snapshot(state: state, connected: lamp.connected, scenes: scenes, playlists: playlists)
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
            return apply(cmd)
        }

        var frames: [Data] = []

        if let on = req.on {
            state.on = on
            if !on { stopAmbience() }
            frames.append(Frame.power(on))
        }
        if let rgb = req.rgb, rgb.count == 3 {
            stopAmbience()
            state.kind = "color"
            state.rgb = rgb.map { clamp($0, 0, 255) }
            frames.append(Frame.rgb(state.rgb[0], state.rgb[1], state.rgb[2]))
        }
        if let white = req.white, white.count == 2 {
            stopAmbience()
            state.kind = "white"
            state.white = white.map { clamp($0, 0, 100) }
            frames.append(Frame.white(state.white[0], state.white[1]))
        }
        if let effect = req.effect {
            stopAmbience()
            state.kind = "effect"
            state.effect = clamp(effect, 0x87, 0x9C)
            frames.append(Frame.effect(state.effect))
            if req.speed == nil { frames.append(Frame.speed(state.speed)) }
        }
        if let speed = req.speed {
            state.speed = clamp(speed, 0, 100)
            if state.kind == "effect" { frames.append(Frame.speed(state.speed)) }
        }
        if let brightness = req.brightness {
            state.brightness = clamp(brightness, 0, 100)
            frames.append(Frame.brightness(state.brightness))
        }

        if !frames.isEmpty { lamp.send(frames.reduce(Data(), +)) }

        if let name = req.ambience, ambiences.contains(name) {
            startAmbience(name)
        }
    }

    // MARK: Ambiences — animations the lamp has no built-in program for

    private func stopAmbience() {
        ambienceToken += 1
        state.ambience = nil
    }

    private func startAmbience(_ name: String) {
        stopAmbience()
        state.kind = "ambience"
        state.ambience = name
        let token = ambienceToken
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
            if self?.ambienceToken == token { work() }
        }
    }

    private func flicker(_ token: Int, green: ClosedRange<Int>, intensity: ClosedRange<Double>, delay: ClosedRange<Double>) {
        let k = Double.random(in: intensity)
        lamp.send(Frame.rgb(Int(255 * k), Int(Double(Int.random(in: green)) * k), 0))
        after(Double.random(in: delay) * pace, token) {
            self.flicker(token, green: green, intensity: intensity, delay: delay)
        }
    }

    private func lightning(_ token: Int) {
        let night = Frame.rgb(8, 12, 55)
        lamp.send(night)
        after(Double.random(in: 3...12) * pace, token) {
            let flashes = Int.random(in: 1...3)
            self.onCue?("flash", flashes)
            self.flash(token, remaining: flashes)
        }
    }

    private func flash(_ token: Int, remaining: Int) {
        guard remaining > 0 else { return lightning(token) }
        lamp.send(Frame.rgb(255, 255, 255))
        after(Double.random(in: 0.04...0.1), token) {
            self.lamp.send(Frame.rgb(8, 12, 55))
            self.after(Double.random(in: 0.06...0.2), token) { self.flash(token, remaining: remaining - 1) }
        }
    }

    /// Lub-dub: a strong and a weaker red pulse, each fading in two steps, then a rest.
    private func heartbeat(_ token: Int) {
        onCue?("beat", 1)
        let steps = [255, 150].flatMap { peak in [(peak, 0.07), (peak * 2 / 5, 0.07), (40, 0.12)] }
        pulse(token, steps[...])
    }

    private func pulse(_ token: Int, _ steps: ArraySlice<(Int, Double)>) {
        guard let (red, hold) = steps.first else { return after(0.6 * pace, token) { self.heartbeat(token) } }
        lamp.send(Frame.rgb(red, 0, 0))
        after(hold, token) { self.pulse(token, steps.dropFirst()) }
    }

    /// Swirls between violet and cyan, with a bright surge now and then.
    private func portal(_ token: Int, phase: Double) {
        if Double.random(in: 0..<1) < 0.012 {
            onCue?("surge", 1)
            lamp.send(Frame.rgb(220, 200, 255))
            return after(0.08, token) { self.portal(token, phase: phase) }
        }
        let k = (sin(phase) + 1) / 2
        lamp.send(Frame.rgb(Int(150 * (1 - k)), Int(200 * k), 255))
        after(0.1, token) { self.portal(token, phase: phase + 0.1 / self.pace) }
    }
}

private func clamp(_ value: Int, _ lo: Int, _ hi: Int) -> Int { max(lo, min(hi, value)) }
