import SwiftUI

@main
enum Main {
    static func main() {
        let arguments = CommandLine.arguments
        if arguments.count == 3, arguments[1] == ScreenshotController.readTextArgument {
            return ScreenshotController.printText(in: arguments[2])
        }
        TapsillApp.main()
    }
}

struct TapsillApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    private let state = AppState.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarView().environment(state)
        } label: {
            (state.micMuted ? Image(systemName: "mic.slash.fill") : Image(nsImage: MenuBarIcon.image))
                .opacity(state.isActive || state.micMuted ? 1 : 0.4)
                .accessibilityLabel(state.micMuted ? "Tapsill, microphone muted" : "Tapsill")
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if DebugTools.runIfRequested() { return }
        #endif
        // macOS may otherwise quit an app that has no windows open.
        ProcessInfo.processInfo.disableAutomaticTermination("Menu bar app")
        AppState.shared.start()
        AppState.shared.turnOnLaunchAtLoginOnce()
        // macOS quits and reopens an app that was just given Screen Recording. Without a window, it would seem to have closed.
        let quit = UserDefaults.standard.object(forKey: Self.lastQuit) as? Date
        let reopened = quit.map { (0..<15).contains(-$0.timeIntervalSinceNow) } ?? false
        if reopened || !Permissions.accessibility { PreferencesWindow.show(.general) }
    }

    private static let lastQuit = "lastQuit"

    func applicationWillTerminate(_ notification: Notification) {
        AppState.shared.stop()
        UserDefaults.standard.set(Date(), forKey: Self.lastQuit)
    }

    /// Opening the app again from Finder is a natural way to look for its settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        PreferencesWindow.show()
        return false
    }
}
