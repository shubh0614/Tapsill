import SwiftUI

/// The latest screenshots, large enough to tell apart. The window stays open while pasting them elsewhere one by one.
struct ScreenshotsTab: View {
    @Environment(AppState.self) private var state
    private let screenshots = ScreenshotController.shared

    var body: some View {
        if screenshots.shots.isEmpty {
            ContentUnavailableView("No Screenshots Yet", systemImage: "photo.on.rectangle", description: Text(hint))
        } else {
            VStack(spacing: 0) {
                ScrollView {
                    LazyVGrid(columns: [GridItem(spacing: 16), GridItem()], spacing: 16) {
                        ForEach(screenshots.shots.reversed()) { shot in
                            VStack(spacing: 6) {
                                ScreenshotButton(shot: shot, cornerRadius: 8) { LargeThumbnail(shot: shot) }
                                Text(shot.taken, style: .time).font(.subheadline).foregroundStyle(.secondary).accessibilityHidden(true)
                            }
                        }
                    }
                    .padding(20)
                }
                Divider()
                HStack {
                    Text("Click one to copy it. The last \(ScreenshotController.limit) are kept until you quit Tapsill.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Button("Copy All") { screenshots.copyAll() }
                    Button("Clear", action: screenshots.clear)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
    }

    private var hint: String {
        let corner = Lesson.corner(for: .screenshotAreaToClipboard, state.config)
        return "Take one from Tapsill’s menu\(corner.map { " or with the \($0.title.lowercased()) of the trackpad" } ?? ""). The last \(ScreenshotController.limit) stay here to copy again until you quit Tapsill."
    }
}

private struct LargeThumbnail: View {
    let shot: ScreenshotController.Shot
    @State private var image: CGImage?

    var body: some View {
        // The small one stands in while the file is read.
        (image.map { Image(decorative: $0, scale: 1) } ?? Image(nsImage: shot.thumbnail))
            .resizable().scaledToFit()
            .frame(maxWidth: .infinity).frame(height: 170)
            .background(.quaternary.opacity(0.5))
            .task {
                let file = shot.id
                image = await Task.detached { ScreenshotController.Shot.image(file, maxPixels: 560) }.value
            }
    }
}

/// Copies one screenshot, and shows for a moment that it did.
struct ScreenshotButton<Content: View>: View {
    let shot: ScreenshotController.Shot
    let cornerRadius: CGFloat
    @ViewBuilder let content: Content
    @State private var copies = 0
    @State private var justCopied = false

    var body: some View {
        Button {
            ScreenshotController.write([shot.id])
            copies += 1
        } label: {
            content
                .overlay {
                    if justCopied {
                        Image(systemName: "checkmark.circle.fill").font(.title2)
                            .foregroundStyle(.white, Color.accentColor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(.black.opacity(0.35))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(.separator))
                .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
        .buttonStyle(.plain)
        .help("Copy only this one")
        .accessibilityLabel("Copy screenshot from \(shot.taken.formatted(date: .omitted, time: .standard))")
        .accessibilityValue(justCopied ? "Copied" : "")
        .task(id: copies) {
            guard copies > 0 else { return }
            justCopied = true
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { justCopied = false }
        }
    }
}
