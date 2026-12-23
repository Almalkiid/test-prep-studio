import SwiftUI

@main
struct TestPrepStudioApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            BookReader { _ in RootView() }
                .tint(Palette.accentInk)
                .environment(model)
                .onChange(of: phase) { _, now in if now == .active { model.wake() } }
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in model.wake() }
        }
    }
}
