// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// Keystroke programming: program memory, editing, and execution.
extension Calculator {
    static let programCapacity = 203

    // MARK: - Memory allocation

    /// Program lines take memory from the storage registers seven bytes at a time.
    private var allocatedProgramBytes: Int { (program.count + 6) / 7 * 7 }

    /// Storage registers that fit in the memory left over, at the current word size.
    var availableRegisters: Int {
        let registerBits = (wordSize + 3) / 4 * 4
        return (Calculator.programCapacity - allocatedProgramBytes) * 8 / registerBits
    }

    /// The MEM display: lines left before the next allocation, and registers available.
    var memoryText: String {
        let linesLeft = allocatedProgramBytes - program.count
        return "P-\(linesLeft) r-\(String(format: "%03d", availableRegisters))"
    }

    // MARK: - Program mode: keying in and editing

    private enum Parse {
        case incomplete
        case invalid
        case error(Int)
        case instruction
        case action(EditAction)
    }

    private enum EditAction {
        case toggleMode, stepForward, stepBack, deleteLine, clearProgram, clearPrefix, showMemory
        case gotoLine(Int)
    }

    /// Decides whether the keys pressed so far form a whole instruction, a
    /// nonprogrammable editing function, or the start of something longer.
    private static func classify(_ keys: [Key]) -> Parse {
        let first = keys[0]
        if first == .shiftF || first == .shiftG {
            guard keys.count >= 2 else { return .incomplete }
            let key = keys[1]
            let argument = keys.count > 2 ? keys[2] : nil

            /// For functions that take one digit no larger than `limit`.
            func digitArgument(upTo limit: Int, allowDot: Bool = false) -> Parse {
                guard let argument else { return .incomplete }
                if allowDot, argument == .dot { return .instruction }
                guard let digit = argument.digit else { return .invalid }
                if limit < 10, digit > 9 { return .invalid }
                return digit <= limit ? .instruction : .error(1)
            }

            if first == .shiftF {
                switch key {
                case .enter: return digitArgument(upTo: 7)  // WINDOW
                case .rcl:  // FLOAT
                    if let digit = argument?.digit, digit > 9 { return .error(1) }
                    return digitArgument(upTo: 9, allowDot: true)
                case .rollDown: return .action(.clearProgram)
                case .bsp: return .action(.clearPrefix)
                case .d0: return .action(.showMemory)
                case .rs, .sst, .on: return .invalid
                default: return .instruction
                }
            }
            switch key {
            case .gto: return digitArgument(upTo: 15)  // LBL
            case .d4, .d5, .d6: return digitArgument(upTo: 5)  // SF, CF, F?
            case .rs: return .action(.toggleMode)
            case .sst: return .action(.stepBack)
            case .on: return .invalid
            default: return .instruction
            }
        }

        switch first {
        case .sto, .rcl:
            guard keys.count >= 2 else { return .incomplete }
            if keys[1] == .dot {
                guard keys.count >= 3 else { return .incomplete }
                return keys[2].digit != nil ? .instruction : .invalid
            }
            return keys[1].digit != nil || keys[1] == .rs || keys[1] == .sst ? .instruction : .invalid
        case .gsb, .gto:
            guard keys.count >= 2 else { return .incomplete }
            if first == .gto, keys[1] == .dot {  // GTO . nnn
                var line = 0
                for key in keys.dropFirst(2) {
                    guard let digit = key.digit, digit <= 9 else { return .invalid }
                    line = line * 10 + digit
                }
                return keys.count == 5 ? .action(.gotoLine(line)) : .incomplete
            }
            return keys[1].digit != nil || keys[1] == .sst ? .instruction : .invalid
        case .sst: return .action(.stepForward)
        case .bsp: return .action(.deleteLine)
        default: return .instruction
        }
    }

    mutating func programPress(_ key: Key) -> Bool {
        if key == .shiftF || key == .shiftG {
            entryKeys = [key]
            prefix = key == .shiftF ? .f : .g
            return true
        }
        entryKeys.append(key)
        prefix = .none
        let keys = entryKeys

        switch Self.classify(keys) {
        case .incomplete:
            return true
        case .invalid:
            entryKeys = []
            return false
        case .error(let code):
            entryKeys = []
            error = code
        case .instruction:
            entryKeys = []
            guard program.count < Calculator.programCapacity else {
                error = 4
                return true
            }
            // New lines go in after the one on display, which then becomes the new line.
            program.insert(Instruction(keys: keys), at: pc)
            pc += 1
        case .action(let action):
            entryKeys = []
            switch action {
            case .toggleMode: programMode = false
            case .stepForward: pc = pc >= program.count ? 0 : pc + 1
            case .stepBack: pc = pc == 0 ? program.count : pc - 1
            case .deleteLine:
                if pc > 0 {
                    program.remove(at: pc - 1)
                    pc -= 1
                }
            case .clearProgram:
                program = []
                pc = 0
                returnStack = []
            case .clearPrefix: break
            case .showMemory: transient = .text(memoryText)
            case .gotoLine(let line):
                if line <= program.count { pc = line } else { error = 4 }
            }
        }
        return true
    }

    // MARK: - Execution

    /// Runs the program until it stops. The app steps the program itself so it
    /// can show progress; this is for tests and anything else that wants the result.
    mutating func run(maxSteps: Int = 1_000_000) {
        var steps = 0
        while running, steps < maxSteps {
            step()
            steps += 1
        }
    }

    /// Executes the instruction on the current line and moves to the next.
    mutating func step() {
        pausing = false
        if pc == 0 { pc = 1 }
        guard pc <= program.count else {  // the end of memory acts as RTN
            returnFromSubroutine()
            return
        }
        let line = pc
        pc += 1
        do {
            try execute(program[line - 1])
        } catch let failure as CalcError {
            error = failure.code
        } catch {}
        if error != nil {
            // Stop on the line that failed so it can be inspected in Program mode.
            pc = line
            running = false
            entering = false
        }
    }

    private mutating func returnFromSubroutine() {
        if let line = returnStack.popLast() {
            pc = line
        } else {
            pc = 0
            running = false
        }
    }

    private mutating func execute(_ instruction: Instruction) throws {
        let keys = instruction.keys
        let second = keys.count > 1 ? keys[1] : nil

        switch (keys[0], second) {
        case (.rs, _):
            finish()
            running = false
        case (.gto, let target?):
            guard let label = try labelNumber(for: target) else { return }
            finish()
            pc = try findLabel(label, from: pc)
        case (.gsb, let target?):
            guard let label = try labelNumber(for: target) else { return }
            guard returnStack.count < 4 else { throw CalcError(code: 5) }
            finish()
            let line = try findLabel(label, from: pc)
            returnStack.append(pc)
            pc = line
        case (.shiftG, .gsb):  // RTN
            finish()
            returnFromSubroutine()
        case (.shiftG, .gto):  // LBL
            finish()
        case (.shiftG, .swap):  // PSE
            finish()
            pausing = true
        case (.shiftG, .hex):  // DSZ
            if try countIndex(by: -1) { pc += 1 }
        case (.shiftG, .dec):  // ISZ
            if try countIndex(by: 1) { pc += 1 }
        case (.shiftG, .d6):  // F?
            if let flag = keys.last?.digit, !flags[flag] { pc += 1 }
        case (.shiftF, .d6):  // B?
            let bit = try bitNumber()
            let isSet = y & (1 << bit) != 0
            lastX = x
            drop(result: y)
            if !isSet { pc += 1 }
        case (.shiftG, let test?) where Self.testKeys.contains(test):
            finish()
            if !(try comparison(test)) { pc += 1 }  // "do if true": skip the next line when false
        default:
            prefix = .none
            pending = .none
            for key in keys { keyboard(key) }
        }
    }

    private static let testKeys: Set<Key> = [.d1, .d2, .d3, .subtract, .d0, .dot, .chs, .add]

    /// The eight conditional tests: x≤y, x<0, x>y, x>0, x≠y, x≠0, x=y, x=0.
    private func comparison(_ key: Key) throws -> Bool {
        let againstY: Int  // sign of x − y
        let againstZero: Int  // sign of x
        if floatMode {
            let a = try floatValue(x)
            let difference = DecimalFloat.subtract(a, try floatValue(y)).value
            againstY = difference.isZero ? 0 : (difference.negative ? -1 : 1)
            againstZero = a.isZero ? 0 : (a.negative ? -1 : 1)
        } else {
            // Signed values make 1's complement −0 compare equal to 0.
            let a = signedValue(x), b = signedValue(y)
            againstY = a == b ? 0 : (a < b ? -1 : 1)
            againstZero = a == 0 ? 0 : (a < 0 ? -1 : 1)
        }
        switch key {
        case .d1: return againstY <= 0
        case .d2: return againstZero < 0
        case .d3: return againstY > 0
        case .subtract: return againstZero > 0
        case .d0: return againstY != 0
        case .dot: return againstZero != 0
        case .chs: return againstY == 0
        default: return againstZero == 0
        }
    }

    /// DSZ / ISZ: adjusts the Index register by one and reports whether it reached zero.
    mutating func countIndex(by delta: Int) throws -> Bool {
        if floatMode {
            let one = DecimalFloat(negative: delta < 0, mantissa: 1_000_000_000)
            let result = DecimalFloat.add(try floatValue(indexRegister), one).value
            indexRegister = result.word
            return result.isZero
        }
        let value = signedValue(indexRegister & mask) + Int128(delta)
        let magnitude = UInt64(truncatingIfNeeded: value < 0 ? -value : value)
        indexRegister = encode(negative: value < 0, magnitude: magnitude)
        return value == 0
    }

    /// The label a GTO or GSB names: a digit key, or the Index register for the I key.
    func labelNumber(for key: Key) throws -> Int? {
        if let digit = key.digit { return digit }
        guard key == .sst else { return nil }
        let index: Int?
        if floatMode {
            index = try floatValue(indexRegister).integerPart
        } else {
            let magnitude = signMagnitude(indexRegister & mask).magnitude
            index = magnitude < 16 ? Int(magnitude) : nil
        }
        guard let index, index < 16 else { throw CalcError(code: 4) }
        return index
    }

    /// Searches downward from `start`, wrapping at the end of memory, for a LBL instruction.
    func findLabel(_ label: Int, from start: Int) throws -> Int {
        let count = program.count
        for offset in 0..<count {
            let line = (max(start, 1) - 1 + offset) % count + 1
            let keys = program[line - 1].keys
            if keys.count == 3, keys[0] == .shiftG, keys[1] == .gto, keys[2].digit == label { return line }
        }
        throw CalcError(code: 4)
    }

    // MARK: - Display

    /// A program line as shown in Program mode: `001-43,22, A`.
    func lineCells(_ line: Int) -> [LCD.Cell] {
        var cells = [LCD.Cell](repeating: LCD.Cell(), count: LCD.cellCount)
        for (index, character) in (String(format: "%03d", line) + "-").enumerated() {
            cells[index + 1].char = character
        }
        guard line > 0, line <= program.count else { return cells }

        // "." and the digit after it share one code, as in `44 .5`.
        var codes: [String] = []
        var pendingDot = false
        for key in program[line - 1].keys {
            if key == .dot, codes.last == Key.sto.keycode || codes.last == Key.rcl.keycode {
                pendingDot = true
            } else if pendingDot {
                codes.append("." + key.keycode)
                pendingDot = false
            } else {
                codes.append(key.keycode)
            }
        }

        // Codes sit right-justified; three codes are packed together with commas.
        let ends = codes.count == 3 ? [6, 8, 10] : (codes.count == 2 ? [7, 10] : [10])
        for (code, end) in zip(codes, ends) {
            var position = end
            for character in code.reversed() {
                if character == "." {
                    cells[position].dot = true
                } else {
                    cells[position].char = character
                    position -= 1
                }
            }
            if codes.count == 3, end != 10 { cells[end].comma = true }
        }
        return cells
    }
}
