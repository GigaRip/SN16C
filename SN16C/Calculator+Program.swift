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
        (Calculator.memoryDigits - allocatedProgramBytes * 2) / registerDigits
    }

    /// The MEM display: lines left before the next allocation, and registers available.
    var memoryText: String {
        let linesLeft = allocatedProgramBytes - program.count
        return "P-\(linesLeft)  r-\(String(format: "%03d", availableRegisters))"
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
        case toggleMode, stepForward, stepBack, deleteLine, clearProgram, clearPrefix, showMemory, showStatus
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
                case .dot: return .action(.showStatus)
                case .rs, .sst: return .instruction  // (i) and I, stored as RCL (i) and RCL I
                case .on: return .invalid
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
                    guard let digit = key.digit else { return .invalid }
                    guard digit <= 9 else { return .error(1) }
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

    /// The largest digit the keys so far will take next, where they are the start of a
    /// function that takes a digit and nothing else.
    private static func digitLimit(ofKeys keys: [Key]) -> Int? {
        switch keys {
        case [.shiftG, .d4], [.shiftG, .d5], [.shiftG, .d6]: return 5
        case [.shiftF, .enter]: return 7
        case [.shiftF, .rcl]: return 9
        default: return keys.count >= 2 && keys.count <= 4 && keys[0] == .gto && keys[1] == .dot ? 9 : nil
        }
    }

    mutating func programPress(_ key: Key) -> Bool {
        if key == .shiftF || key == .shiftG {
            // STO f I is the long form of STO I, so f leaves STO, RCL, GSB and GTO waiting.
            let waiting: [Key] = [.sto, .rcl, .gsb, .gto]
            let carries = key == .shiftF && entryKeys.count == 1 && waiting.contains(entryKeys[0])
            digitLimitAfterF = key == .shiftF ? Self.digitLimit(ofKeys: entryKeys) : nil
            entryKeys = carries ? [entryKeys[0], key] : [key]
            prefix = key == .shiftF ? .f : .g
            return true
        }
        let limit = digitLimitAfterF
        digitLimitAfterF = nil
        if let limit, let digit = key.digit, digit > limit {
            // An f part-way through a function that takes a digit abandons the function,
            // but a digit key too large for it is still Error 1.
            entryKeys = []
            prefix = .none
            error = 1
            return true
        }
        if entryKeys.count == 2, entryKeys[1] == .shiftF {
            // After f, only I completes the function, or (i) after STO and RCL.
            let first = entryKeys[0]
            let longForm = key == .sst || (key == .rs && (first == .sto || first == .rcl))
            entryKeys = longForm ? [first] : [.shiftF]
        }
        entryKeys.append(key)
        prefix = .none
        let keys = entryKeys

        switch Self.classify(keys) {
        case .incomplete:
            return true
        case .invalid:
            entryKeys = []
            // A key that cannot continue the function abandons it and is taken afresh.
            let shifted = keys[0] == .shiftF || keys[0] == .shiftG
            return keys.count > (shifted ? 2 : 1) ? programPress(key) : false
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
            // f (i) and f I on their own are the recalls, and are stored as such.
            let recall = keys == [.shiftF, .rs] || keys == [.shiftF, .sst]
            program.insert(Instruction(keys: recall ? [.rcl, keys[1]] : keys), at: pc)
            pc += 1
            // Keying in a line drops pending subroutine returns.
            returnStack = []
            // Program lines take over the top of memory; whatever registers were there are lost.
            for digit in (Calculator.memoryDigits - allocatedProgramBytes * 2)..<Calculator.memoryDigits {
                memory[digit] = 0
            }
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
                    // Deleting a line drops pending subroutine returns, as keying one in does.
                    returnStack = []
                }
            case .clearProgram:
                program = []
                pc = 0
                returnStack = []
            case .clearPrefix: break
            case .showMemory: transient = .text(memoryText)
            case .showStatus: transient = .text(statusText)
            case .gotoLine(let line):
                if line <= program.count {
                    // GTO drops pending returns in Program mode too.
                    pc = line
                    returnStack = []
                } else {
                    error = 4
                }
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
            entering = false
            liftEnabled = true
            returnFromSubroutine()
            return
        }
        let line = pc
        pc += 1
        do {
            try execute(program[line - 1])
        } catch let failure as CalcError {
            error = failure.code
            // As at the keyboard, most errors scroll the display back.
            if !failure.keepsWindow { windowOffset = 0 }
        } catch {}
        if error != nil {
            // Stop on the line that failed so it can be inspected in Program mode.
            pc = line
            running = false
            entering = false
        }
        // Stopped past the last line, the program is at the end of memory: line 000.
        if !running, pc > program.count { pc = 0 }
    }

    /// RTN: back to the line after the GSB. With nothing to return to, the program stops at
    /// line 000. A GSB on the last line returns to the end of memory, which is a return
    /// again at once, whether the program is running or being stepped.
    mutating func returnFromSubroutine() {
        while let line = returnStack.popLast() {
            if line <= program.count {
                pc = line
                return
            }
        }
        pc = 0
        running = false
    }

    /// Passes over the next line, as a test that fails does, from the keyboard as in a
    /// program. The end of memory counts as a line: a skip from the last line stops there,
    /// and a skip of the end of memory itself carries on from line 001.
    mutating func skipLine(_ inProgram: Bool) {
        if pc == 0 || pc > program.count {
            pc = program.isEmpty ? 0 : 1
        } else {
            pc += 1
            if !inProgram, pc > program.count { pc = 0 }
        }
    }

    private mutating func execute(_ instruction: Instruction) throws {
        let keys = instruction.keys
        let second = keys.count > 1 ? keys[1] : nil

        switch (keys[0], second) {
        case (.rs, _):
            // R/S ends a number being keyed in and leaves stack lift, and a scrolled
            // display, as they were.
            entering = false
            running = false
        case (.gto, let target?):
            guard let label = try labelNumber(for: target) else { return }
            // A label that is not there leaves stack lift as it was.
            let line = try findLabel(label, from: pc)
            finishKeepingWindow()
            pc = line
        case (.gsb, let target?):
            guard let label = try labelNumber(for: target) else { return }
            // A label that is not there leaves stack lift as it was. A call one too deep
            // does not: it ends the number being keyed in and enables stack lift first.
            let line = try findLabel(label, from: pc)
            entering = false
            liftEnabled = true
            guard returnStack.count < 4 else { throw CalcError(code: 5, keepsWindow: true) }
            returnStack.append(pc)
            pc = line
        case (.shiftG, .gsb):  // RTN
            finishKeepingWindow()
            returnFromSubroutine()
        case (.shiftG, .gto):  // LBL
            finishKeepingWindow()
        case (.shiftG, .swap):  // PSE ends digit entry but leaves stack lift as it was
            entering = false
            pausing = true
        case (.shiftG, .hex):  // DSZ
            finishKeepingWindow()
            if try countIndex(by: -1) { skipLine(true) }
        case (.shiftG, .dec):  // ISZ
            finishKeepingWindow()
            if try countIndex(by: 1) { skipLine(true) }
        case (.shiftG, .d6):  // F?
            finishKeepingWindow()
            if let flag = keys.last?.digit, !flags[flag] { skipLine(true) }
        case (.shiftF, .d6) where !floatMode:  // B?, which does nothing in Floating Point mode
            let bit = try bitNumber()
            let isSet = y & (1 << bit) != 0
            lastX = x
            drop(result: y)
            if !isSet { skipLine(true) }
        case (.shiftG, let test?) where Self.testKeys.contains(test):
            finishKeepingWindow()
            if !(try comparison(test)) { skipLine(true) }  // "do if true": skip the next line when false
        default:
            prefix = .none
            pending = .none
            for key in keys { keyboard(key) }
            // SHOW, MEM and STATUS have no key held down to show anything for.
            transient = nil
            heldAction = nil
        }
    }

    private static let testKeys: Set<Key> = [.d1, .d2, .d3, .subtract, .d0, .dot, .chs, .add]

    /// The eight conditional tests: x≤y, x<0, x>y, x>0, x≠y, x≠0, x=y, x=0.
    func comparison(_ key: Key) throws -> Bool {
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
            let result = DecimalFloat.add(try floatValue(try indexWord()), one).value
            indexBits = UInt128(result.word)
            // In Floating Point mode the test is of the integer part alone.
            return result.isZero || result.exponent < 0
        }
        // Counted across all 68 bits, so a loop doesn't wrap at the word size. The count is
        // plain binary arithmetic on the register: in 1's complement a carry or borrow
        // wraps round the end, so -1 counts up to negative zero, which still tests as zero.
        var bits = indexBits
        if delta > 0 {
            bits = (bits &+ 1) & Self.indexMask
            if bits == 0, complement == .ones { bits = 1 }
        } else {
            if bits == 0, complement == .ones { bits = Self.indexMask }
            bits = (bits &- 1) & Self.indexMask
        }
        indexBits = bits
        return bits == 0 || (complement == .ones && bits == Self.indexMask)
    }

    /// The label a GTO or GSB names: a digit key, or the Index register for the I key.
    func labelNumber(for key: Key) throws -> Int? {
        if let digit = key.digit { return digit }
        guard key == .sst else { return nil }
        let index: Int?
        if floatMode {
            index = try floatValue(try indexWord()).integerPart
        } else {
            let magnitude = indexSignMagnitude.magnitude
            index = magnitude < 16 ? Int(magnitude) : nil
        }
        guard let index, index < 16 else { throw CalcError(code: 4, keepsWindow: true) }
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
        throw CalcError(code: 4, keepsWindow: true)
    }

    // MARK: - Display

    /// A program line as shown in Program mode: `001-43,22, A`.
    func lineCells(_ line: Int) -> [LCD.Cell] {
        var cells = [LCD.Cell](repeating: LCD.Cell(), count: LCD.cellCount)
        for (index, character) in (String(format: "%03d", line) + "-").enumerated() {
            cells[index + 1].char = character
        }
        guard line > 0, line <= program.count else { return cells }

        // In STO .5 and RCL .5 the point and the digit share one code, as in `44 .5`.
        let keys = program[line - 1].keys
        let isRegister = keys[0] == .sto || keys[0] == .rcl
        var codes: [(text: String, dotted: Bool)] = []
        var pendingDot = false
        for key in keys {
            if key == .dot, isRegister {
                pendingDot = true
            } else {
                codes.append((key.keycode, pendingDot))
                pendingDot = false
            }
        }

        if codes.count == 3 {
            // Three codes are packed into two positions each, with commas between.
            for (code, end) in zip(codes, [6, 8, 10]) {
                for (offset, character) in code.text.reversed().enumerated() { cells[end - offset].char = character }
                if end != 10 { cells[end].comma = true }
            }
        } else {
            // One or two codes sit right-justified with a single blank between them;
            // the point of a `.5` rides on that blank.
            var position = 10
            for code in codes.reversed() {
                for character in code.text.reversed() {
                    cells[position].char = character
                    position -= 1
                }
                if code.dotted { cells[position].dot = true }
                position -= 1
            }
        }
        return cells
    }
}
