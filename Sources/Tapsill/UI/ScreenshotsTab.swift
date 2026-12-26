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
                    Text("Click to copy one, ⌘-click to pick several. The last \(ScreenshotController.limit) are kept until you quit.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Button("Copy All") { screenshots.copyAll() }
                    Button("Clear", action: screenshots.clear)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .task(id: screenshots.inClipboard) {
                while !Task.isCancelled, !screenshots.inClipboard.isEmpty {
                    screenshots.checkClipboard()
                    try? await Task.sleep(for: .seconds(0.5))
                }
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

/// Copies one screenshot, or picks several with ⌘ or ⇧. A tick marks what a paste would give.
struct ScreenshotButton<Content: View>: View {
    let shot: ScreenshotController.Shot
    let cornerRadius: CGFloat
    @ViewBuilder let content: Content
    private var toggleTitle: String { isInClipboard ? "Remove from Clipboard" : "Add to Clipboard" }
    private var isInClipboard: Bool { ScreenshotController.shared.inClipboard.contains(shot.id) }

    var body: some View {
        Button {
            if NSApp.currentEvent?.modifierFlags.isDisjoint(with: [.command, .shift]) == false {
                ScreenshotController.shared.toggle(shot)
            } else {
                ScreenshotController.shared.copy([shot.id])
            }
        } label: {
            content
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(isInClipboard ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.separator), lineWidth: isInClipboard ? 2 : 1)
                }
                .overlay(alignment: .bottomTrailing) {
                    if isInClipboard {
                        Image(systemName: "checkmark.circle.fill").font(.title3)
                            .foregroundStyle(.white, Color.accentColor)
                            .padding(5)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
        }
        .buttonStyle(.plain)
        .help("Click to copy only this one. ⌘-click to add or remove it.")
        .contextMenu {
            Button("Copy Only This One") { ScreenshotController.shared.copy([shot.id]) }
            Button(toggleTitle) { ScreenshotController.shared.toggle(shot) }
        }
        .accessibilityLabel("Copy screenshot from \(shot.taken.formatted(date: .omitted, time: .standard))")
        .accessibilityValue(isInClipboard ? "In the clipboard" : "")
        .accessibilityAction(named: Text(toggleTitle)) { ScreenshotController.shared.toggle(shot) }
    }
}
