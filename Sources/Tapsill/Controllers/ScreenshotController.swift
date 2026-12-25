import AppKit
import Observation
import Vision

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

    /// Copies one screenshot, or adds it to the collection. `added` gets the new total.
    func capture(selectingArea: Bool, collecting: Bool, added: @escaping (Int) -> Void) -> Bool {
        guard collecting else { return run(selectingArea ? ["-i", "-c"] : ["-c"]) }
        return capture(selectingArea: selectingArea) { file in
            guard let shot = Shot(file) else { return }
            self.add(shot)
            added(self.collected.count)
        }
    }

    /// Copies the words in an area. `reading` is called once the area is chosen; `finished` gets the text, or nil if none was found.
    func captureText(reading: @escaping () -> Void, finished: @escaping (String?) -> Void) -> Bool {
        capture(selectingArea: true) { file in
            reading()
            Task {
                let text = await Self.text(in: file)
                try? FileManager.default.removeItem(at: file)
                if let text {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }
                finished(text)
            }
        }
    }

    /// Recognized on this Mac by Apple's Vision framework; the picture never leaves it.
    nonisolated static func text(in file: URL) async -> String? {
        await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.automaticallyDetectsLanguage = true
            try? VNImageRequestHandler(url: file).perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            return lines.isEmpty ? nil : lines.joined(separator: "\n")
        }.value
    }

    /// `finished` isn't called when the user presses Escape.
    private func capture(selectingArea: Bool, finished: @escaping (URL) -> Void) -> Bool {
        let file = Self.folder.appending(path: "Screenshot \(UUID().uuidString).png")
        guard (try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)) != nil else { return false }
        return run(selectingArea ? ["-i", file.path] : [file.path]) {
            if FileManager.default.fileExists(atPath: file.path) { finished(file) }
        }
    }

    /// Returns false if macOS couldn't start the capture.
    private func run(_ arguments: [String], finished: @escaping () -> Void = {}) -> Bool {
        if process?.isRunning == true { return true }   // the crosshair is already up
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = arguments
        process.terminationHandler = { _ in DispatchQueue.main.async { MainActor.assumeIsolated(finished) } }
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
