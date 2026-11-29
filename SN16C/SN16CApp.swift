import SwiftUI

@main
struct SN16CApp: App {
    @State private var model = CalculatorModel()

    var body: some Scene {
        Window("SN-16C", id: "main") {
            CalculatorView(model: model)
                .fixedSize()
        }
        .windowResizability(.contentSize)
    }
}
