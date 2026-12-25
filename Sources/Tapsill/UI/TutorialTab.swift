import SwiftUI

struct TutorialTab: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var windowState
    @State var selection = Lesson.key
    @State private var started = Date()
    @State private var done: Set<Lesson> = []

    private static let duration = 3.6

    var body: some View {
        HStack(spacing: 0) {
            ScrollViewReader { list in
            List(selection: Binding(get: { selection }, set: { if let lesson = $0 { selection = lesson } } as (Lesson?) -> Void)) {
                ForEach(Lesson.sections, id: \.title) { section in
                    Section(section.title) {
                        ForEach(section.lessons, id: \.self) { row($0) }
                    }
                }
            }
            .listStyle(.sidebar)
            .frame(width: 204)
            .onChange(of: selection) { list.scrollTo(selection) }   // Next can move past the visible rows
            }
            Divider()
            detail
        }
        .onChange(of: selection) { started = Date() }
        .onChange(of: state.lastGesture?.time) {
            guard let lesson = state.lastGesture?.lesson, lesson == selection, done.insert(lesson).inserted else { return }
            AccessibilityNotification.Announcement("That worked").post()
        }
    }

    private func row(_ lesson: Lesson) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 1) {
                Text(lesson.title(state.config)).lineLimit(1)
                Text(lesson.place).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        } icon: {
            Image(systemName: lesson.symbol(state.config)).imageScale(.small).frame(width: 20)
        }
        .help(lesson.title(state.config))
        .tag(lesson)
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Stops when the window isn't in use, to save power. With Reduce Motion it stays on one telling frame.
            TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || windowState != .key)) { time in
                let elapsed = max(time.date.timeIntervalSince(started), 0)
                LessonDemo(lesson: selection, config: state.config,
                           progress: reduceMotion || windowState != .key ? LessonDemo.still(selection) : elapsed.truncatingRemainder(dividingBy: Self.duration) / Self.duration)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(selection.title(state.config)).font(.title2.weight(.semibold))
                Text(selection.steps(state.config)).fixedSize(horizontal: false, vertical: true)
                if let limits = selection.limits(state.config) {
                    Text(limits).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            obstacle

            Spacer(minLength: 0)
            HStack {
                Button("Previous") { move(-1) }.disabled(selection == Lesson.all.first)
                Spacer()
                Button("Next") { move(1) }.disabled(selection == Lesson.all.last).keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private var obstacle: some View {
        switch selection.obstacle(state.config) {
        case .switchedOff(let toggle):
            notice("This gesture is turned off.") {
                Button("Turn On") { state.config.gestures[keyPath: toggle] = true }
            }
        case .noAction:
            notice("Nothing is assigned here yet.") {
                Button("Choose an Action…") {
                    if case .edge = selection { PreferencesWindow.show(.map) } else if case .corner = selection { PreferencesWindow.show(.map) } else if selection == .talk { PreferencesWindow.show(.map) } else { PreferencesWindow.show(.gestures) }
                }
            }
        case .needsKey:
            notice("This gesture needs an activation key.") {
                Button("Choose a Key…") { PreferencesWindow.show(.feel) }
            }
        case nil:
            if selection == .key {
                EmptyView()
            } else if selection == .collect, !state.config.collectScreenshots {
                notice("This is turned off.") {
                    Button("Turn On") { state.config.collectScreenshots = true }
                }
            } else if [.collect, .copyText].contains(selection), !state.hasScreenRecording {
                notice("This needs Screen Recording access.") {
                    Button("Set Up…") { PreferencesWindow.show(.general) }
                }
            } else if !state.hasAccessibility, selection.needsAccessibility(state.config) {
                notice("This gesture needs Accessibility access.") {
                    Button("Set Up…") { PreferencesWindow.show(.general) }
                }
            } else if selection == .shortcuts {
                Button("Choose an Area…") { PreferencesWindow.show(.map) }
            } else if done.contains(selection) {
                Label("That worked", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                if selection == .copyText {
                    Button("Try It Now") { state.perform(.screenshotText) }
                } else {
                    Label("Try it now on your trackpad", systemImage: "hand.point.up.left").foregroundStyle(.secondary)
                }
            }
        }
    }

    private func notice(_ text: String, @ViewBuilder button: () -> some View) -> some View {
        HStack {
            Label(text, systemImage: "info.circle").fixedSize(horizontal: false, vertical: true)
            Spacer()
            button()
        }
    }

    private func move(_ step: Int) {
        guard let index = Lesson.all.firstIndex(of: selection), Lesson.all.indices.contains(index + step) else { return }
        selection = Lesson.all[index + step]
    }
}
