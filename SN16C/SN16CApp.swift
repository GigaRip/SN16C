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

/// A borderless window has no shadow by default. This turns the system shadow on;
/// macOS shapes it to the opaque content, so it follows the calculator's rounded corners.
private struct WindowShadow: NSViewRepresentable {
    final class Probe: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            window.hasShadow = true
            // Recompute once the content has drawn, so the shadow matches its outline.
            DispatchQueue.main.async { window.invalidateShadow() }
        }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ nsView: Probe, context: Context) {}
}
