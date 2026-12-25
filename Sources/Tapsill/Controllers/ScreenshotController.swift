import AppKit
import Observation

/// Takes screenshots for the clipboard. When collecting, each new one joins the earlier ones, so a single paste gives them all.
@MainActor @Observable
final class ScreenshotController {
    static let shared = ScreenshotController()

    struct Shot: Identifiable {
        let id: URL
        let thumbnail: NSImage

        init?(_ file: URL) {
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 160] as CFDictionary
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
            id = file
            thumbnail = NSImage(cgImage: image, size: .zero)
        }
    }

    /// Oldest first.
    private(set) var collected: [Shot] = []
    @ObservationIgnored private var process: Process?

    private static let folder = URL.cachesDirectory.appending(path: "com.tapsill.app/Screenshots")
    private static let limit = 20   // the clipboard keeps every image in memory

    /// Returns false if macOS couldn't start the capture. `added` gets the new total; it isn't called when the user presses Escape.
    func capture(selectingArea: Bool, collecting: Bool, added: @escaping (Int) -> Void) -> Bool {
        if process?.isRunning == true { return true }   // the crosshair is already up
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = selectingArea ? ["-i"] : []
        if collecting {
            let file = Self.folder.appending(path: "Screenshot \(UUID().uuidString).png")
            guard (try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)) != nil else { return false }
            process.arguments! += [file.path]
            process.terminationHandler = { _ in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        guard let shot = Shot(file) else { return }
                        self.add(shot)
                        added(self.collected.count)
                    }
                }
            }
        } else {
            process.arguments! += ["-c"]
        }
        self.process = process
        return (try? process.run()) != nil
    }

    private func add(_ shot: Shot) {
        collected.append(shot)
        while collected.count > Self.limit { try? FileManager.default.removeItem(at: collected.removeFirst().id) }
        copyAll()
    }

    func copyAll() { Self.write(collected.map(\.id)) }

    /// Forgets the collection and deletes its files. The clipboard itself is left alone.
    func clear() {
        collected = []
        try? FileManager.default.removeItem(at: Self.folder)
    }

    /// One item per image, each as picture data and as a file, because apps differ in which they accept.
    static func write(_ files: [URL], to pasteboard: NSPasteboard = .general) {
        let items = files.compactMap { file -> NSPasteboardItem? in
            guard let data = try? Data(contentsOf: file) else { return nil }
            let item = NSPasteboardItem()
            item.setData(data, forType: .png)
            item.setString(file.absoluteString, forType: .fileURL)
            return item
        }
        guard !items.isEmpty else { return }
        pasteboard.clearContents()
        pasteboard.writeObjects(items)
    }

    #if DEBUG
    func stage(_ files: [URL]) { collected = files.compactMap(Shot.init) }
    #endif
}
