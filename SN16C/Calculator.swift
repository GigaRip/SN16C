// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// The 39 physical keys, named by their primary legend.
enum Key: String, CaseIterable, Codable, Hashable {
    case a, b, c, d, e, f, d7, d8, d9, divide
    case gsb, gto, hex, dec, oct, bin, d4, d5, d6, multiply
    case rs, sst, rollDown, swap, bsp, enter, d1, d2, d3, subtract
    case on, shiftF, shiftG, sto, rcl, d0, dot, chs, add

    /// Keycode shown in Program mode: the digit for digit keys, otherwise row then column.
    var keycode: String {
        if let digit {
            return String(Array("0123456789AbCdEF")[digit])
        }
        switch self {
        case .divide: return "10"
        case .gsb: return "21"
        case .gto: return "22"
        case .hex: return "23"
        case .dec: return "24"
        case .oct: return "25"
        case .bin: return "26"
        case .multiply: return "20"
        case .rs: return "31"
        case .sst: return "32"
        case .rollDown: return "33"
        case .swap: return "34"
        case .bsp: return "35"
        case .enter: return "36"
        case .subtract: return "30"
        case .on: return "41"
        case .shiftF: return "42"
        case .shiftG: return "43"
        case .sto: return "44"
        case .rcl: return "45"
        case .dot: return "48"
        case .chs: return "49"
        default: return "40"  // +
        }
    }

    /// Value of the key when used as a digit or register address (0–15).
    var digit: Int? {
        switch self {
        case .d0: 0
        case .d1: 1
        case .d2: 2
        case .d3: 3
        case .d4: 4
        case .d5: 5
        case .d6: 6
        case .d7: 7
        case .d8: 8
        case .d9: 9
        case .a: 10
        case .b: 11
        case .c: 12
        case .d: 13
        case .e: 14
        case .f: 15
        default: nil
        }
    }
}

/// What the LCD shows: a sign position plus ten digit positions, and annunciators.
struct LCD: Equatable {
    struct Cell: Equatable {
        var char: Character = " "
        var dot = false
        var comma = false
    }

    static let cellCount = 11

    var cells = [Cell](repeating: Cell(), count: LCD.cellCount)
    var f = false
    var g = false
    var carry = false
    var outOfRange = false
    var prgm = false

    /// Plain-text rendering with surrounding blanks trimmed, e.g. `"-1 d"` or `"00000000 .b"`.
    var text: String {
        var s = ""
        for cell in cells {
            if cell.dot && cell.char == " " {
                s += " ."
            } else {
                s.append(cell.char)
                if cell.dot { s += "." }
                if cell.comma { s += "," }
            }
        }
        return s.trimmingCharacters(in: .whitespaces)
    }
}

/// HP-16C calculator engine. In Integer mode words are stored as bit patterns
/// masked to the current word size; signedness is an interpretation. In
/// Floating Point mode the same registers hold 56-bit BCD words (see `DecimalFloat`).
struct Calculator: Codable, Equatable {
    enum Base: Int, Codable {
        case hex = 16, dec = 10, oct = 8, bin = 2

        var indicator: Character {
            switch self {
            case .hex: "h"
            case .dec: "d"
            case .oct: "o"
            case .bin: "b"
            }
        }
    }

    enum Complement: Int, Codable { case unsigned = 0, ones = 1, twos = 2 }
    enum Prefix: String, Codable { case none, f, g }
    enum Pending: String, Codable {
        case none, sto, rcl, stoDot, rclDot, window, setFlag, clearFlag, testFlag, float
        case gsb, gto, gotoLine, label
        /// A function that is inactive in Floating Point mode but still takes its digit.
        case ignoredDigit
    }
    enum Transient: Codable, Equatable {
        case show(Base)
        case text(String)
        /// The current program line, as shown briefly after BST in Run mode.
        case line
    }

    /// One program line: the keystrokes that make up a single instruction.
    struct Instruction: Codable, Equatable {
        var keys: [Key]
    }

    struct CalcError: Error { let code: Int }

    static let registerCount = 32

    var x: UInt64 = 0
    var y: UInt64 = 0
    var z: UInt64 = 0
    var t: UInt64 = 0
    var lastX: UInt64 = 0
    var registers = [UInt64](repeating: 0, count: Calculator.registerCount)
    var indexRegister: UInt64 = 0

    var wordSize = 16
    var base: Base = .hex
    var complement: Complement = .twos
    /// Flags 0–5. 3 = show leading zeros, 4 = carry, 5 = out of range.
    var flags = [Bool](repeating: false, count: 6)

    /// Floating-Point Decimal mode, with its display format.
    var floatMode = false
    var floatDecimals = 4
    var scientific = false
    var floatEntry = FloatEntry()

    /// Program memory. Line 000 is the top of memory; line n holds `program[n - 1]`.
    var program: [Instruction] = []
    /// The current line: shown in Program mode, and the next to execute in Run mode.
    var pc = 0
    var returnStack: [Int] = []
    var programMode = false
    var running = false
    /// Set by PSE so the app can hold the display for a moment before continuing.
    var pausing = false
    /// Keys of the instruction being keyed in, in Program mode.
    var entryKeys: [Key] = []
    /// Digits keyed so far for GTO . nnn in Run mode.
    var lineDigits: [Int] = []

    var entering = false
    /// Digits keyed so far in Integer mode. The display keeps a position for each one,
    /// so leading zeros show while a number is being keyed in.
    var entryDigitCount = 0
    var liftEnabled = true
    var windowOffset = 0
    var prefix: Prefix = .none
    var pending: Pending = .none
    var error: Int?
    var transient: Transient?
    var isOn = true

    // MARK: - Word helpers

    var mask: UInt64 { wordSize == 64 ? ~0 : (1 << UInt64(wordSize)) - 1 }
    var signBit: UInt64 { 1 << UInt64(wordSize - 1) }

    func isNegative(_ v: UInt64) -> Bool {
        complement != .unsigned && v & signBit != 0
    }

    /// Splits a word into sign and magnitude under the current complement mode.
    func signMagnitude(_ v: UInt64) -> (negative: Bool, magnitude: UInt64) {
        guard isNegative(v) else { return (false, v) }
        switch complement {
        case .twos: return (true, (0 &- v) & mask)
        case .ones: return (true, ~v & mask)
        case .unsigned: return (false, v)
        }
    }

    func encode(negative: Bool, magnitude: UInt64) -> UInt64 {
        guard negative, magnitude != 0 || complement == .ones else { return magnitude & mask }
        switch complement {
        case .twos, .unsigned: return (0 &- magnitude) & mask
        case .ones: return ~magnitude & mask
        }
    }

    /// Largest representable magnitude for a positive / negative result.
    func maxMagnitude(negative: Bool) -> UInt64 {
        switch complement {
        case .unsigned: return negative ? 0 : mask
        case .ones: return mask >> 1
        case .twos: return negative ? signBit : mask >> 1
        }
    }

    func signedValue(_ v: UInt64) -> Int128 {
        let (neg, mag) = signMagnitude(v)
        return neg ? -Int128(mag) : Int128(mag)
    }

    func inRange(_ v: Int128) -> Bool {
        v < 0
            ? -v <= Int128(maxMagnitude(negative: true))
            : v <= Int128(maxMagnitude(negative: false))
    }

    // MARK: - Key handling

    /// Processes one key press. Returns false if the key did nothing
    /// (invalid digit for the base, or a function that isn't implemented yet).
    @discardableResult
    mutating func press(_ key: Key) -> Bool {
        transient = nil
        pausing = false
        if key == .on {
            isOn.toggle()
            prefix = .none
            pending = .none
            error = nil
            return true
        }
        guard isOn else { return true }
        if error != nil {
            error = nil
            prefix = .none
            pending = .none
            entryKeys = []
            return true
        }
        if running {  // any key halts a running program
            running = false
            return true
        }
        return programMode ? programPress(key) : keyboard(key)
    }

    /// Run-mode handling of one key, also used to execute ordinary program instructions.
    @discardableResult
    mutating func keyboard(_ key: Key) -> Bool {
        if key == .shiftF || key == .shiftG {
            prefix = key == .shiftF ? .f : .g
            pending = .none
            return true
        }

        let shift = prefix
        prefix = .none
        let pend = pending
        pending = .none

        do {
            if shift == .none, pend != .none, try resolve(pend, key) { return true }
            switch shift {
            case .none: return try plain(key)
            case .f: return try fShifted(key)
            case .g: return try gShifted(key)
            }
        } catch let e as CalcError {
            error = e.code
            entering = false
            return true
        } catch {
            return false
        }
    }

    /// Handles the key that completes a multi-key sequence (STO 5, WINDOW 2, SF 4…).
    /// Returns false if the key doesn't belong to the sequence.
    mutating func resolve(_ pend: Pending, _ key: Key) throws -> Bool {
        switch pend {
        case .none:
            return false
        case .sto, .rcl:
            let storing = pend == .sto
            if key == .dot {
                pending = storing ? .stoDot : .rclDot
                return true
            }
            if key == .sst {  // I
                if storing { indexRegister = x; finish() } else { try recall(indexRegister) }
                return true
            }
            let index: Int
            if key == .rs {  // (i)
                index = try indirectIndex()
            } else if let d = key.digit {
                index = d
            } else {
                return false
            }
            _ = try checkRegister(index)
            if storing { registers[index] = x; finish() } else { try recall(registers[index]) }
            return true
        case .stoDot, .rclDot:
            guard let d = key.digit else { return false }
            _ = try checkRegister(16 + d)
            if pend == .stoDot { registers[16 + d] = x; finish() } else { try recall(registers[16 + d]) }
            return true
        case .float:
            if key == .dot {
                setFloat(decimals: floatDecimals, scientific: true)
                return true
            }
            guard let d = key.digit else { return false }
            guard d <= 9 else { throw CalcError(code: 1) }
            setFloat(decimals: d, scientific: false)
            return true
        case .window:
            guard let d = key.digit, d < 10 else { return false }
            guard d <= 7 else { throw CalcError(code: 1) }
            windowOffset = 8 * d
            return true
        case .setFlag, .clearFlag, .testFlag:
            guard let d = key.digit, d < 10 else { return false }
            guard d <= 5 else { throw CalcError(code: 1) }
            if pend == .setFlag { flags[d] = true }
            if pend == .clearFlag { flags[d] = false }
            return true
        case .gsb, .gto:
            if pend == .gto, key == .dot {
                lineDigits = []
                pending = .gotoLine
                return true
            }
            guard let label = try labelNumber(for: key) else { return false }
            let line = try findLabel(label, from: pc)
            finish()
            pc = line
            if pend == .gsb {
                returnStack = []
                running = true
            }
            return true
        case .gotoLine:
            guard let d = key.digit, d < 10 else { return false }
            lineDigits.append(d)
            guard lineDigits.count == 3 else {
                pending = .gotoLine
                return true
            }
            let line = lineDigits.reduce(0) { $0 * 10 + $1 }
            guard line <= program.count else { throw CalcError(code: 4) }
            pc = line
            return true
        case .label:
            return key.digit != nil  // LBL does nothing from the keyboard
        case .ignoredDigit:
            return (key.digit ?? 10) < 10
        }
    }

    mutating func plain(_ key: Key) throws -> Bool {
        if let d = key.digit { return floatMode ? enterFloatDigit(d) : enterDigit(d) }
        if floatMode, try floatPlain(key) { return true }
        switch key {
        case .add: try arithmetic(.add)
        case .subtract: try arithmetic(.subtract)
        case .multiply: try arithmetic(.multiply)
        case .divide: try arithmetic(.divide)
        case .hex: setBase(.hex)
        case .dec: setBase(.dec)
        case .oct: setBase(.oct)
        case .bin: setBase(.bin)
        case .enter:
            lift()
            entering = false
            liftEnabled = false
            windowOffset = 0
        case .bsp:
            if entering, entryDigitCount > 1 {
                x /= UInt64(base.rawValue)
                entryDigitCount -= 1
            } else {
                x = 0
                entering = false
                liftEnabled = false
            }
            windowOffset = 0
        case .rollDown:
            (x, y, z, t) = (y, z, t, x)
            finish()
        case .swap:
            swap(&x, &y)
            finish()
        case .chs:
            let old = x
            lastX = x
            if complement == .unsigned {
                x = (0 &- x) & mask
                flags[5] = old != 0
            } else if complement == .twos, x == signBit {
                flags[5] = true
            } else {
                let (neg, mag) = signMagnitude(x)
                x = encode(negative: !neg, magnitude: mag)
                flags[5] = false
            }
            finish()
        case .sto: pending = .sto
        case .rcl: pending = .rcl
        case .gsb: pending = .gsb
        case .gto: pending = .gto
        case .rs:
            finish()
            running = true
        case .sst:
            finish()
            step()
        default: return false  // "." outside Floating Point mode
        }
        return true
    }

    private static let floatActiveF: Set<Key> = [
        .gsb, .gto, .rollDown, .swap, .bsp, .d1, .d2, .d3, .rcl, .d0, .dot, .chs,
    ]
    private static let floatActiveG: Set<Key> = [
        .d8, .oct, .bin, .d4, .d5, .d6, .rollDown, .bsp, .enter,
        .d1, .d2, .d3, .subtract, .d0, .dot, .chs, .add,
        .gsb, .gto, .hex, .dec, .rs, .sst, .swap,
    ]

    mutating func fShifted(_ key: Key) throws -> Bool {
        // Bit manipulation, logic, and display control are not active in Floating Point mode.
        if floatMode, !Self.floatActiveF.contains(key) {
            // WINDOW does nothing there, but still swallows the digit that follows it.
            if key == .enter { pending = .ignoredDigit }
            return false
        }
        switch key {
        case .a: shift(.sl)
        case .b: shift(.sr)
        case .c: shift(.rl)
        case .d: shift(.rr)
        case .e: try shiftN(.rl)
        case .f: try shiftN(.rr)
        case .d7: try maskOp(left: true)
        case .d8: try maskOp(left: false)
        case .d9: try arithmetic(.remainder)
        case .divide: binary(x ^ y)
        case .multiply: binary(x & y)
        case .add: binary(x | y)
        case .subtract: unary(~x & mask)
        case .gsb:  // x≷(i)
            let i = try indirectIndex()
            try checkFloatFormat(registers[i])
            (x, registers[i]) = (registers[i] & mask, x)
            finish()
        case .gto:  // x≷I
            try checkFloatFormat(indexRegister)
            (x, indexRegister) = (indexRegister & mask, x)
            finish()
        case .hex: transient = .show(.hex)
        case .dec: transient = .show(.dec)
        case .oct: transient = .show(.oct)
        case .bin: transient = .show(.bin)
        case .d4: try bitOp(set: true)
        case .d5: try bitOp(set: false)
        case .d6:  // B? — a program conditional; from the keyboard it only consumes the bit number
            _ = try bitNumber()
            lastX = x
            drop(result: y)
        case .rollDown:  // CLEAR PRGM — in Run mode this only returns to the top of memory
            pc = 0
            returnStack = []
        case .swap: registers = [UInt64](repeating: 0, count: Calculator.registerCount)
        case .bsp:  // CLEAR PREFIX — prefix already cancelled; shows the full mantissa in Floating Point mode
            if floatMode, let value = DecimalFloat(word: x) {
                transient = .text(String(repeating: "0", count: value.isZero ? 9 : 0) + String(value.mantissa))
            }
        case .enter: pending = .window
        case .d1: complement = .ones
        case .d2: complement = .twos
        case .d3: complement = .unsigned
        case .sto: try setWordSize()
        case .d0: transient = .text(memoryText)
        case .dot: transient = .text(statusText)
        case .rcl: pending = .float
        case .chs:  // EEX
            guard floatMode else { return false }
            return enterExponent()
        default: return false  // (i), I
        }
        return true
    }

    mutating func gShifted(_ key: Key) throws -> Bool {
        if floatMode, !Self.floatActiveG.contains(key) { return false }
        switch key {
        case .a:  // LJ
            let old = x
            var word = x
            var count: UInt64 = 0
            if word != 0 {
                while word & signBit == 0 {
                    word <<= 1
                    count += 1
                }
            }
            lastX = old
            x = word
            liftEnabled = true
            entering = false
            push(count & mask)
            finish()
        case .b: shift(.asr)
        case .c: shift(.rlc)
        case .d: shift(.rrc)
        case .e: try shiftN(.rlc)
        case .f: try shiftN(.rrc)
        case .d7: unary(UInt64(x.nonzeroBitCount))
        case .d8 where floatMode:
            unary(try floatValue(x).magnitude.word)
        case .oct where floatMode:
            guard let root = try floatValue(x).squareRoot else { throw CalcError(code: 0) }
            unary(root.word)
        case .bin:  // 1/x
            guard floatMode else { return false }
            let one = DecimalFloat(mantissa: 1_000_000_000)
            guard let result = DecimalFloat.divide(one, try floatValue(x)) else { throw CalcError(code: 0) }
            unary(result.value.word)
        case .d8:
            let (neg, mag) = signMagnitude(x)
            if neg, mag > maxMagnitude(negative: false) {
                flags[5] = true
                lastX = x
                finish()
            } else {
                flags[5] = false
                unary(mag)
            }
        case .d9: try doubleDivide(remainder: true)
        case .divide: try doubleDivide(remainder: false)
        case .multiply: doubleMultiply()
        case .oct:  // √x
            let (neg, mag) = signMagnitude(x)
            // 1's complement negative zero has a square root: itself.
            guard !neg || mag == 0 else { throw CalcError(code: 0) }
            if neg {
                flags[4] = false
                unary(x)
                break
            }
            var r = UInt64(Double(mag).squareRoot())
            while r.multipliedReportingOverflow(by: r).overflow || r * r > mag { r -= 1 }
            while !(r + 1).multipliedReportingOverflow(by: r + 1).overflow, (r + 1) * (r + 1) <= mag { r += 1 }
            flags[4] = r * r != mag
            unary(r)
        case .d4: pending = .setFlag
        case .d5: pending = .clearFlag
        case .d6: pending = .testFlag
        case .rollDown:
            (x, y, z, t) = (t, x, y, z)
            finish()
        case .bsp:
            x = 0
            entering = false
            liftEnabled = false
            windowOffset = 0
        case .enter:
            push(lastX)
            finish()
        case .sto: windowOffset = max(0, windowOffset - 1)  // <
        case .rcl:  // >
            if windowOffset + 8 < digitString(x, base).digits.count { windowOffset += 1 }
        case .d1, .d2, .d3, .subtract, .d0, .dot, .chs, .add:
            break  // conditional tests have no effect outside a program
        case .gsb:  // RTN
            pc = 0
            returnStack = []
        case .gto: pending = .label  // LBL
        case .hex: _ = try countIndex(by: -1)  // DSZ
        case .dec: _ = try countIndex(by: 1)  // ISZ
        case .rs:  // P/R
            programMode = true
            entryKeys = []
        case .sst:  // BST
            pc = pc == 0 ? program.count : pc - 1
            transient = .line
        case .swap: break  // PSE
        default: return false
        }
        return true
    }

    // MARK: - Stack

    mutating func finish() {
        entering = false
        liftEnabled = true
        windowOffset = 0
    }

    mutating func lift() {
        t = z
        z = y
        y = x
    }

    mutating func push(_ value: UInt64) {
        if liftEnabled { lift() }
        x = value
    }

    mutating func drop(result: UInt64) {
        x = result & mask
        y = z
        z = t
        finish()
    }

    mutating func unary(_ result: UInt64) {
        lastX = x
        x = result & mask
        finish()
    }

    mutating func binary(_ result: UInt64) {
        lastX = x
        drop(result: result)
    }

    mutating func enterDigit(_ d: Int) -> Bool {
        let radix = UInt64(base.rawValue)
        guard d < base.rawValue else { return false }
        if entering {
            let (product, overflow) = x.multipliedReportingOverflow(by: radix)
            let (sum, overflow2) = product.addingReportingOverflow(UInt64(d))
            guard !overflow, !overflow2, sum <= mask else { return false }
            x = sum
            entryDigitCount += 1
        } else {
            // At word sizes under four bits a first digit can be too big for the word. It
            // enters a zero that takes no digit position, so the next digit replaces it.
            let fits = UInt64(d) <= mask
            push(fits ? UInt64(d) : 0)
            entering = true
            entryDigitCount = fits ? 1 : 0
        }
        liftEnabled = true
        windowOffset = 0
        return true
    }

    mutating func setBase(_ newBase: Base) {
        if floatMode { leaveFloatMode() }
        base = newBase
        finish()
    }

    func indirectIndex() throws -> Int {
        if floatMode {
            guard let index = try floatValue(indexRegister).integerPart else { throw CalcError(code: 3) }
            return try checkRegister(index)
        }
        guard indexRegister < UInt64(Calculator.registerCount) else { throw CalcError(code: 3) }
        return try checkRegister(Int(indexRegister))
    }

    /// Error 3 if the register doesn't exist, including when program lines have taken its memory.
    func checkRegister(_ index: Int) throws -> Int {
        guard index < min(Calculator.registerCount, availableRegisters) else { throw CalcError(code: 3) }
        return index
    }

    mutating func recall(_ word: UInt64) throws {
        try checkFloatFormat(word)
        push(word & mask)
        finish()
    }

    // MARK: - Floating Point mode

    /// Error 6 if a register word isn't in floating-point format while in Floating Point mode.
    func checkFloatFormat(_ word: UInt64) throws {
        if floatMode { _ = try floatValue(word) }
    }

    func floatValue(_ word: UInt64) throws -> DecimalFloat {
        guard let value = DecimalFloat(word: word) else { throw CalcError(code: 6) }
        return value
    }

    /// f FLOAT n: sets the display format and, from Integer mode, converts y × 2^x into X.
    mutating func setFloat(decimals: Int, scientific: Bool) {
        if !floatMode {
            let (yNegative, yMagnitude) = signMagnitude(y)
            let (xNegative, xMagnitude) = signMagnitude(x)
            let power = Int(min(xMagnitude, 1000))
            let (value, overflow) = DecimalFloat.fromInteger(
                negative: yNegative, magnitude: yMagnitude, binaryExponent: xNegative ? -power : power)
            floatMode = true
            wordSize = 56
            x = value.word
            y = 0
            z = 0
            t = 0
            lastX = 0
            flags[5] = overflow
        }
        floatDecimals = decimals
        self.scientific = scientific
        finish()
    }

    /// Returning to Integer mode: X becomes y × 2^x with a 32-bit mantissa in Y and the exponent in X.
    mutating func leaveFloatMode() {
        let value = DecimalFloat(word: x) ?? .zero
        let (mantissa, exponent) = value.binaryParts
        floatMode = false
        let signed = complement != .unsigned
        y = encode(negative: signed && value.negative, magnitude: mantissa)
        x = encode(negative: signed && exponent < 0, magnitude: UInt64(abs(exponent)))
    }

    /// Unshifted keys that behave differently in Floating Point mode. Returns false to fall through.
    mutating func floatPlain(_ key: Key) throws -> Bool {
        switch key {
        case .add, .subtract, .multiply, .divide:
            let a = try floatValue(y)
            let b = try floatValue(x)
            let result: (value: DecimalFloat, overflow: Bool)
            switch key {
            case .add: result = DecimalFloat.add(a, b)
            case .subtract: result = DecimalFloat.subtract(a, b)
            case .multiply: result = DecimalFloat.multiply(a, b)
            default:
                guard let quotient = DecimalFloat.divide(a, b) else { throw CalcError(code: 0) }
                result = quotient
            }
            flags[5] = result.overflow
            binary(result.value.word)
        case .dot:
            beginFloatEntry()
            guard floatEntry.exponent == nil, !floatEntry.mantissa.contains(".") else { return true }
            floatEntry.mantissa += floatEntry.mantissa.isEmpty ? "0." : "."
            updateFloatEntry()
        case .chs:
            if entering {
                if floatEntry.exponent != nil {
                    floatEntry.exponentNegative.toggle()
                } else if !floatEntry.value.isZero {
                    // A mantissa that is still zero has no sign to change.
                    floatEntry.negative.toggle()
                }
                updateFloatEntry()
            } else {
                x = try floatValue(x).negated.word
                finish()
            }
        case .bsp:
            if entering {
                if let exponent = floatEntry.exponent {
                    floatEntry.exponent = exponent == "00" ? nil : "0" + exponent.prefix(1)
                    if floatEntry.exponent == nil { floatEntry.exponentNegative = false }
                } else {
                    floatEntry.mantissa.removeLast()
                }
            }
            if entering, !floatEntry.mantissa.isEmpty {
                updateFloatEntry()
            } else {
                x = 0
                entering = false
                liftEnabled = false
            }
        default:
            return false
        }
        return true
    }

    mutating func beginFloatEntry() {
        guard !entering else { return }
        push(0)
        floatEntry = FloatEntry()
        entering = true
        liftEnabled = true
    }

    mutating func updateFloatEntry() {
        let (value, outOfRange) = floatEntry.evaluated
        x = value.word
        liftEnabled = true
        // A number keyed out of range ends digit entry on the spot, leaving the
        // largest number, or zero, in X.
        if outOfRange { entering = false }
    }

    mutating func enterFloatDigit(_ d: Int) -> Bool {
        guard d <= 9 else { return false }
        if entering, floatEntry.exponent == nil, floatEntry.digitCount >= 10 { return false }
        beginFloatEntry()
        if let exponent = floatEntry.exponent {
            floatEntry.exponent = String((exponent + String(d)).suffix(2))
        } else {
            // Leading zeros are kept, and count towards the ten digits.
            floatEntry.mantissa += String(d)
        }
        updateFloatEntry()
        return true
    }

    /// EEX. Refused when the mantissa has more than seven integer digits or is below 0.000001.
    mutating func enterExponent() -> Bool {
        if entering {
            guard floatEntry.exponent == nil else { return true }
            let value = floatEntry.value
            if value.isZero {
                floatEntry.mantissa = "1"
            } else if floatEntry.integerDigitCount > 7 || value.exponent < -6 {
                return false
            }
        } else {
            beginFloatEntry()
            floatEntry.mantissa = "1"
        }
        floatEntry.exponent = "00"
        updateFloatEntry()
        return true
    }

    // MARK: - Arithmetic

    enum Arithmetic { case add, subtract, multiply, divide, remainder }

    mutating func arithmetic(_ op: Arithmetic) throws {
        let a = y
        let b = x
        let (aNeg, aMag) = signMagnitude(a)
        let (bNeg, bMag) = signMagnitude(b)
        var result: UInt64

        switch op {
        case .add:
            let sum = UInt128(a) + UInt128(b)
            let carry = sum >> UInt128(wordSize) != 0
            result = UInt64(truncatingIfNeeded: sum) & mask
            if carry, complement == .ones { result = (result &+ 1) & mask }
            flags[4] = carry
            flags[5] = !inRange(signedValue(a) + signedValue(b))
        case .subtract:
            let borrow = a < b
            result = (a &- b) & mask
            if borrow, complement == .ones { result = (result &- 1) & mask }
            flags[4] = borrow
            flags[5] = !inRange(signedValue(a) - signedValue(b))
        case .multiply:
            let product = UInt128(aMag) * UInt128(bMag)
            // In 1's complement a zero product of unlike signs is negative zero.
            let negative = aNeg != bNeg && (product != 0 || complement == .ones)
            let overflow = product > UInt128(maxMagnitude(negative: negative))
            let low = UInt64(truncatingIfNeeded: product)
            switch complement {
            case .unsigned:
                result = low & mask
            case .twos, .ones:
                let bits = negative ? (complement == .twos ? 0 &- low : ~low) : low
                // Out of range, the low-order bits are kept and the sign bit is made right.
                result = overflow ? (bits & (mask >> 1)) | (negative ? signBit : 0) : bits & mask
            }
            flags[5] = overflow
        case .divide:
            guard bMag != 0 else { throw CalcError(code: 0) }
            let quotient = aMag / bMag
            let negative = aNeg != bNeg && (quotient != 0 || complement == .ones)
            let overflow = quotient > maxMagnitude(negative: negative)
            result = encode(negative: negative, magnitude: overflow ? quotient & (mask >> 1) : quotient)
            flags[4] = aMag % bMag != 0
            flags[5] = overflow
        case .remainder:
            guard bMag != 0 else { throw CalcError(code: 0) }
            let rem = aMag % bMag
            result = encode(negative: aNeg && (rem != 0 || complement == .ones), magnitude: rem)
        }
        binary(result)
    }

    /// DBL×: X × Y, double-word product returned with the high word in X and the low word in Y.
    mutating func doubleMultiply() {
        let (aNeg, aMag) = signMagnitude(y)
        let (bNeg, bMag) = signMagnitude(x)
        let product = UInt128(aMag) * UInt128(bMag)
        let bits = encodeDouble(
            negative: aNeg != bNeg && (product != 0 || complement == .ones), magnitude: product)
        lastX = x
        y = UInt64(truncatingIfNeeded: bits) & mask
        x = UInt64(truncatingIfNeeded: bits >> UInt128(wordSize)) & mask
        flags[5] = false
        finish()
    }

    /// DBL÷ / DBLR: double-word dividend in Y (high) and Z (low), divisor in X.
    mutating func doubleDivide(remainder: Bool) throws {
        let (dNeg, dMag) = signMagnitude(x)
        guard dMag != 0 else { throw CalcError(code: 0) }
        let bits = UInt128(y) << UInt128(wordSize) | UInt128(z)
        let (nNeg, nMag) = decodeDouble(bits)
        let quotient = nMag / UInt128(dMag)
        let rem = UInt64(nMag % UInt128(dMag))
        let result: UInt64
        if remainder {
            // The remainder is only defined while the quotient fits in 64 bits.
            guard quotient <= UInt128(UInt64.max) else { throw CalcError(code: 0) }
            result = encode(negative: nNeg && (rem != 0 || complement == .ones), magnitude: rem)
        } else {
            let negative = nNeg != dNeg && (quotient != 0 || complement == .ones)
            // The quotient must fit in a single word.
            guard quotient <= UInt128(maxMagnitude(negative: negative)) else { throw CalcError(code: 0) }
            result = encode(negative: negative, magnitude: UInt64(quotient))
            flags[4] = rem != 0
            flags[5] = false
        }
        lastX = x
        x = result & mask
        y = t
        z = t
        finish()
    }

    private var doubleMask: UInt128 { wordSize == 64 ? ~0 : (1 << UInt128(2 * wordSize)) - 1 }

    func encodeDouble(negative: Bool, magnitude: UInt128) -> UInt128 {
        guard negative else { return magnitude & doubleMask }
        switch complement {
        case .twos, .unsigned: return (0 &- magnitude) & doubleMask
        case .ones: return ~magnitude & doubleMask
        }
    }

    func decodeDouble(_ bits: UInt128) -> (negative: Bool, magnitude: UInt128) {
        let sign: UInt128 = 1 << UInt128(2 * wordSize - 1)
        guard complement != .unsigned, bits & sign != 0 else { return (false, bits) }
        return complement == .twos
            ? (true, (0 &- bits) & doubleMask)
            : (true, ~bits & doubleMask)
    }

    // MARK: - Bit operations

    enum Shift { case sl, sr, asr, rl, rr, rlc, rrc }

    func shifted(_ v: UInt64, _ op: Shift, carry: Bool) -> (UInt64, Bool) {
        let msb = v & signBit != 0
        let lsb = v & 1 != 0
        let top = UInt64(wordSize - 1)
        switch op {
        case .sl: return ((v << 1) & mask, msb)
        case .sr: return (v >> 1, lsb)
        case .asr: return (v >> 1 | (complement == .unsigned ? 0 : v & signBit), lsb)
        case .rl: return (((v << 1) | (msb ? 1 : 0)) & mask, msb)
        case .rr: return (v >> 1 | (lsb ? 1 << top : 0), lsb)
        case .rlc: return (((v << 1) | (carry ? 1 : 0)) & mask, msb)
        case .rrc: return (v >> 1 | (carry ? 1 << top : 0), lsb)
        }
    }

    mutating func shift(_ op: Shift) {
        let (result, carry) = shifted(x, op, carry: flags[4])
        flags[4] = carry
        unary(result)
    }

    /// RLn / RRn / RLCn / RRCn: rotate Y by |X| bits.
    mutating func shiftN(_ op: Shift) throws {
        let count = signMagnitude(x).magnitude
        let limit = (op == .rlc || op == .rrc) ? wordSize + 1 : wordSize
        guard count <= UInt64(limit) else { throw CalcError(code: 2) }
        var word = y
        var carry = flags[4]
        for _ in 0..<count { (word, carry) = shifted(word, op, carry: carry) }
        if count > 0 { flags[4] = carry }
        binary(word)
    }

    mutating func maskOp(left: Bool) throws {
        let count = signMagnitude(x).magnitude
        guard count <= UInt64(wordSize) else { throw CalcError(code: 2) }
        let right: UInt64 = count == 0 ? 0 : (count == 64 ? ~0 : (1 << count) - 1)
        unary(left && count > 0 ? right << (UInt64(wordSize) - count) : right)
    }

    func bitNumber() throws -> UInt64 {
        let bit = signMagnitude(x).magnitude
        guard bit < UInt64(wordSize) else { throw CalcError(code: 2) }
        return bit
    }

    mutating func bitOp(set: Bool) throws {
        let bit = try bitNumber()
        binary(set ? y | (1 << bit) : y & ~(1 << bit))
    }

    mutating func setWordSize() throws {
        let requested = signMagnitude(x).magnitude
        guard requested <= 64 else { throw CalcError(code: 2) }
        wordSize = requested == 0 ? 64 : Int(requested)
        lastX = x & mask  // LSTx after WSIZE brings the word size back
        x = y & mask
        y = z & mask
        z = t & mask
        t &= mask
        finish()
    }

    // MARK: - Display

    private var statusText: String {
        let bits = [3, 2, 1, 0].map { flags[$0] ? "1" : "0" }.joined()
        return "\(complement.rawValue)-\(String(format: "%02d", wordSize))-\(bits)"
    }

    func digitString(_ value: UInt64, _ base: Base) -> (negative: Bool, digits: String) {
        if base == .dec {
            let (neg, mag) = signMagnitude(value)
            return (neg && (mag != 0 || complement == .ones), String(mag))
        }
        var s = String(value, radix: base.rawValue, uppercase: true)
        if flags[3] {
            let bitsPerDigit = base == .hex ? 4 : (base == .oct ? 3 : 1)
            let width = (wordSize + bitsPerDigit - 1) / bitsPerDigit
            s = String(repeating: "0", count: max(0, width - s.count)) + s
        }
        return (false, s)
    }

    func numberCells(_ value: UInt64, _ base: Base, offset: Int, minimumDigits: Int = 0) -> [LCD.Cell] {
        var cells = [LCD.Cell](repeating: LCD.Cell(), count: LCD.cellCount)
        var (negative, digitText) = digitString(value, base)
        let significantDigits = digitText.count
        if digitText.count < minimumDigits {
            digitText = String(repeating: "0", count: minimumDigits - digitText.count) + digitText
        }
        // Hex digits b and d are shown lowercase on a seven-segment display.
        let digits = Array(digitText.replacingOccurrences(of: "B", with: "b").replacingOccurrences(of: "D", with: "d"))
        let end = max(0, digits.count - offset)
        let start = max(0, end - 8)
        let visible = digits[start..<end]

        var position = 8
        for ch in visible.reversed() {
            cells[position].char = ch
            position -= 1
        }
        if negative { cells[position].char = "-" }
        // The period marks real digits out of view, not the zeros that pad a number being keyed in.
        cells[9].dot = significantDigits - offset > 8
        cells[10] = LCD.Cell(char: base.indicator, dot: offset > 0 && !digits.isEmpty)
        return cells
    }

    var lcd: LCD {
        var display = LCD()
        guard isOn else { return display }
        display.prgm = programMode
        display.f = prefix == .f
        display.g = prefix == .g
        display.carry = flags[4]
        display.outOfRange = flags[5]

        var text: String?
        if let error {
            text = "Error \(error)"
        } else if case .text(let message) = transient {
            text = message
        }
        if text == nil, running { text = "running" }
        if let text {
            for (i, ch) in text.prefix(LCD.cellCount - 1).enumerated() { display.cells[i + 1].char = ch }
        } else if programMode || transient == .line {
            display.cells = lineCells(pc)
        } else if case .show(let shownBase) = transient {
            display.cells = numberCells(x, shownBase, offset: 0)
        } else if floatMode {
            display.cells = entering
                ? floatEntry.cells
                : (DecimalFloat(word: x) ?? .zero).cells(decimals: floatDecimals, scientific: scientific)
        } else {
            display.cells = numberCells(
                x, base, offset: windowOffset, minimumDigits: entering ? entryDigitCount : 0)
        }
        return display
    }
}
