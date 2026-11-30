// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import AppKit
import Observation

/// Owns the calculator state, persists it (continuous memory), and times out transient displays.
@Observable
final class CalculatorModel {
    private static let storageKey = "calculatorState"

    private(set) var calculator: Calculator
    private var transientTask: Task<Void, Never>?
    private var runTask: Task<Void, Never>?
    /// False during the dark half of the "running" flash.
    private var runningShown = true

    private static let flashInterval = 0.3

    /// What the display shows: the calculator's own LCD, with "running" blinking while a program runs.
    var lcd: LCD {
        var lcd = calculator.lcd
        if calculator.running, calculator.error == nil, !runningShown {
            lcd.cells = [LCD.Cell](repeating: LCD.Cell(), count: LCD.cellCount)
        }
        return lcd
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode(Calculator.self, from: data) {
            calculator = saved
            calculator.transient = nil
            // Like the real machine, it always wakes up in Run mode with nothing running.
            calculator.programMode = false
            calculator.running = false
            calculator.entryKeys = []
        } else {
            calculator = Calculator()
        }
    }

    /// A model showing a given state, without loading the saved one. Used for rendering screenshots.
    init(calculator: Calculator) {
        self.calculator = calculator
    }

    func press(_ key: Key) {
        if !calculator.press(key) { NSSound.beep() }
        save()
        runProgramIfNeeded()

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

    /// Steps a running program in small batches so the display stays live and any key can stop it.
    private func runProgramIfNeeded() {
        runTask?.cancel()
        guard calculator.running else { return }
        runningShown = true
        let started = Date()
        runTask = Task { @MainActor [weak self] in
            while let self, self.calculator.running, !Task.isCancelled {
                let phase = Int(Date().timeIntervalSince(started) / Self.flashInterval)
                if self.runningShown != phase.isMultiple(of: 2) { self.runningShown.toggle() }
                for _ in 0..<25 where self.calculator.running && !self.calculator.pausing {
                    self.calculator.step()
                }
                if self.calculator.pausing {
                    // PSE: show X for about a second.
                    self.calculator.running = false
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    self.calculator.pausing = false
                    self.calculator.running = true
                } else {
                    try? await Task.sleep(for: .milliseconds(15))
                }
            }
            self?.save()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(calculator) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }
}
