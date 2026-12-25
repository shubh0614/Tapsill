import Foundation
import TrackpadCore

enum ConfigStore {
    static let url = URL.applicationSupportDirectory.appending(path: "Tapsill/config.json")

    /// Returns the saved settings, plus a message if the file could not be read.
    static func load() -> (Config, problem: String?) {
        guard FileManager.default.fileExists(atPath: url.path) else { return (Config(), nil) }
        do {
            return (try Config(json: Data(contentsOf: url)), nil)
        } catch {
            // Keep the unreadable file: it may be a hand edit with a typo.
            let name = "config-unreadable-\(Int(Date().timeIntervalSince1970)).json"
            do {
                try FileManager.default.moveItem(at: url, to: url.deletingLastPathComponent().appending(path: name))
                return (Config(), "The settings file couldn’t be read, so defaults are in use. Your file was kept as \(name).")
            } catch {
                return (Config(), "The settings file couldn’t be read, so defaults are in use: \(error.localizedDescription)")
            }
        }
    }

    static func save(_ config: Config) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try config.json().write(to: url, options: .atomic)
    }
}
