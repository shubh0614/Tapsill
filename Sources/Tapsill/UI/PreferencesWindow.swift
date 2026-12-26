import SwiftUI

/// The settings window. Its contents are rebuilt each time it opens and released when it closes, to keep the idle footprint small.
/// The window itself is reused, because AppKit never lets go of a closed one.
@MainActor
final class PreferencesWindow: NSObject, NSWindowDelegate {
    enum Tab: String, CaseIterable {
        case map = "Trackpad", gestures = "Gestures", feel = "Safety & Feel", apps = "Apps", screenshots = "Screenshots", general = "General", tutorial = "Tutorial"

        var symbol: String {
            switch self {
            case .map: "rectangle.and.hand.point.up.left"
            case .gestures: "hand.tap"
            case .feel: "slider.horizontal.3"
            case .apps: "square.grid.2x2"
            case .screenshots: "photo.on.rectangle"
            case .general: "gearshape"
            case .tutorial: "graduationcap"
            }
        }

        @MainActor @ViewBuilder var view: some View {
            switch self {
            case .map: MapTab()
            case .gestures: GesturesTab()
            case .feel: FeelTab()
            case .apps: AppsTab()
            case .screenshots: ScreenshotsTab()
            case .general: GeneralTab()
            case .tutorial: TutorialTab()
            }
        }
    }

    static let size = CGSize(width: 600, height: 640)
    private static let shared = PreferencesWindow()
    private lazy var window: NSWindow = {
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: Self.size), styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: true)
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.delegate = self
        return window
    }()
    private var tabs: NSTabViewController?

    static func show(_ tab: Tab? = nil) {
        shared.open()
        if let tab, let index = Tab.allCases.firstIndex(of: tab) { shared.tabs?.selectedTabViewItemIndex = index }
    }

    static func makeTabs() -> NSTabViewController {
        let tabs = NSTabViewController()
        tabs.tabStyle = .toolbar
        for tab in Tab.allCases {
            let host = NSHostingController(rootView: tab.view.environment(AppState.shared)
                .frame(width: size.width, height: size.height))
            host.title = tab.rawValue
            host.preferredContentSize = size   // the tab controller sizes the window from this
            let item = NSTabViewItem(viewController: host)
            item.label = tab.rawValue
            item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: nil)
            tabs.addTabViewItem(item)
        }
        return tabs
    }

    private func open() {
        if tabs == nil {
            let tabs = Self.makeTabs()
            window.contentViewController = tabs
            window.setContentSize(Self.size)
            window.center()
            self.tabs = tabs
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowDidBecomeKey(_ notification: Notification) { AppState.shared.refreshPermissions() }

    func windowWillClose(_ notification: Notification) {
        TouchMonitor.shared.isLive = false
        // Otherwise the tutorial's animation would keep running out of sight.
        tabs = nil
        window.contentViewController = nil
        window.toolbar = nil
    }
}
