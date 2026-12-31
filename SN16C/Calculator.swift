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
    /// On the glass, which all the Voyager calculators share, and lit only by the self-test.
    var user = false
    var begin = false
    var rad = false
    var dmy = false

    /// What the self-test ends on: every segment, comma and annunciator.
    static var everythingLit: LCD {
        var display = LCD()
        display.cells[0].char = "-"
        for index in 1..<cellCount {
            display.cells[index] = Cell(char: "8", dot: false, comma: true)
        }
        display.user = true
        display.f = true
        display.g = true
        display.begin = true
        display.outOfRange = true
        display.rad = true
        display.dmy = true
        display.carry = true
        display.prgm = true
        return display
    }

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
        /// A program line shown in Run mode while SST, BST, R/S or a GSB label is held.
        case line(Int)
    }

    /// What a key held in Run mode will do when it is released.
    enum HeldAction: String, Codable {
        /// SST: execute the line on display.
        case step
        /// R/S or a GSB label: start the program.
        case run
        /// SST at line 000 that took a return to line 000: move on to line 001.
        case stepPastLineZero
        /// R/S at line 000 that took a return to line 000: run from line 001.
        case runPastLineZero
    }

    /// One program line: the keystrokes that make up a single instruction.
    struct Instruction: Codable, Equatable {
        var keys: [Key]
    }

    struct CalcError: Error {
        let code: Int
        /// True for the errors that leave a scrolled display where it was: the ones from
        /// functions that don't touch the display window when they succeed, such as
        /// WINDOW, the flag functions, storing, and GTO or GSB.
        var keepsWindow = false
    }

    /// Storage and program memory together: 203 bytes, held as 406 four-bit digits.
    static let memoryDigits = 406

    var x: UInt64 = 0
    var y: UInt64 = 0
    var z: UInt64 = 0
    var t: UInt64 = 0
    var lastX: UInt64 = 0
    /// The storage registers' memory. A register is as many four-bit digits as the word
    /// size needs, lowest digit first, and register n starts n register-lengths in. So
    /// changing the word size re-slices the same memory into different registers, as on
    /// the real machine.
    var memory = [UInt8](repeating: 0, count: Calculator.memoryDigits)
    /// The Index register is 68 bits wide whatever the word size: these are its low
    /// 64 bits, and `indexHigh` holds the top four.
    var indexRegister: UInt64 = 0
    var indexHigh: UInt8 = 0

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
    /// What the display shows only while a key is down.
    var transient: Transient?
    var heldAction: HeldAction?
    /// The largest digit the function being keyed in takes, while an f pressed part-way
    /// through it waits for its key.
    var digitLimitAfterF: Int?
    var isOn = true
    /// Set by ON `.`: the decimal point shows as a comma and the digit separators as
    /// points. Optional, as `wakingWithOn` is, so that states saved before it existed
    /// still load.
    var marksSwapped: Bool?
    /// Set while the ON press that switched the calculator on is still down: true until
    /// another key has been pressed with it, false after.
    var wakingWithOn: Bool?
    /// Set by ON `×`, the self-test: every segment and annunciator shows until a key is
    /// pressed. Optional so that states saved before it existed still load.
    var selfTest: Bool?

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

    /// A key pressed and released at once. Displays that exist only while a key is held
    /// (SHOW, STATUS, MEM, the mantissa, program lines in Run mode) are gone afterwards;
    /// use `keyDown` and `keyUp` to see them.
    @discardableResult
    mutating func press(_ key: Key) -> Bool {
        let handled = keyDown(key)
        keyUp()
        return handled
    }

    /// The key is released: held displays go away, and SST, R/S and GSB, which show
    /// their program line while held, now act.
    mutating func keyUp() {
        wakingWithOn = nil
        transient = nil
        switch heldAction {
        case .step:
            // From a line, a stepped number line carries on the number being keyed in.
            leaveEndOfMemory()
            step()
            // SST takes one line and stops, and a PSE that was stepped is over with it.
            running = false
            pausing = false
            // Past the last line is the end of memory, which is line 000.
            if pc > program.count { pc = 0 }
        case .run:
            leaveEndOfMemory()
            running = true
        case .stepPastLineZero:
            // Passing line 000 is the whole of the step.
            pc = program.isEmpty ? 0 : 1
        case .runPastLineZero:
            pc = 0
            running = true
        case nil: break
        }
        heldAction = nil
    }

    /// SST or R/S at the end of memory, which is where line 000 is: the end is a return, so
    /// a number being keyed in ends and a pending return is taken before anything runs.
    /// With none pending, line 001 is next.
    private mutating func leaveEndOfMemory() {
        guard pc == 0 || pc > program.count else { return }
        entering = false
        pc = returnStack.popLast() ?? 0
        if pc > program.count { pc = 0 }
    }

    /// SST or R/S going down at line 000 while the return on top is one a GSB on the last
    /// line left. That is a return to line 000 itself, and the key takes it as it goes
    /// down: the display shows line 000, and letting go carries on from line 001. Returns
    /// true when that return has been taken.
    private mutating func takeReturnToLineZero() -> Bool {
        guard pc == 0 || pc > program.count, let pending = returnStack.last, pending > program.count else { return false }
        returnStack.removeLast()
        entering = false
        pc = 0
        return true
    }

    /// The key goes down. Returns false if the key did nothing
    /// (an invalid digit for the base, or a function that isn't active in this mode).
    @discardableResult
    mutating func keyDown(_ key: Key) -> Bool {
        transient = nil
        heldAction = nil
        pausing = false
        if key == .on {
            isOn.toggle()
            prefix = .none
            pending = .none
            error = nil
            entering = false  // a number being keyed in is finished by switching off
            programMode = false  // and it wakes in Run mode
            entryKeys = []
            wakingWithOn = isOn
            selfTest = nil
            return true
        }
        guard isOn else { return true }
        if wakingWithOn != nil {
            // ON `.`: with ON still down from switching on, `.` swaps the point and the
            // comma. Once, however many keys follow before ON is let go. ON `×` shows the
            // self-test's display.
            if wakingWithOn == true, key == .dot { marksSwapped = marksSwapped == true ? nil : true }
            if wakingWithOn == true, key == .multiply { selfTest = true }
            wakingWithOn = false
            return true
        }
        if selfTest == true {
            // The key that ends the self-test's display does nothing else.
            selfTest = nil
            return true
        }
        if error != nil {
            error = nil
            prefix = .none
            pending = .none
            entryKeys = []
            return true
        }
        if running {  // any key halts a running program
            // The original does not look at the keyboard while a program is keying a number
            // in: the number is finished, by the line after it, before the program stops.
            var lines = 0
            while running, entering, error == nil, lines < 100 {
                step()
                lines += 1
            }
            running = false
            if pc > program.count { pc = 0 }
            return true
        }
        return programMode ? programPress(key) : keyboard(key)
    }

    /// The largest digit a function part-way through its keys will take, for those that
    /// take a digit and nothing else.
    static func digitLimit(of pending: Pending) -> Int? {
        switch pending {
        case .setFlag, .clearFlag, .testFlag: 5
        case .window, .ignoredDigit: 7
        case .float, .gotoLine: 9
        default: nil
        }
    }

    /// The functions that can be followed by I, with or without f before it.
    static let takesIndex: Set<Pending> = [.sto, .rcl, .gsb, .gto]

    /// Run-mode handling of one key, also used to execute ordinary program instructions.
    @discardableResult
    mutating func keyboard(_ key: Key) -> Bool {
        if key == .shiftF || key == .shiftG {
            // STO f I is the long form of STO I, so f leaves STO, RCL, GSB and GTO waiting.
            let carries = key == .shiftF && prefix == .none && Self.takesIndex.contains(pending)
            digitLimitAfterF = key == .shiftF && prefix == .none ? Self.digitLimit(of: pending) : nil
            prefix = key == .shiftF ? .f : .g
            if !carries { pending = .none }
            return true
        }

        let shift = prefix
        prefix = .none
        let pend = pending
        pending = .none
        let limit = digitLimitAfterF
        digitLimitAfterF = nil

        do {
            // An f part-way through a function that takes a digit abandons the function,
            // but a digit key too large for it is still Error 1.
            if shift == .f, let limit, let digit = key.digit, digit > limit {
                throw CalcError(code: 1, keepsWindow: true)
            }
            // After f, only I completes the function, or (i) after STO and RCL.
            let longForm = shift == .f && (key == .sst || (key == .rs && (pend == .sto || pend == .rcl)))
            if shift == .none || longForm, pend != .none, try resolve(pend, key) {
                // Digit entry ends when the function is complete, not part-way through its keys.
                if pending == .none { entering = false }
                return true
            }
            // BSP abandons a function part-way through its keys and clears the display,
            // even while a number is being keyed in.
            if shift == .none, pend != .none, key == .bsp { entering = false }
            switch shift {
            case .none: return try plain(key)
            case .f:
                // Every function ends digit entry, even ones that leave the stack alone such
                // as SHOW, STATUS and SF. The exceptions are CLEAR PREFIX in Integer mode
                // and EEX in Floating Point mode, which is part of keying in a number.
                let continuesEntry = floatMode ? key == .chs : key == .bsp
                let handled = try fShifted(key)
                if handled, !continuesEntry, pending == .none { entering = false }
                return handled
            case .g:
                let handled = try gShifted(key)
                if handled, pending == .none { entering = false }
                return handled
            }
        } catch let e as CalcError {
            error = e.code
            entering = false
            if !e.keepsWindow { windowOffset = 0 }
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
                if storing { storeIndex(x); finishKeepingWindow() } else { try recall(indexWord()) }
                return true
            }
            let index: Int
            do {
                if key == .rs {  // (i)
                    index = try indirectIndex()
                } else if let d = key.digit {
                    index = d
                } else {
                    return false
                }
                _ = try checkRegister(index)
            } catch var failure as CalcError {
                failure.keepsWindow = storing
                throw failure
            }
            if storing { setRegister(index, x); finishKeepingWindow() } else { try recall(register(index)) }
            return true
        case .stoDot, .rclDot:
            guard let d = key.digit else { return false }
            do {
                _ = try checkRegister(16 + d)
            } catch var failure as CalcError {
                failure.keepsWindow = pend == .stoDot
                throw failure
            }
            if pend == .stoDot { setRegister(16 + d, x); finishKeepingWindow() } else { try recall(register(16 + d)) }
            return true
        case .float:
            if key == .dot {
                setFloat(decimals: floatDecimals, scientific: true)
                return true
            }
            guard let d = key.digit else { return false }
            guard d <= 9 else { throw CalcError(code: 1, keepsWindow: true) }
            setFloat(decimals: d, scientific: false)
            return true
        case .window:
            guard let d = key.digit else { return false }
            guard d <= 7 else { throw CalcError(code: 1, keepsWindow: true) }
            windowOffset = 8 * d
            return true
        case .setFlag, .clearFlag, .testFlag:
            guard let d = key.digit else { return false }
            guard d <= 5 else { throw CalcError(code: 1, keepsWindow: true) }
            if pend == .setFlag { flags[d] = true }
            if pend == .clearFlag { flags[d] = false }
            if pend == .testFlag, !flags[d] { skipLine(false) }
            liftEnabled = true  // like any function that is not CLx or ENTER
            return true
        case .gsb, .gto:
            if pend == .gto, key == .dot {
                lineDigits = []
                pending = .gotoLine
                return true
            }
            guard let label = try labelNumber(for: key) else { return false }
            let line = try findLabel(label, from: pc)
            finishKeepingWindow()
            pc = line
            // GSB and GTO from the keyboard both drop pending returns.
            returnStack = []
            if pend == .gsb {
                transient = .line(line)
                heldAction = .run
            }
            return true
        case .gotoLine:
            guard let d = key.digit else { return false }
            guard d < 10 else { throw CalcError(code: 1, keepsWindow: true) }
            lineDigits.append(d)
            guard lineDigits.count == 3 else {
                pending = .gotoLine
                return true
            }
            let line = lineDigits.reduce(0) { $0 * 10 + $1 }
            guard line <= program.count else { throw CalcError(code: 4, keepsWindow: true) }
            pc = line
            returnStack = []
            return true
        case .label:
            // LBL does nothing from the keyboard, except to enable stack lift.
            guard key.digit != nil else { return false }
            liftEnabled = true
            return true
        case .ignoredDigit:
            // WINDOW does nothing in Floating Point mode, but still checks its digit.
            guard let d = key.digit else { return false }
            guard d <= 7 else { throw CalcError(code: 1, keepsWindow: true) }
            return true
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
            // With flag 3 set, a decimal number backspaced down to zero is cleared outright.
            let clears = flags[3] && base == .dec && x < 10
            if entering, entryDigitCount > 1, !clears {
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
        case .rs:  // shows where it will start while held, and runs on release
            entering = false  // stack lift stays as it was
            if takeReturnToLineZero() {
                transient = .line(0)
                heldAction = .runPastLineZero
            } else {
                transient = .line(nextLine)
                heldAction = .run
            }
        case .sst:  // shows the line while held, and executes it on release
            if takeReturnToLineZero() {
                transient = .line(0)
                heldAction = .stepPastLineZero
            } else {
                transient = .line(nextLine)
                heldAction = .step
            }
        default: return false  // "." outside Floating Point mode
        }
        return true
    }

    private static let floatActiveF: Set<Key> = [
        .gsb, .gto, .rollDown, .swap, .bsp, .d1, .d2, .d3, .rcl, .d0, .dot, .chs, .rs, .sst,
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
            let recalled = register(i)
            try checkFloatFormat(recalled)
            setRegister(i, x)
            x = recalled & mask
            finish()
        case .gto:  // x≷I
            let recalled = try indexWord()
            storeIndex(x)
            x = recalled & mask
            finish()
        case .hex: show(.hex)
        case .dec: show(.dec)
        case .oct: show(.oct)
        case .bin: show(.bin)
        case .d4: try bitOp(set: true)
        case .d5: try bitOp(set: false)
        case .d6:  // B?, which passes over a program line when the bit is clear
            let bit = try bitNumber()
            let isSet = y & (1 << bit) != 0
            lastX = x
            drop(result: y)
            if !isSet { skipLine(false) }
        case .rollDown:  // CLEAR PRGM — in Run mode this only returns to the top of memory
            pc = 0
            returnStack = []
            liftEnabled = true
        case .swap:  // CLEAR REG clears the Index register along with the storage registers
            memory = [UInt8](repeating: 0, count: Calculator.memoryDigits)
            indexBits = 0
        case .bsp:  // CLEAR PREFIX — prefix already cancelled; shows the full mantissa in Floating Point mode
            if floatMode, let value = DecimalFloat(word: x) {
                transient = .text(String(repeating: "0", count: value.isZero ? 9 : 0) + String(value.mantissa))
            }
        case .enter: pending = .window
        case .d1, .d2, .d3:
            complement = key == .d1 ? .ones : (key == .d2 ? .twos : .unsigned)
            windowOffset = 0
        case .sto: try setWordSize()
        case .d0: transient = .text(memoryText)
        case .dot: transient = .text(statusText)
        case .rcl: pending = .float
        case .chs:  // EEX
            guard floatMode else { return false }
            return enterExponent()
        case .sst: try recall(indexWord())  // I
        case .rs: try recall(register(try indirectIndex()))  // (i)
        default: return false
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
            flags[5] = result.overflow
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
        case .rcl:  // > scrolls on even past the last digit, leaving the display empty
            windowOffset = min(windowOffset + 1, 255)
        case .d1, .d2, .d3, .subtract, .d0, .dot, .chs, .add:
            // A test that fails passes over a program line, from the keyboard as in a program.
            liftEnabled = true
            if !(try comparison(key)) { skipLine(false) }
        case .gsb:  // RTN
            pc = 0
            returnStack = []
            liftEnabled = true
        case .gto: pending = .label  // LBL
        case .hex:  // DSZ
            if try countIndex(by: -1) { skipLine(false) }
            liftEnabled = true
        case .dec:  // ISZ
            if try countIndex(by: 1) { skipLine(false) }
            liftEnabled = true
        case .rs:  // P/R
            programMode = true
            entryKeys = []
        case .sst:  // BST
            pc = pc == 0 ? program.count : pc - 1
            transient = .line(pc)
        case .swap: break  // PSE
        default: return false
        }
        return true
    }

    /// SHOW: displays X in another base while the key is held. Showing a base other than
    /// the current one returns the display to window 0; showing the current one doesn't.
    mutating func show(_ shown: Base) {
        if shown != base { windowOffset = 0 }
        transient = .show(shown)
    }

    // MARK: - Stack

    mutating func finish() {
        entering = false
        liftEnabled = true
        windowOffset = 0
    }

    /// The line that will execute next. Line 000 is the end of memory as well as its top:
    /// from there it is the line a pending return goes back to, or line 001 if there is one.
    /// A return to the end of memory shows as line 000.
    var nextLine: Int {
        guard pc == 0 || pc > program.count else { return pc }
        if let pending = returnStack.last { return pending > program.count ? 0 : pending }
        return program.isEmpty ? 0 : 1
    }

    /// For the functions that end digit entry but leave a scrolled display where it is:
    /// storing, and moving around or starting a program.
    mutating func finishKeepingWindow() {
        entering = false
        liftEnabled = true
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
        if floatMode {
            leaveFloatMode()
            liftEnabled = true
        }
        base = newBase
        // A base key ends digit entry but leaves stack lift as it was: after CLx or
        // ENTER the next number still replaces X.
        entering = false
        windowOffset = 0
    }

    func indirectIndex() throws -> Int {
        if floatMode {
            guard let index = try floatValue(indexWord()).integerPart else { throw CalcError(code: 3) }
            return try checkRegister(index)
        }
        // The register number is the absolute value of the whole Index register.
        let magnitude = indexSignMagnitude.magnitude
        guard magnitude < UInt128(Calculator.memoryDigits) else { throw CalcError(code: 3) }
        return try checkRegister(Int(magnitude))
    }

    /// Error 3 if the register doesn't exist, including when program lines have taken its memory.
    func checkRegister(_ index: Int) throws -> Int {
        guard index < availableRegisters else { throw CalcError(code: 3) }
        return index
    }

    /// Four-bit digits per storage register at the current word size.
    var registerDigits: Int { (wordSize + 3) / 4 }

    /// The contents of a storage register, as stored: not yet masked to the word size.
    func register(_ index: Int) -> UInt64 {
        let start = index * registerDigits
        var value: UInt64 = 0
        for offset in (0..<registerDigits).reversed() {
            value = value << 4 | UInt64(memory[start + offset])
        }
        return value
    }

    mutating func setRegister(_ index: Int, _ value: UInt64) {
        let start = index * registerDigits
        for offset in 0..<registerDigits {
            memory[start + offset] = UInt8(truncatingIfNeeded: value >> UInt64(4 * offset)) & 0xF
        }
    }

    mutating func recall(_ word: UInt64) throws {
        try checkFloatFormat(word)
        push(word & mask)
        finish()
    }

    // MARK: - Index register

    static let indexMask: UInt128 = (1 << 68) - 1

    var indexBits: UInt128 {
        get { UInt128(indexHigh & 0xF) << 64 | UInt128(indexRegister) }
        set {
            indexRegister = UInt64(truncatingIfNeeded: newValue)
            indexHigh = UInt8(truncatingIfNeeded: newValue >> 64) & 0xF
        }
    }

    /// The Index register as a 68-bit number in the current complement mode.
    var indexSignMagnitude: (negative: Bool, magnitude: UInt128) {
        let bits = indexBits
        guard complement != .unsigned, bits >> 67 != 0 else { return (false, bits) }
        return complement == .twos
            ? (true, (0 &- bits) & Self.indexMask)
            : (true, ~bits & Self.indexMask)
    }

    mutating func setIndex(negative: Bool, magnitude: UInt128) {
        if !negative || (magnitude == 0 && complement != .ones) {
            indexBits = magnitude & Self.indexMask
        } else {
            indexBits = (complement == .ones ? ~magnitude : 0 &- magnitude) & Self.indexMask
        }
    }

    /// STO I. An integer is widened to 68 bits with its sign; a floating-point number is kept as it is.
    mutating func storeIndex(_ word: UInt64) {
        if floatMode {
            indexBits = UInt128(word)
        } else {
            let (negative, magnitude) = signMagnitude(word)
            setIndex(negative: negative, magnitude: UInt128(magnitude))
        }
    }

    /// The Index register as a word for RCL I: its low bits in Integer mode, and in
    /// Floating Point mode its contents if they are a floating-point number.
    func indexWord() throws -> UInt64 {
        if floatMode {
            guard indexHigh & 0xF == 0 else { throw CalcError(code: 6) }
            _ = try floatValue(indexRegister)
            return indexRegister
        }
        return indexRegister & mask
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
        // Changing the format in Floating Point mode leaves stack lift as it was.
        let converting = !floatMode
        if converting {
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
        entering = false
        windowOffset = 0
        if converting { liftEnabled = true }
    }

    /// Returning to Integer mode: X becomes y × 2^x with a 32-bit mantissa in Y and the exponent in X.
    mutating func leaveFloatMode() {
        let value = DecimalFloat(word: x) ?? .zero
        let (mantissa, exponent) = value.binaryParts
        floatMode = false
        let signed = complement != .unsigned
        // The mantissa and exponent take X and a new level: what was in Y and Z moves up.
        t = z
        z = y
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
                // Changing the sign of zero does nothing, not even to stack lift.
                let value = try floatValue(x)
                if value.isZero {
                    entering = false
                    windowOffset = 0
                } else {
                    x = value.negated.word
                    finish()
                }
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

    var statusText: String {
        let bits = [3, 2, 1, 0].map { flags[$0] ? "1" : "0" }.joined()
        // Shown one position in from the left, as on the real display.
        return " \(complement.rawValue)-\(String(format: "%02d", wordSize))-\(bits)"
    }

    /// Whether numbers are shown as wide as the word: flag 3, in every base but decimal.
    var padsToWordSize: Bool { flags[3] && base != .dec }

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

    /// Floating-point numbers and program lines with the point and the comma exchanged,
    /// after ON `.`. The points beside the base letter in Integer mode stay as they are.
    private func marked(_ cells: [LCD.Cell]) -> [LCD.Cell] {
        guard marksSwapped == true else { return cells }
        return cells.map { LCD.Cell(char: $0.char, dot: $0.comma, comma: $0.dot) }
    }

    var lcd: LCD {
        var display = LCD()
        // Switched on, the display stays blank until ON is let go.
        guard isOn, wakingWithOn == nil else { return display }
        if selfTest == true { return .everythingLit }
        // A program line shown in Run mode, as BST does, lights PRGM while it is up.
        var shownLine: Int?
        if case .line(let line) = transient { shownLine = line }
        display.prgm = programMode || shownLine != nil
        display.f = prefix == .f
        display.g = prefix == .g
        display.carry = flags[4]
        display.outOfRange = flags[5]

        var text: String?
        if let error {
            text = " Error \(error)"  // one position in from the left, as the real display has it
        } else if case .text(let message) = transient {
            text = message
        }
        // "R" is the raised r of "running", a different shape from the r in "Error".
        if text == nil, running { text = " Running" }
        if let text {
            for (i, ch) in text.prefix(LCD.cellCount - 1).enumerated() { display.cells[i + 1].char = ch }
        } else if programMode || shownLine != nil {
            display.cells = marked(lineCells(shownLine ?? pc))
            // The original shows an F at line 000 while a subroutine return is pending.
            if (shownLine ?? pc) == 0, !returnStack.isEmpty {
                display.cells[LCD.cellCount - 1].char = "F"
            }
        } else if case .show(let shownBase) = transient {
            display.cells = numberCells(x, shownBase, offset: windowOffset)
        } else if floatMode {
            display.cells = marked(
                entering
                    ? floatEntry.cells
                    : (DecimalFloat(word: x) ?? .zero).cells(decimals: floatDecimals, scientific: scientific))
        } else {
            display.cells = numberCells(
                x, base, offset: windowOffset, minimumDigits: entering && !padsToWordSize ? entryDigitCount : 0)
        }
        return display
    }
}
