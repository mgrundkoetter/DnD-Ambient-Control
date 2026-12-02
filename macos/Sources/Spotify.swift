import AppKit

/// Plays scene playlists in the Spotify desktop app over AppleScript.
/// Scripts run on a serial queue, so a slow Spotify launch or the first permission prompt never blocks the window.
final class Spotify {
    static let bundleID = "com.spotify.client"

    enum Failure: String, Error {
        case notInstalled, denied, failed
    }

    private let queue = DispatchQueue(label: "spotify")

    // Only what this app started gets paused or turned down. Accessed on `queue`.

    private var current: String?

    /// Request from the page: `{play: uri, volume}`, `{stop: true}`, `{pause: true}`, `{resume: true, volume}` or `{volume}`.
    /// Calls back on the main thread.
    func handle(_ body: [String: Any], done: @escaping (Failure?) -> Void) {
        queue.async {
            var failure: Failure?
            do {
                if let uri = body["play"] as? String {
                    try self.play(uri, volume: body["volume"] as? Int)
                } else if body["stop"] != nil {
                    try self.stop()
                } else if body["pause"] != nil {
                    if self.current != nil, self.isRunning { try self.run("pause") }
                } else if body["resume"] != nil, let uri = self.current {
                    try self.resume(uri, volume: body["volume"] as? Int)
                } else if let volume = body["volume"] as? Int, self.current != nil {
                    try self.run("set sound volume to \(volume)")
                }
            } catch {
                failure = error as? Failure ?? .failed
            }
            DispatchQueue.main.async { done(failure) }
        }
    }

    private func play(_ uri: String, volume: Int?) throws {
        guard uri.range(of: #"^spotify:(playlist|album|track|artist):[A-Za-z0-9]+$"#, options: .regularExpression) != nil
        else { throw Failure.failed }
        try launch()
        if let volume { try run("set sound volume to \(volume)") }
        if uri == current, try run("player state as string") == "playing" { return }

        // Right after launch Spotify ignores play commands until its session is up, so retry briefly.

        for _ in 0..<5 {
            try run("play track \"\(uri)\"")
            Thread.sleep(forTimeInterval: 1)
            if try run("player state as string") == "playing" { break }
        }
        current = uri
    }

    /// Continues where it paused; if Spotify was quit meanwhile, the playlist starts over.
    private func resume(_ uri: String, volume: Int?) throws {
        guard isRunning else { return try play(uri, volume: volume) }
        if let volume { try run("set sound volume to \(volume)") }
        try run("play")
    }

    private func stop() throws {
        guard current != nil else { return }
        current = nil
        if isRunning { try run("pause") }
    }

    private var isRunning: Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: Self.bundleID).isEmpty
    }

    private func launch() throws {
        if isRunning { return }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: Self.bundleID)
        else { throw Failure.notInstalled }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        NSWorkspace.shared.openApplication(at: url, configuration: config)
        for _ in 0..<20 where !isRunning { Thread.sleep(forTimeInterval: 0.5) }
        Thread.sleep(forTimeInterval: 2)
    }

    @discardableResult
    private func run(_ command: String) throws -> String {
        var error: NSDictionary?
        let script = NSAppleScript(source: "tell application id \"\(Self.bundleID)\" to \(command)")!
        let result = script.executeAndReturnError(&error)
        if let error {
            throw (error[NSAppleScript.errorNumber] as? Int) == -1743 ? Failure.denied : Failure.failed
        }
        return result.stringValue ?? ""
    }
}
