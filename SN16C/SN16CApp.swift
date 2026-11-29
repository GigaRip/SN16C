import SwiftUI

@main
struct SN16CApp: App {
    @State private var model = CalculatorModel()

    var body: some Scene {
        Window("SN-16C", id: "main") {
            CalculatorView(model: model)
                .fixedSize()
        }
        // No title bar or window background: the calculator body is the window.
        .windowStyle(.plain)
        .windowResizability(.contentSize)
        .windowBackgroundDragBehavior(.enabled)
    }
}
