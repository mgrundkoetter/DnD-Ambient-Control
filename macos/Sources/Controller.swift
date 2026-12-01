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

// MARK: - Catalog

struct EffectItem: Encodable {
    let code: Int
    let name: String

    func encode(to encoder: Encoder) throws {
        var c = encoder.unkeyedContainer()
        try c.encode(code)
        try c.encode(name)
    }
}

struct EffectGroup: Encodable {
    let group: String
    let items: [EffectItem]
}

let effects: [EffectGroup] = [
    ("Sprung", [(0x87, "RGB"), (0x88, "7 Farben")]),
    ("Verlauf", [(0x89, "RGB"), (0x8A, "7 Farben"), (0x92, "Rot ↔ Grün"), (0x93, "Rot ↔ Blau"), (0x94, "Grün ↔ Blau")]),
    ("Pulsieren", [(0x8B, "Rot"), (0x8C, "Grün"), (0x8D, "Blau"), (0x8E, "Gelb"), (0x8F, "Cyan"), (0x90, "Magenta"), (0x91, "Weiß")]),
    ("Strobe", [(0x95, "7 Farben"), (0x96, "Rot"), (0x97, "Grün"), (0x98, "Blau"), (0x99, "Gelb"), (0x9A, "Cyan"), (0x9B, "Magenta"), (0x9C, "Weiß")]),
].map { group, items in EffectGroup(group: group, items: items.map { EffectItem(code: $0.0, name: $0.1) }) }

/// Ordered, because the UI lists them in this order.
let ambiences: KeyValuePairs = ["fire": "Kaminfeuer", "candle": "Kerzenschein", "lightning": "Gewitter"]

let builtinScenes: [Scene] = [
    ("taverne", "Taverne", Command(kind: "white", white: [100, 35], brightness: 70)),
    ("kamin", "Kaminfeuer", Command(kind: "ambience", speed: 50, brightness: 80, ambience: "fire")),
    ("kerzen", "Kerzenschein", Command(kind: "ambience", speed: 40, brightness: 45, ambience: "candle")),
    ("tag", "Tageslicht", Command(kind: "white", white: [20, 100], brightness: 100)),
    ("wald", "Wald", Command(kind: "color", rgb: [40, 160, 20], brightness: 55)),
    ("dungeon", "Dungeon", Command(kind: "color", rgb: [20, 30, 110], brightness: 25)),
    ("unterwasser", "Unterwasser", Command(kind: "effect", effect: 0x94, speed: 20, brightness: 60)),
    ("magie", "Arkane Magie", Command(kind: "effect", effect: 0x90, speed: 35, brightness: 70)),
    ("gift", "Gift & Untote", Command(kind: "color", rgb: [90, 255, 0], brightness: 40)),
    ("gewitter", "Gewitter", Command(kind: "ambience", speed: 50, brightness: 100, ambience: "lightning")),
    ("kampf", "Kampf", Command(kind: "effect", effect: 0x8B, speed: 65, brightness: 100)),
    ("boss", "Bosskampf", Command(kind: "effect", effect: 0x93, speed: 80, brightness: 100)),
].map { id, name, state in
    var state = state
    state.sound = id
    return Scene(id: id, name: name, builtin: true, state: state)
}

struct Snapshot: Encodable {
    let state: LampState
    let connected: Bool
    let scenes: [Scene]
    let effects: [EffectGroup]
    let ambiences: OrderedNames

    struct OrderedNames: Encodable {
        let pairs: KeyValuePairs<String, String>

        struct Key: CodingKey {
            var stringValue: String
            var intValue: Int? { nil }
            init(stringValue: String) { self.stringValue = stringValue }
            init?(intValue: Int) { nil }
        }

        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Key.self)
            for (key, name) in pairs { try c.encode(name, forKey: Key(stringValue: key)) }
        }
    }
}

// MARK: - Controller

/// Owns lamp state and scenes. Runs on the main thread.
final class Controller {
    let lamp = LampConnection()
    var onFlash: ((Int) -> Void)?  // lightning flash starts, with the number of flashes in the burst
    private(set) var state = LampState()
    private var scenes: [Scene]
    private var ambienceToken = 0

    private static let scenesFile: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Lampen", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("scenes.json")
    }()

    init() {
        let own = (try? Data(contentsOf: Self.scenesFile))
            .flatMap { try? JSONDecoder().decode([Scene].self, from: $0) } ?? []
        scenes = builtinScenes + own
        lamp.connect()
    }

    var snapshot: Snapshot {
        Snapshot(state: state, connected: lamp.connected, scenes: scenes,
                 effects: effects, ambiences: .init(pairs: ambiences))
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
    }

    private func saveScenes() {
        let own = scenes.filter { $0.builtin != true }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        try? encoder.encode(own).write(to: Self.scenesFile)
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

        if let name = req.ambience, ambiences.contains(where: { $0.key == name }) {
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
        case "fire": flicker(token, green: 45...110, intensity: 0.45...1.0, delay: 0.05...0.15)
        case "candle": flicker(token, green: 85...120, intensity: 0.75...1.0, delay: 0.12...0.35)
        default: lightning(token)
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
            self.onFlash?(flashes)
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
}

private func clamp(_ value: Int, _ lo: Int, _ hi: Int) -> Int { max(lo, min(hi, value)) }
