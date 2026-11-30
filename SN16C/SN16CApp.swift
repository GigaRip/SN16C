import SwiftUI

/// Quits the app when its only window goes away.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

@main
struct SN16CApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = CalculatorModel()

    var body: some Scene {
        Window("SN-16C", id: "main") {
            CalculatorView(model: model)
                .fixedSize()
                .background(WindowShadow())
        }
        // No title bar or window background: the calculator body is the window.
        .windowStyle(.plain)
        .windowResizability(.contentSize)
        .windowBackgroundDragBehavior(.enabled)
    }
}
