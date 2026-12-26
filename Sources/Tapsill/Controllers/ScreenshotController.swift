import AppKit
import Observation
import Vision

/// Takes screenshots for the clipboard and keeps the latest ones, so they can be copied again until Tapsill quits.
/// When collecting, each new one joins the earlier ones, so a single paste gives them all.
@MainActor @Observable
final class ScreenshotController {
    #if DEBUG
    /// The checks press real buttons, which mustn't change this Mac's own clipboard.
    static let shared = ScreenshotController(pasteboard: CommandLine.arguments.contains("--probe") ? NSPasteboard(name: .init("com.tapsill.clicks")) : .general)
    #else
    static let shared = ScreenshotController()
    #endif

    struct Shot: Identifiable {
        let id: URL
        let thumbnail: NSImage
        let taken = Date()

        init?(_ file: URL) {
            guard let image = Self.image(file, maxPixels: 160) else { return nil }
            id = file
            thumbnail = NSImage(cgImage: image, size: .zero)
        }

        static func image(_ file: URL, maxPixels: Int) -> CGImage? {
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: maxPixels] as CFDictionary
            return CGImageSourceCreateWithURL(file as CFURL, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, options) }
        }
    }

    /// Oldest first.
    private(set) var shots: [Shot] = []
    /// The ones a paste would give right now, as of the last check.
    private(set) var inClipboard: Set<URL> = []
    @ObservationIgnored private var marked = -1
    /// How many of the latest shots are pasted together.
    @ObservationIgnored private(set) var setCount = 0
    @ObservationIgnored private let pasteboard: NSPasteboard
    @ObservationIgnored private var process: Process?

    private static let folder = URL.cachesDirectory.appending(path: "com.tapsill.app/Screenshots")
    static let limit = 20   // the clipboard keeps every image in memory

    init(pasteboard: NSPasteboard = .general) { self.pasteboard = pasteboard }

    enum Outcome { case copied, replacedLast, collected(Int) }
    /// Clipboard versions written here, to tell whether something else has been copied since.
    @ObservationIgnored private var lastSingle = -1
    @ObservationIgnored private var lastSet = -1

    /// Copies one screenshot, or adds it to the collection. `finished` isn't called when the user presses Escape.
    func capture(selectingArea: Bool, collecting: Bool, finished: @escaping (Outcome) -> Void) -> Bool {
        capture(selectingArea: selectingArea) { file in
            guard let shot = Shot(file) else { return }
            let replacing = self.pasteboard.changeCount == self.lastSingle
            self.add(shot, collecting: collecting)
            finished(collecting ? .collected(self.setCount) : replacing ? .replacedLast : .copied)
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

    nonisolated static let readTextArgument = "--read-text"

    /// Recognized on this Mac by Apple's Vision framework; the picture never leaves it.
    /// Runs in a short-lived copy of Tapsill, because Vision keeps its memory until the process ends.
    nonisolated static func text(in file: URL) async -> String? {
        await Task.detached(priority: .userInitiated) {
            let process = Process(), output = Pipe()
            process.executableURL = Bundle.main.executableURL
            process.arguments = [readTextArgument, file.path]
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            DispatchQueue.global().asyncAfter(deadline: .now() + 180) { if process.isRunning { process.terminate() } }
            let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            return text.isEmpty ? nil : text
        }.value
    }

    /// The other side of `text(in:)`.
    nonisolated static func printText(in path: String) {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        try? VNImageRequestHandler(url: URL(fileURLWithPath: path)).perform([request])
        let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
        FileHandle.standardOutput.write(Data(lines.joined(separator: "\n").utf8))
    }

    /// `finished` isn't called when the user presses Escape.
    private func capture(selectingArea: Bool, finished: @escaping (URL) -> Void) -> Bool {
        let file = Self.folder.appending(path: "Screenshot \(UUID().uuidString).png")
        guard (try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)) != nil else { return false }
        return run((selectingArea ? ["-i"] : Self.pointerDisplay()) + [file.path]) {
            if FileManager.default.fileExists(atPath: file.path) { finished(file) }
        }
    }

    /// Limits a capture to the display with the pointer. With a single file, macOS would always take the main one.
    static func pointerDisplay() -> [String] {
        var display = CGDirectDisplayID(), count: UInt32 = 0
        guard let pointer = CGEvent(source: nil)?.location,
              CGGetDisplaysWithPoint(pointer, 1, &display, &count) == .success, count > 0 else { return [] }
        let area = CGDisplayBounds(display)
        return ["-R\(Int(area.minX)),\(Int(area.minY)),\(Int(area.width)),\(Int(area.height))"]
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

    func add(_ shot: Shot, collecting: Bool) {
        shots.append(shot)
        while shots.count > Self.limit { try? FileManager.default.removeItem(at: shots.removeFirst().id) }
        guard collecting else {
            setCount = 0
            // Only the picture: with a file too, some apps would paste its path.
            guard let data = try? Data(contentsOf: shot.id) else { return }
            pasteboard.clearContents()
            pasteboard.setData(data, forType: .png)
            lastSingle = pasteboard.changeCount
            mark([shot.id])
            return
        }
        setCount += 1
        // Usually the rest of the set is still in the clipboard, so only the new one has to be sent.
        if setCount <= Self.limit, setCount > 1, pasteboard.changeCount == lastSet,
           let item = Self.item(shot.id), pasteboard.writeObjects([item]) { return mark(shots.suffix(setCount).map(\.id)) }
        setCount = min(setCount, Self.limit)
        copySet()
    }

    /// Everything kept becomes the set, so when collecting, the next one joins it.
    func copyAll() {
        setCount = shots.count
        copySet()
    }

    private func copySet() {
        copy(shots.suffix(setCount).map(\.id))
        lastSet = pasteboard.changeCount
    }

    func copy(_ files: [URL]) {
        if Self.write(files, to: pasteboard) { mark(files) }
    }

    /// Adds one to those in the clipboard, or takes it out. They paste oldest first.
    func toggle(_ shot: Shot) {
        checkClipboard()   // never adds to, or empties, what another app copied
        let chosen = inClipboard.symmetricDifference([shot.id])
        if chosen.isEmpty {
            pasteboard.clearContents()
            mark([])
        } else {
            copy(shots.map(\.id).filter(chosen.contains))
        }
    }

    private func mark(_ files: [URL]) {
        inClipboard = Set(files)
        marked = pasteboard.changeCount
    }

    /// Something else may have been copied since; macOS sends no notification about that.
    func checkClipboard() {
        if !inClipboard.isEmpty, pasteboard.changeCount != marked { inClipboard = [] }
    }

    /// The next collected screenshot starts a new set.
    func endSet() { setCount = 0 }

    /// Forgets the screenshots and deletes their files. The clipboard itself is left alone.
    func clear() {
        shots = []
        inClipboard = []
        setCount = 0
        try? FileManager.default.removeItem(at: Self.folder)
    }

    /// One item per image, each as picture data and as a file, because apps differ in which they accept.
    @discardableResult
    static func write(_ files: [URL], to pasteboard: NSPasteboard) -> Bool {
        let items = files.compactMap(item)
        guard !items.isEmpty else { return false }
        pasteboard.clearContents()
        return pasteboard.writeObjects(items)
    }

    private static func item(_ file: URL) -> NSPasteboardItem? {
        guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return nil }
        let item = NSPasteboardItem()
        item.setData(data, forType: .png)
        item.setString(file.absoluteString, forType: .fileURL)
        return item
    }

    #if DEBUG
    func stage(_ files: [URL]) { shots = files.compactMap(Shot.init) }
    /// Shows ticks without touching the clipboard.
    func stageCopied(_ count: Int) { mark(shots.suffix(count).map(\.id)) }
    #endif
}
