import AppKit
import Observation

/// Owns the calculator state, persists it (continuous memory), and times out transient displays.
@Observable
final class CalculatorModel {
    private static let storageKey = "calculatorState"

    private(set) var calculator: Calculator
    private var transientTask: Task<Void, Never>?

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode(Calculator.self, from: data) {
            calculator = saved
            calculator.transient = nil
        } else {
            calculator = Calculator()
        }
    }

    func press(_ key: Key) {
        if !calculator.press(key) { NSSound.beep() }
        save()

        // SHOW / STATUS / MEM stay up briefly, standing in for holding the key down.
        transientTask?.cancel()
        if calculator.transient != nil {
            transientTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled else { return }
                self?.calculator.transient = nil
            }
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(calculator) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
