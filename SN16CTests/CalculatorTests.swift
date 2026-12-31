// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import AVFoundation
import Foundation
import SwiftUI
import Testing
@testable import SN16C

struct CalculatorTests {
    /// Types a number using the digit keys for the current base.
    private func type(_ text: String, into calc: inout Calculator) {
        let keys: [Character: Key] = [
            "0": .d0, "1": .d1, "2": .d2, "3": .d3, "4": .d4, "5": .d5, "6": .d6, "7": .d7,
            "8": .d8, "9": .d9, "A": .a, "B": .b, "C": .c, "D": .d, "E": .e, "F": .f,
        ]
        for ch in text { calc.press(keys[ch]!) }
    }

    /// Presses the keys and leaves the last one down, for displays that last only
    /// while a key is held.
    private func hold(_ keys: Key..., on calc: inout Calculator) {
        for key in keys.dropLast() { calc.press(key) }
        if let last = keys.last { calc.keyDown(last) }
    }

    private func press(_ keys: Key..., on calc: inout Calculator) {
        for key in keys { calc.press(key) }
    }

    @Test func powerOnState() {
        var calc = Calculator()
        #expect(calc.lcd.text == "0 h")
        hold(.shiftF, .dot, on: &calc)
        #expect(calc.lcd.text == "2-16-0000")
    }

    @Test func rpnArithmetic() {
        var calc = Calculator()
        calc.press(.dec)
        type("12", into: &calc)
        calc.press(.enter)
        type("30", into: &calc)
        calc.press(.add)
        #expect(calc.lcd.text == "42 d")
        type("5", into: &calc)
        calc.press(.subtract)
        #expect(calc.lcd.text == "37 d")
        calc.press(.hex)
        #expect(calc.lcd.text == "25 h")
    }

    /// Manual p. 32: 32767 shrinks to -1 at word size 8, then becomes 255 at 16.
    @Test func wordSizeChange() {
        var calc = Calculator()
        calc.press(.dec)
        type("32767", into: &calc)
        calc.press(.enter)
        type("8", into: &calc)
        press(.shiftF, .sto, on: &calc)
        #expect(calc.lcd.text == "-1 d")
        type("16", into: &calc)
        press(.shiftF, .sto, on: &calc)
        #expect(calc.lcd.text == "255 d")
    }

    /// Manual p. 34: windows and scrolling of a nine-digit binary number.
    @Test func windowsAndScrolling() {
        var calc = Calculator()
        calc.press(.bin)
        type("11111111", into: &calc)
        calc.press(.enter)
        #expect(calc.lcd.text == "11111111 b")
        type("1", into: &calc)
        calc.press(.add)
        #expect(calc.lcd.text == "00000000 .b")
        press(.shiftG, .rcl, on: &calc)
        #expect(calc.lcd.text == "10000000 b.")
        press(.shiftF, .enter, .d1, on: &calc)
        #expect(calc.lcd.text == "1 b.")
        press(.shiftF, .enter, .d0, on: &calc)
        #expect(calc.lcd.text == "00000000 .b")
    }

    @Test func carryAndOutOfRange() {
        var calc = Calculator()
        type("7FFF", into: &calc)
        calc.press(.enter)
        type("1", into: &calc)
        calc.press(.add)
        #expect(calc.x == 0x8000)
        #expect(calc.flags[5])
        #expect(!calc.flags[4])

        type("FFFF", into: &calc)
        calc.press(.enter)
        type("1", into: &calc)
        calc.press(.add)
        #expect(calc.x == 0)
        #expect(calc.flags[4])
        #expect(!calc.flags[5])
    }

    @Test func onesComplementSubtraction() {
        var calc = Calculator()
        press(.shiftF, .d1, .dec, on: &calc)
        type("3", into: &calc)
        calc.press(.enter)
        type("5", into: &calc)
        calc.press(.subtract)
        #expect(calc.lcd.text == "-2 d")
        #expect(calc.x == 0xFFFD)
    }

    @Test func divisionSetsCarryOnRemainder() {
        var calc = Calculator()
        calc.press(.dec)
        type("7", into: &calc)
        press(.chs, .enter, on: &calc)
        type("2", into: &calc)
        calc.press(.divide)
        #expect(calc.lcd.text == "-3 d")
        #expect(calc.flags[4])

        type("0", into: &calc)
        calc.press(.divide)
        #expect(calc.lcd.text == "Error 0")
        calc.press(.enter)  // any key clears the error
        #expect(calc.lcd.text == "0 d")
    }

    @Test func shiftsAndRotates() {
        var calc = Calculator()
        type("8001", into: &calc)
        press(.shiftF, .a, on: &calc)  // SL
        #expect(calc.x == 0x0002)
        #expect(calc.flags[4])
        press(.shiftG, .d, on: &calc)  // RRC pulls the carry back in
        #expect(calc.x == 0x8001)
        #expect(!calc.flags[4])
        press(.shiftG, .b, on: &calc)  // ASR keeps the sign
        #expect(calc.x == 0xC000)
        press(.shiftF, .c, on: &calc)  // RL
        #expect(calc.x == 0x8001)
    }

    @Test func masksAndBits() {
        var calc = Calculator()
        type("4", into: &calc)
        press(.shiftF, .d7, on: &calc)  // MASKL
        #expect(calc.x == 0xF000)
        type("4", into: &calc)
        press(.shiftF, .d8, on: &calc)  // MASKR
        #expect(calc.x == 0x000F)
        press(.shiftF, .add, on: &calc)  // OR
        #expect(calc.x == 0xF00F)
        press(.shiftG, .d7, on: &calc)  // #B
        #expect(calc.x == 8)
        type("0", into: &calc)
        press(.shiftF, .d4, on: &calc)  // SB bit 0
        #expect(calc.x == 9)
        press(.shiftF, .subtract, on: &calc)  // NOT
        #expect(calc.x == 0xFFF6)
    }

    @Test func leftJustify() {
        var calc = Calculator()
        type("1F", into: &calc)
        press(.shiftG, .a, on: &calc)
        #expect(calc.x == 11)
        #expect(calc.y == 0xF800)
    }

    @Test func storeAndRecall() {
        var calc = Calculator()
        type("AB", into: &calc)
        press(.sto, .d5, on: &calc)
        press(.sto, .dot, .f, on: &calc)
        press(.shiftG, .bsp, on: &calc)  // CLx
        press(.rcl, .d5, on: &calc)
        #expect(calc.x == 0xAB)
        #expect(calc.register(31) == 0xAB)

        type("5", into: &calc)
        press(.sto, .sst, on: &calc)  // STO I
        press(.rcl, .rs, on: &calc)  // RCL (i) -> R5
        #expect(calc.x == 0xAB)
    }

    @Test func doubleMultiplyAndDivide() {
        var calc = Calculator()
        type("FFFF", into: &calc)
        press(.shiftF, .d3, on: &calc)  // unsigned
        calc.press(.enter)
        type("FFFF", into: &calc)
        press(.shiftG, .multiply, on: &calc)  // DBL×: FFFE0001
        #expect(calc.x == 0xFFFE)
        #expect(calc.y == 0x0001)

        // Divide it back: keying the divisor lifts the low word to Z and the high word to Y.
        type("FFFF", into: &calc)
        press(.shiftG, .divide, on: &calc)  // DBL÷
        #expect(calc.x == 0xFFFF)
    }

    @Test func leadingZerosFlag() {
        var calc = Calculator()
        type("1F", into: &calc)
        press(.shiftG, .d4, .d3, on: &calc)  // SF 3
        #expect(calc.lcd.text == "001F h")
        press(.shiftG, .d5, .d3, on: &calc)  // CF 3
        #expect(calc.lcd.text == "1F h")
    }

    @Test func squareRoot() {
        var calc = Calculator()
        calc.press(.dec)
        type("17", into: &calc)
        press(.shiftG, .oct, on: &calc)
        #expect(calc.lcd.text == "4 d")
        #expect(calc.flags[4])
    }

    @Test func stateRoundTripsThroughJSON() throws {
        var calc = Calculator()
        type("BEEF", into: &calc)
        calc.press(.enter)
        let data = try JSONEncoder().encode(calc)
        #expect(try JSONDecoder().decode(Calculator.self, from: data) == calc)
    }

    // MARK: - Floating Point mode

    /// A calculator in Floating Point mode showing `decimals` places, with an empty stack.
    private func floatCalculator(decimals: Key = .d4) -> Calculator {
        var calc = Calculator()
        press(.shiftF, .rcl, decimals, on: &calc)
        return calc
    }

    private func typeFloat(_ text: String, into calc: inout Calculator) {
        for ch in text {
            if ch == "." { calc.press(.dot) } else { type(String(ch), into: &calc) }
        }
    }

    /// Manual p. 57: 25E47 hex × 2^0 becomes 155,207.00.
    @Test func floatConversionFromInteger() {
        var calc = Calculator()
        press(.shiftF, .d2, on: &calc)
        type("0", into: &calc)
        press(.shiftF, .sto, on: &calc)  // word size 64
        type("25E47", into: &calc)
        calc.press(.enter)
        type("0", into: &calc)
        press(.shiftF, .rcl, .d2, on: &calc)
        #expect(calc.lcd.text == "155,207.00")
        #expect(calc.wordSize == 56)
        #expect(calc.y == 0)
        hold(.shiftF, .dot, on: &calc)
        #expect(calc.lcd.text == "2-56-0000")
    }

    /// Manual p. 59: 1.284 × 10^-17 becomes 3973787526 × 2^-88.
    @Test func floatConversionToInteger() {
        var calc = floatCalculator()
        typeFloat("1.284", into: &calc)
        #expect(calc.lcd.text == "1.284")
        press(.shiftF, .chs, on: &calc)  // EEX
        #expect(calc.lcd.text == "1.284    00")
        typeFloat("17", into: &calc)
        calc.press(.chs)
        #expect(calc.lcd.text == "1.284   -17")
        calc.press(.dec)
        #expect(calc.lcd.text == "-88 d")
        calc.press(.swap)
        #expect(calc.lcd.text == "73787526 .d")
        press(.shiftF, .enter, .d1, on: &calc)
        #expect(calc.lcd.text == "39 d.")
    }

    /// Manual p. 60: 1 round-trips to 80000000 hex × 2^-31.
    @Test func floatRoundTripOfOne() {
        var calc = Calculator()
        type("1", into: &calc)
        calc.press(.enter)
        type("0", into: &calc)
        press(.shiftF, .rcl, .d4, on: &calc)
        #expect(calc.lcd.text == "1.0000")
        calc.press(.hex)
        #expect(calc.lcd.text == "FFFFFFE1 .h")
        calc.press(.swap)
        #expect(calc.lcd.text == "80000000 h")
    }

    @Test func floatArithmeticIsDecimal() {
        var calc = floatCalculator(decimals: .d9)
        typeFloat(".1", into: &calc)
        calc.press(.enter)
        typeFloat(".2", into: &calc)
        calc.press(.add)
        #expect(calc.lcd.text == "0.300000000")
        #expect(DecimalFloat(word: calc.x) == DecimalFloat(mantissa: 3_000_000_000, exponent: -1))

        typeFloat("2", into: &calc)
        calc.press(.enter)
        typeFloat("3", into: &calc)
        calc.press(.divide)
        #expect(calc.lcd.text == "0.666666667")
        press(.shiftG, .bin, on: &calc)  // 1/x
        #expect(calc.lcd.text == "1.500000000")
    }

    /// Manual p. 58: √45 shows 6.708 in FIX 3, with mantissa 6708203932.
    @Test func floatSquareRootAndMantissa() {
        var calc = floatCalculator(decimals: .d3)
        typeFloat("45", into: &calc)
        press(.shiftG, .oct, on: &calc)
        #expect(calc.lcd.text == "6.708")
        hold(.shiftF, .bsp, on: &calc)
        #expect(calc.lcd.text == "6708203932")
    }

    @Test func floatDisplayFormats() {
        var calc = floatCalculator(decimals: .d2)
        typeFloat("1234567.891", into: &calc)
        calc.press(.enter)
        #expect(calc.lcd.text == "1,234,567.89")
        calc.press(.chs)
        #expect(calc.lcd.text == "-1,234,567.89")
        press(.shiftF, .rcl, .dot, on: &calc)  // scientific
        #expect(calc.lcd.text == "-1.234567 06")  // scientific cuts off, it does not round
        press(.shiftF, .rcl, .d0, on: &calc)
        #expect(calc.lcd.text == "-1,234,568.")

        // Too small for FIX 2: it gets as many places as it needs to show a digit.
        typeFloat(".0001", into: &calc)
        calc.press(.enter)
        press(.shiftF, .rcl, .d2, on: &calc)
        #expect(calc.lcd.text == "0.0001")
    }

    @Test func floatOverflowAndErrors() {
        var calc = floatCalculator()
        press(.shiftF, .chs, on: &calc)  // EEX alone keys in 1
        typeFloat("60", into: &calc)
        calc.press(.enter)
        calc.press(.multiply)
        #expect(DecimalFloat(word: calc.x) == DecimalFloat(mantissa: 9_999_999_999, exponent: 99))
        #expect(calc.flags[5])

        typeFloat("0", into: &calc)
        calc.press(.divide)
        #expect(calc.lcd.text == "Error 0")
        calc.press(.enter)

        typeFloat("4", into: &calc)
        calc.press(.chs)
        press(.shiftG, .oct, on: &calc)
        #expect(calc.lcd.text == "Error 0")
    }

    @Test func floatRegistersRejectIntegerContents() {
        var calc = Calculator()
        type("ABCD", into: &calc)
        press(.sto, .d0, on: &calc)
        press(.shiftF, .rcl, .d4, on: &calc)
        press(.rcl, .d0, on: &calc)
        #expect(calc.lcd.text == "Error 6")
        calc.press(.enter)

        typeFloat("2.5", into: &calc)
        press(.sto, .d2, on: &calc)
        press(.shiftG, .bsp, on: &calc)
        press(.rcl, .d2, on: &calc)
        #expect(calc.lcd.text == "2.5000")
    }

    @Test func floatDisablesBitOperations() {
        var calc = floatCalculator()
        typeFloat("3", into: &calc)
        let hexDigit = calc.press(.a)
        calc.press(.shiftF)
        let shiftLeft = calc.press(.a)
        calc.press(.shiftG)
        let bitCount = calc.press(.d7)
        #expect(!hexDigit && !shiftLeft && !bitCount)
        #expect(calc.lcd.text == "3")
    }

    // MARK: - Programming

    /// Keys in the manual's concatenation program (p. 74) under label A.
    private func loadConcatenationProgram(into calc: inout Calculator) {
        press(.shiftG, .rs, on: &calc)  // P/R
        press(.shiftF, .rollDown, on: &calc)  // CLEAR PRGM
        press(.shiftG, .gto, .a, on: &calc)  // LBL A
        press(.hex, .d2, .d0, on: &calc)
        press(.shiftF, .sto, on: &calc)  // WSIZE
        press(.shiftG, .enter, on: &calc)  // LSTx
        press(.shiftF, .b, on: &calc)  // SR
        press(.shiftF, .e, on: &calc)  // RLn
        press(.shiftF, .add, on: &calc)  // OR
        press(.shiftG, .gsb, on: &calc)  // RTN
    }

    /// Manual pp. 73–75: line displays while keying in, then the result of running it.
    @Test func programEntryAndRun() {
        var calc = Calculator()
        press(.shiftG, .rs, on: &calc)
        #expect(calc.lcd.text == "000-")
        #expect(calc.lcd.prgm)
        press(.shiftG, .gto, .a, on: &calc)
        #expect(calc.lcd.text == "001-43,22, A")
        calc.press(.hex)
        #expect(calc.lcd.text == "002-    23")
        calc.press(.d2)
        #expect(calc.lcd.text == "003-     2")
        press(.shiftG, .rs, on: &calc)  // back to Run mode; the loader starts from there

        loadConcatenationProgram(into: &calc)
        #expect(calc.lcd.text == "010- 43 21")
        press(.sst, .sst, .sst, .sst, .sst, .sst, on: &calc)  // wraps past the end to 000, then on to 005
        #expect(calc.lcd.text == "005- 42 44")
        press(.sst, .sst, on: &calc)
        #expect(calc.lcd.text == "007-  42 b")
        press(.shiftG, .rs, on: &calc)
        #expect(!calc.lcd.prgm)

        type("FFFE", into: &calc)
        calc.press(.enter)
        type("DDDC", into: &calc)
        press(.gsb, .a, on: &calc)
        #expect(calc.lcd.text == "Running")  // R is the raised r the real display uses here
        calc.run()
        #expect(calc.lcd.text == "dddCFFFE h")
        #expect(calc.wordSize == 32)
        #expect(calc.pc == 0)
    }

    /// Manual pp. 84–85: edit the word size from 20 hex to 8, then single-step it.
    @Test func programEditingAndSingleStep() {
        var calc = Calculator()
        loadConcatenationProgram(into: &calc)
        press(.gto, .dot, .d0, .d0, .d4, on: &calc)
        #expect(calc.lcd.text == "004-     0")
        press(.bsp, .bsp, on: &calc)
        #expect(calc.lcd.text == "002-    23")
        calc.press(.d8)
        #expect(calc.lcd.text == "003-     8")
        #expect(calc.program.count == 9)
        press(.shiftG, .rs, on: &calc)

        type("4", into: &calc)
        press(.shiftF, .sto, on: &calc)  // word size 4
        type("7", into: &calc)
        calc.press(.enter)
        type("6", into: &calc)
        press(.gto, .a, on: &calc)
        #expect(calc.pc == 1)
        for _ in 0..<7 { calc.press(.sst) }
        #expect(calc.lcd.text == "60 h")  // after RLn
        calc.press(.sst)
        #expect(calc.lcd.text == "67 h")
        #expect(calc.wordSize == 8)
        calc.press(.sst)  // RTN
        #expect(calc.pc == 0)
    }

    /// Manual pp. 91–93: checksum of ten registers using RCL (i), a DSZ loop and the carry.
    @Test func programChecksumLoop() {
        var calc = Calculator()
        press(.shiftG, .rs, on: &calc)
        press(.shiftG, .gto, .d, on: &calc)  // LBL D
        press(.shiftF, .d3, .d4, on: &calc)  // UNSGN, 4
        press(.shiftF, .sto, on: &calc)  // WSIZE
        press(.hex, .a, .sto, .sst, on: &calc)  // HEX, A, STO I
        press(.d0, .enter, on: &calc)
        press(.shiftG, .gto, .d0, on: &calc)  // LBL 0
        press(.rcl, .rs, on: &calc)  // RCL (i)
        #expect(calc.lcd.text == "011- 45 31")
        press(.shiftG, .d7, .add, .swap, .d0, on: &calc)  // #B, +, x≷y, 0
        press(.shiftG, .c, .add, .swap, on: &calc)  // RLC, +, x≷y
        press(.shiftG, .hex, on: &calc)  // DSZ
        press(.gto, .d0, on: &calc)
        #expect(calc.lcd.text == "020-  22 0")
        press(.shiftG, .gsb, on: &calc)  // RTN
        press(.shiftG, .rs, on: &calc)

        press(.shiftF, .d3, .d4, on: &calc)
        press(.shiftF, .sto, on: &calc)
        let values: [(Key, Key)] = [
            (.a, .d1), (.d7, .d2), (.b, .d3), (.d1, .d4), (.d3, .d5),
            (.d, .d6), (.a, .d7), (.d2, .d8), (.d, .d9), (.d6, .a),
        ]
        for (value, register) in values { press(value, .sto, register, on: &calc) }

        press(.gsb, .d, on: &calc)
        calc.run()
        #expect(calc.error == nil)
        #expect(calc.lcd.text == "6 h")
        calc.press(.swap)
        #expect(calc.lcd.text == "1 h")
    }

    @Test func programConditionalsAndSubroutines() {
        var calc = Calculator()
        calc.press(.dec)
        press(.shiftG, .rs, on: &calc)
        // LBL 1: count X down to zero, calling LBL 2 (adds one to R0) each time round.
        press(.shiftG, .gto, .d1, on: &calc)
        press(.gsb, .d2, on: &calc)
        press(.d1, .subtract, on: &calc)
        press(.shiftG, .dot, on: &calc)  // x≠0
        press(.gto, .d1, on: &calc)
        press(.rcl, .d0, on: &calc)
        press(.shiftG, .gsb, on: &calc)  // RTN
        press(.shiftG, .gto, .d2, on: &calc)
        press(.rcl, .d0, .d1, .add, .sto, .d0, on: &calc)
        press(.shiftG, .rollDown, on: &calc)  // R↑ … then R↓ to drop the sum again
        press(.rollDown, .rollDown, on: &calc)
        press(.shiftG, .gsb, on: &calc)
        press(.shiftG, .rs, on: &calc)

        type("5", into: &calc)
        press(.gsb, .d1, on: &calc)
        calc.run()
        #expect(calc.error == nil)
        #expect(calc.register(0) == 5)
        #expect(calc.lcd.text == "5 d")

        // A missing label is Error 4; any key clears it.
        press(.gsb, .f, on: &calc)
        #expect(calc.lcd.text == "Error 4")
        calc.press(.enter)
    }

    @Test func programSubroutineDepthAndStop() {
        var calc = Calculator()
        press(.shiftG, .rs, on: &calc)
        press(.shiftG, .gto, .d1, on: &calc)
        press(.gsb, .d1, on: &calc)  // calls itself for ever
        press(.shiftG, .gto, .d2, on: &calc)
        press(.d7, .rs, .d8, on: &calc)  // R/S in the middle
        press(.shiftG, .rs, on: &calc)

        press(.gsb, .d1, on: &calc)
        calc.run()
        #expect(calc.lcd.text == "Error 5")
        calc.press(.enter)

        press(.gsb, .d2, on: &calc)
        calc.run()
        #expect(calc.lcd.text == "7 h")
        calc.press(.rs)  // resume after the stop
        calc.run()
        #expect(calc.lcd.text == "8 h")
    }

    @Test func programMemoryAllocation() {
        var calc = Calculator()
        hold(.shiftF, .d0, on: &calc)
        #expect(calc.lcd.text == "P-0  r-101")
        press(.shiftG, .rs, .d1, on: &calc)
        hold(.shiftF, .d0, on: &calc)
        #expect(calc.lcd.text == "P-6  r-098")
    }

    @Test func keyClickIsAPlayableSound() throws {
        let wav = KeySound.clickWAV()
        let player = try AVAudioPlayer(data: wav)
        #expect(player.duration > 0.03 && player.duration < 0.05)
        #expect(player.numberOfChannels == 1)
    }

    // MARK: - Behaviour confirmed against the HP-16C's own firmware

    @Test func digitEntryKeepsAPositionForEveryKey() {
        var calc = Calculator()
        press(.d0, .d0, .d7, on: &calc)
        #expect(calc.lcd.text == "007 h")
        calc.press(.enter)
        #expect(calc.lcd.text == "7 h")

        // 65535 at word size 16 is -1, shown across the five digits keyed.
        calc.press(.dec)
        type("65535", into: &calc)
        #expect(calc.lcd.text == "-00001 d")
        calc.press(.d9)  // a sixth digit doesn't fit and is ignored
        #expect(calc.lcd.text == "-00001 d")
    }

    @Test func minusSignShowsOnNumbersWiderThanTheDisplay() {
        var calc = Calculator()
        press(.d2, .d0, .shiftF, .sto, .dec, on: &calc)  // word size 32
        type("2147483647", into: &calc)
        calc.press(.chs)
        #expect(calc.lcd.text == "-47483647 .d")
    }

    @Test func changeSignSavesLastX() {
        var calc = Calculator()
        type("8", into: &calc)
        press(.chs, .shiftG, .enter, on: &calc)  // CHS, LSTx
        #expect(calc.lcd.text == "8 h")
    }

    @Test func multiplyOverflowKeepsLowBitsAndSign() {
        var calc = Calculator()
        press(.d2, .d0, .shiftF, .sto, on: &calc)  // word size 32
        type("80000000", into: &calc)
        calc.press(.enter)
        type("8", into: &calc)
        calc.press(.multiply)
        #expect(calc.lcd.text == "80000000 h")
        #expect(calc.flags[5])
    }

    @Test func onesComplementKeepsNegativeZero() {
        var calc = Calculator()
        press(.shiftF, .d1, .d5, .shiftF, .sto, on: &calc)  // 1's complement, word size 5
        type("1F", into: &calc)  // negative zero
        calc.press(.enter)
        type("F", into: &calc)
        calc.press(.multiply)
        #expect(calc.lcd.text == "1F h")
        #expect(!calc.flags[5])

        press(.shiftG, .oct, on: &calc)  // its square root is itself, with no error
        #expect(calc.lcd.text == "1F h")
        type("1", into: &calc)
        calc.press(.divide)
        #expect(calc.lcd.text == "1F h")
    }

    @Test func doubleRemainderFailsWhenQuotientExceeds64Bits() {
        var calc = Calculator()
        press(.shiftF, .d3, .d0, .shiftF, .sto, on: &calc)  // unsigned, word size 64
        type("1", into: &calc)
        calc.press(.enter)  // low word
        type("FFFFFFFFFFFFFFFF", into: &calc)
        calc.press(.enter)  // high word
        type("2", into: &calc)
        press(.shiftG, .d9, on: &calc)  // DBLR
        #expect(calc.lcd.text == "Error 0")
    }

    @Test func floatEntryShowsWhatWasKeyed() {
        var calc = floatCalculator()
        typeFloat("1234", into: &calc)
        #expect(calc.lcd.text == "1,234")  // no point until the point key is pressed
        calc.press(.dot)
        #expect(calc.lcd.text == "1,234.")
        calc.press(.enter)

        typeFloat("09", into: &calc)
        #expect(calc.lcd.text == "09")  // leading zeros stay while keying
        calc.press(.enter)
        #expect(calc.lcd.text == "9.0000")

        // CHS on a mantissa that is still zero does nothing.
        typeFloat("0", into: &calc)
        calc.press(.chs)
        typeFloat("5", into: &calc)
        calc.press(.enter)
        #expect(calc.lcd.text == "5.0000")
    }

    @Test func floatDisplayOfSmallAndCutOffNumbers() {
        var calc = floatCalculator(decimals: .d2)
        typeFloat(".0045", into: &calc)
        calc.press(.enter)
        #expect(calc.lcd.text == "0.005")

        typeFloat("4.28", into: &calc)
        press(.shiftF, .chs, on: &calc)  // EEX
        typeFloat("18", into: &calc)
        press(.chs, .enter, on: &calc)
        #expect(calc.lcd.text == "4.280000-18")  // too small for any FIX: scientific, six places

        press(.shiftF, .rcl, .dot, on: &calc)
        typeFloat("1.9999999", into: &calc)
        calc.press(.enter)
        #expect(calc.lcd.text == "1.999999 00")
    }

    @Test func floatEntryEndsWhenKeyedOutOfRange() {
        var calc = floatCalculator()
        typeFloat("95", into: &calc)
        press(.shiftF, .chs, on: &calc)
        typeFloat("99", into: &calc)
        #expect(calc.lcd.text == "9.999999 99")
        typeFloat("7", into: &calc)  // starts a new number
        #expect(calc.lcd.text == "7")
        calc.press(.swap)
        #expect(calc.lcd.text == "9.999999 99")
    }

    @Test func windowStillTakesItsDigitInFloatMode() {
        var calc = floatCalculator()
        press(.shiftF, .enter, .d1, on: &calc)  // WINDOW 1: inactive, but the 1 is swallowed
        #expect(calc.lcd.text == "0.0000")
        typeFloat("5", into: &calc)
        #expect(calc.lcd.text == "5")
    }

    @Test func firstDigitTooBigForATinyWord() {
        var calc = Calculator()
        press(.shiftF, .d3, .d1, .shiftF, .sto, .oct, on: &calc)  // unsigned, word size 1, octal
        calc.press(.d4)
        #expect(calc.lcd.text == "0 o")
        calc.press(.d1)
        #expect(calc.lcd.text == "1 o")  // replaces the zero rather than following it
    }

    @Test func functionsEndDigitEntryButInactiveOnesDoNot() {
        var calc = Calculator()
        type("5", into: &calc)
        press(.shiftF, .dec, on: &calc)  // SHOW DEC ends digit entry
        type("1", into: &calc)
        #expect(calc.lcd.text == "1 h")
        calc.press(.swap)
        #expect(calc.lcd.text == "5 h")

        // In Floating Point mode SL does nothing at all, so the number carries on.
        var float = floatCalculator()
        typeFloat("3", into: &float)
        press(.shiftF, .a, on: &float)
        typeFloat("5", into: &float)
        #expect(float.lcd.text == "35")
    }

    @Test func scrollingRunsPastTheNumberAndSurvivesStoring() {
        var calc = Calculator()
        type("5", into: &calc)
        calc.press(.enter)
        press(.shiftG, .rcl, on: &calc)  // >
        #expect(calc.lcd.text == "h.")
        press(.sto, .d1, on: &calc)  // storing leaves the display where it is
        #expect(calc.lcd.text == "h.")
        press(.shiftF, .enter, .d8, on: &calc)  // WINDOW 8: Error 1, and still scrolled after
        #expect(calc.lcd.text == "Error 1")
        calc.press(.shiftF)
        #expect(calc.lcd.text == "h.")
        press(.shiftF, .d2, on: &calc)  // changing complement mode goes back to window 0
        #expect(calc.lcd.text == "5 h")
    }

    @Test func indexRegisterIsWiderThanTheWord() {
        var calc = Calculator()
        press(.d8, .shiftF, .sto, on: &calc)  // word size 8
        type("F9", into: &calc)  // -7
        press(.sto, .sst, on: &calc)  // STO I
        press(.d1, .d0, .shiftF, .sto, on: &calc)  // word size 16
        press(.rcl, .sst, on: &calc)
        #expect(calc.lcd.text == "FFF9 h")  // the sign came with it

        // A negative Index register addresses a register by its absolute value.
        type("AB", into: &calc)
        press(.sto, .d3, on: &calc)
        type("FFFD", into: &calc)  // -3
        press(.sto, .sst, .rcl, .rs, on: &calc)  // RCL (i)
        #expect(calc.lcd.text == "Ab h")
    }

    @Test func registersShareMemoryAcrossWordSizes() {
        var calc = Calculator()
        press(.d8, .shiftF, .sto, on: &calc)  // word size 8
        type("12", into: &calc)
        press(.sto, .d0, on: &calc)
        type("34", into: &calc)
        press(.sto, .d1, on: &calc)
        press(.d4, .shiftF, .sto, on: &calc)  // word size 4: the same memory, in halves
        press(.rcl, .d0, on: &calc)
        #expect(calc.lcd.text == "2 h")
        press(.rcl, .d1, on: &calc)
        #expect(calc.lcd.text == "1 h")
        press(.d0, .shiftF, .sto, .d1, .d0, .shiftF, .sto, on: &calc)  // word size 64, then 16
        press(.rcl, .d0, on: &calc)
        #expect(calc.lcd.text == "3412 h")
    }

    @Test func programLinesAndStatusInProgramMode() {
        var calc = Calculator()
        press(.shiftG, .rs, on: &calc)
        press(.sto, .dot, .d5, on: &calc)
        #expect(calc.lcd.text == "001-  44 .5")
        press(.shiftF, .rcl, .dot, on: &calc)  // FLOAT . is three codes
        #expect(calc.lcd.text == "002-42,45,48")
        hold(.shiftF, .dot, on: &calc)  // STATUS is shown, not recorded
        #expect(calc.lcd.text == "2-16-0000")
        #expect(calc.program.count == 2)
    }

    @Test func messagesSitOnePositionIn() {
        var calc = Calculator()
        press(.d0, .divide, on: &calc)
        #expect(calc.lcd.text == "Error 0")
        #expect(calc.lcd.cells[1].char == " " && calc.lcd.cells[2].char == "E")
    }

    @Test func heldKeysShowLinesAndActOnRelease() {
        var calc = Calculator()
        // 001 LBL A, 002 1, 003 +, 004 RTN
        press(.shiftG, .rs, .shiftG, .gto, .a, .d1, .add, .shiftG, .gsb, .shiftG, .rs, on: &calc)
        press(.d5, .enter, on: &calc)

        // GSB A shows the label's line while the key is down and runs on release.
        hold(.gsb, .a, on: &calc)
        #expect(calc.lcd.text == "001-43,22, A")
        #expect(calc.lcd.prgm)
        #expect(!calc.running)
        calc.keyUp()
        #expect(calc.running)
        calc.run(maxSteps: 1000)
        #expect(calc.lcd.text == "6 h")

        // SST shows the line it is about to execute and executes it on release.
        press(.gto, .a, on: &calc)
        hold(.sst, on: &calc)
        #expect(calc.lcd.text == "001-43,22, A")
        calc.keyUp()
        #expect(calc.lcd.text == "6 h")
        hold(.sst, on: &calc)
        #expect(calc.lcd.text == "002-     1")
        calc.keyUp()
        #expect(calc.lcd.text == "1 h")

        // STATUS is there only while the key is down.
        hold(.shiftF, .dot, on: &calc)
        #expect(calc.lcd.text == "2-16-0000")
        calc.keyUp()
        #expect(calc.lcd.text == "1 h")
    }

    @Test func onWithPointSwapsThePointAndTheComma() throws {
        var calc = Calculator()
        press(.shiftF, .rcl, .d2, on: &calc)  // FLOAT 2
        type("1234", into: &calc)
        press(.dot, .d5, .enter, on: &calc)
        #expect(calc.lcd.text == "1,234.50")

        // ON while the calculator is on switches it off, and the point does nothing.
        calc.keyDown(.on)
        calc.keyDown(.dot)
        calc.keyUp()
        calc.keyUp()
        #expect(calc.lcd.text == "")

        // Switched on with ON held and the point pressed, it shows the marks exchanged.
        calc.keyDown(.on)
        calc.keyDown(.dot)
        calc.keyUp()
        calc.keyUp()
        #expect(calc.lcd.text == "1.234,50")

        // Program lines follow, and the point beside the base letter does not.
        press(.shiftG, .rs, .sto, .dot, .d1, on: &calc)
        #expect(calc.lcd.text == "001-  44 ,1")
        press(.shiftG, .gto, .d1, on: &calc)
        #expect(calc.lcd.text == "002-43.22. 1")
        press(.shiftG, .rs, .bin, on: &calc)
        type("101010101", into: &calc)
        #expect(calc.lcd.text == "01010101 .b")

        // The setting survives being saved, and a state saved without it still loads.
        var saved = try JSONDecoder().decode(Calculator.self, from: JSONEncoder().encode(calc))
        #expect(saved.marksSwapped == true)
        var fields = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(Calculator())) as? [String: Any])
        fields["marksSwapped"] = nil
        fields["wakingWithOn"] = nil
        _ = try JSONDecoder().decode(Calculator.self, from: JSONSerialization.data(withJSONObject: fields))

        // The same again puts them back.
        saved.press(.on)
        saved.keyDown(.on)
        saved.keyDown(.dot)
        saved.keyUp()
        saved.keyUp()
        press(.shiftF, .rcl, .d2, on: &saved)
        #expect(saved.marksSwapped == nil)
    }

    // MARK: - The table of keys the keyboard is drawn from

    @Test func everyKeyHasOneButton() {
        let drawn = KeyLayout.keys.map(\.key)
        #expect(drawn.count == Key.allCases.count)
        #expect(Set(drawn) == Set(Key.allCases))
    }

    @Test func noTwoButtonsShareAPosition() {
        var taken: [Int: Key] = [:]
        for spec in KeyLayout.keys {
            #expect((0..<4).contains(spec.row) && (0..<10).contains(spec.col), "\(spec.key) is off the keyboard")
            let cell = spec.row * 10 + spec.col
            #expect(taken[cell] == nil, "\(spec.key) is on top of \(String(describing: taken[cell]))")
            taken[cell] = spec.key
        }
        // ENTER is two rows tall, so the only gap is the place beneath it.
        let enter = KeyLayout.keys.first { $0.key == .enter }
        #expect(enter?.row == 2 && enter?.col == 5)
        let gaps = (0..<40).filter { taken[$0] == nil }
        #expect(gaps == [35])
    }

    @Test func buttonsAreWhereTheirKeycodesSay() {
        // A program line names a key by its row and column, counted from 1, with the
        // tenth column written as 0. The fixtures check those keycodes against the
        // firmware, so this ties each button's place to the real keyboard. Digit keys
        // are named by their digit, and are checked by their labels in the next test.
        for spec in KeyLayout.keys where spec.key.digit == nil {
            #expect(spec.key.keycode == "\(spec.row + 1)\((spec.col + 1) % 10)", "\(spec.key) is in the wrong place")
        }
    }

    @Test func digitButtonsAreLabelledWithTheirDigits() {
        let digits = KeyLayout.keys.filter { $0.key.digit != nil }
        #expect(digits.count == 16)
        for spec in digits {
            #expect(spec.label == String(spec.key.digit!, radix: 16, uppercase: true), "\(spec.key) is labelled \(spec.label)")
        }
    }

    @Test func macKeyboardShortcutsSendTheirKeys() {
        func shortcut(_ characters: String) -> Key? {
            CalculatorView.shortcut(for: KeyEquivalent(Character(characters)), characters: characters)
        }
        // A digit or a letter from A to F, in either case, is the button with that label.
        for spec in KeyLayout.keys where spec.key.digit != nil {
            #expect(shortcut(spec.label) == spec.key)
            #expect(shortcut(spec.label.lowercased()) == spec.key)
        }
        #expect(shortcut("+") == .add)
        #expect(shortcut("-") == .subtract)
        #expect(shortcut("*") == .multiply)
        #expect(shortcut("/") == .divide)
        #expect(shortcut(".") == .dot)
        #expect(CalculatorView.shortcut(for: .return, characters: "\r") == .enter)
        #expect(CalculatorView.shortcut(for: .delete, characters: "\u{7F}") == .bsp)
        // Nothing else is a shortcut.
        for other in ["g", "h", "x", " ", "=", ",", "%"] {
            #expect(shortcut(other) == nil, "\(other) should not be a shortcut")
        }
    }
}

/// Stepping, the end of program memory and pending subroutine returns, as the
/// HP-16C's firmware has them.
struct SteppingAndEndOfMemoryTests {
    /// Presses the keys, running any program one of them starts to its end.
    private func press(_ keys: Key..., on calc: inout Calculator) {
        for key in keys {
            calc.press(key)
            calc.run()
        }
    }

    /// LBL A, GSB B, 5, RTN, LBL B, then the lines given, keyed in from an empty memory.
    private func subroutineProgram(_ tail: Key..., into calc: inout Calculator) {
        press(.shiftG, .rs, .shiftG, .gto, .a, .gsb, .b, .d5, .shiftG, .gsb, .shiftG, .gto, .b, on: &calc)
        for key in tail { calc.press(key) }
        press(.shiftG, .rs, on: &calc)
    }

    @Test func steppingOffTheEndOfASubroutineReturnsOnTheNextStep() {
        var calc = Calculator()
        subroutineProgram(.d7, .d8, into: &calc)
        press(.gto, .a, .sst, .sst, .sst, .sst, .sst, on: &calc)
        #expect(calc.lcd.text == "78 h")
        // The last line has run: the program is at the end of memory with the return pending.
        #expect(calc.pc == 0)
        #expect(calc.returnStack == [3])
        calc.keyDown(.sst)
        #expect(calc.lcd.text == "003-     5")
        calc.keyUp()
        // The end of memory is the subroutine's RTN, so the 5 starts a new number.
        #expect(calc.lcd.text == "5 h")
        #expect(calc.returnStack.isEmpty)
    }

    @Test func aSteppedPauseIsOverWithTheStep() {
        var calc = Calculator()
        // 001 PSE, 002 1, 003 +. Stepping the pause leaves the program stopped on line 002.
        press(.shiftG, .rs, .shiftG, .swap, .d1, .add, .shiftG, .rs, .shiftF, .rollDown, on: &calc)
        press(.d5, .sst, on: &calc)
        #expect(calc.lcd.text == "5 h")
        #expect(calc.pc == 2)
        #expect(!calc.pausing)
    }

    @Test func aDigitKeyedAfterTheLastSteppedLineCarriesTheNumberOn() {
        var calc = Calculator()
        subroutineProgram(.d7, .d8, into: &calc)
        press(.gto, .a, .sst, .sst, .sst, .sst, .sst, .d9, on: &calc)
        #expect(calc.lcd.text == "789 h")
    }

    @Test func lineZeroShowsAnFWhileAReturnIsPending() {
        var calc = Calculator()
        subroutineProgram(.rs, .d7, .shiftG, .gsb, into: &calc)
        press(.gsb, .a, on: &calc)
        // Stopped on line 007 inside B. Two steps on in Program mode is line 000.
        press(.shiftG, .rs, .sst, .sst, on: &calc)
        #expect(calc.lcd.text == "000-     F")
        press(.sst, on: &calc)
        #expect(calc.lcd.text == "001-43,22, A")
    }

    @Test func runStopAtLineZeroTakesAPendingReturn() {
        var calc = Calculator()
        subroutineProgram(.rs, .d7, .shiftG, .gsb, into: &calc)
        press(.gsb, .a, on: &calc)
        press(.shiftG, .rs, .shiftG, .sst, .shiftG, .sst, .shiftG, .sst, .shiftG, .sst, on: &calc)
        press(.shiftG, .sst, .shiftG, .sst, .shiftG, .sst, .shiftG, .rs, on: &calc)
        #expect(calc.pc == 0)
        calc.keyDown(.rs)
        #expect(calc.lcd.text == "003-     5")
        calc.keyUp()
        calc.run()
        #expect(calc.lcd.text == "5 h")
        #expect(calc.returnStack.isEmpty)
    }

    @Test func keyboardGTODropsPendingReturns() {
        var calc = Calculator()
        subroutineProgram(.rs, .d7, .shiftG, .gsb, into: &calc)
        press(.gsb, .a, on: &calc)
        #expect(calc.returnStack == [3])
        press(.gto, .b, on: &calc)
        #expect(calc.returnStack.isEmpty)
        // B now runs as a program of its own, and its RTN ends it.
        press(.rs, .rs, on: &calc)
        #expect(calc.lcd.text == "7 h")

        press(.gsb, .a, .gto, .dot, .d0, .d0, .d5, on: &calc)
        #expect(calc.returnStack.isEmpty)
    }

    @Test func programModeGTOAndEditingDropPendingReturns() {
        var calc = Calculator()
        subroutineProgram(.rs, .d7, .shiftG, .gsb, into: &calc)
        press(.gsb, .a, .shiftG, .rs, .gto, .dot, .d0, .d0, .d0, .shiftG, .rs, on: &calc)
        #expect(calc.returnStack.isEmpty)

        press(.gsb, .a, .shiftG, .rs, .d9, .shiftG, .rs, on: &calc)
        #expect(calc.returnStack.isEmpty)

        press(.gsb, .a, .shiftG, .rs, .bsp, .shiftG, .rs, on: &calc)
        #expect(calc.returnStack.isEmpty)
    }

    @Test func aProgramStoppedPastItsLastLineIsAtLineZero() {
        var calc = Calculator()
        press(.shiftG, .rs, .d7, .rs, .shiftG, .rs, .gto, .dot, .d0, .d0, .d0, .rs, on: &calc)
        #expect(calc.lcd.text == "7 h")
        #expect(calc.pc == 0)
    }

    @Test func runStopInAProgramLeavesStackLiftAsItWas() {
        var calc = Calculator()
        press(.shiftG, .rs, .shiftG, .gto, .a, .enter, .rs, .shiftG, .rs, on: &calc)
        // ENTER disables stack lift and the R/S after it leaves it disabled, so the 7 replaces X.
        press(.d5, .gsb, .a, .d7, .swap, .rollDown, .rollDown, on: &calc)
        #expect(calc.lcd.text == "0 h")
    }
}

/// Tests keyed by hand, half-keyed functions, calls that fail and scrolled displays
/// around a program, as the HP-16C's firmware has them.
struct SkipsPrefixesAndWindowsTests {
    /// Presses the keys, running any program one of them starts to its end.
    private func press(_ keys: Key..., on calc: inout Calculator) {
        for key in keys {
            calc.press(key)
            calc.run()
        }
    }

    /// 001 1, 002 2, 003 3, keyed in from an empty memory, with the program left at line 001.
    private func threeLines(into calc: inout Calculator) {
        press(.shiftG, .rs, .d1, .d2, .d3, .shiftG, .rs, .gto, .dot, .d0, .d0, .d1, on: &calc)
    }

    @Test func aTestThatFailsAtTheKeyboardSkipsALine() {
        var calc = Calculator()
        threeLines(into: &calc)
        // x is 0, so x≠0 fails and line 001 is passed over.
        press(.shiftG, .dot, on: &calc)
        #expect(calc.pc == 2)
        // x=0 holds, and the program stays where it is.
        press(.shiftG, .add, on: &calc)
        #expect(calc.pc == 2)
    }

    @Test func countersFlagsAndBitsTestedAtTheKeyboardSkipToo() {
        var calc = Calculator()
        threeLines(into: &calc)
        // Flag 0 is clear.
        press(.shiftG, .d6, .d0, on: &calc)
        #expect(calc.pc == 2)
        // ISZ takes I from 0 to 1, and DSZ takes it back to 0, which skips.
        press(.shiftG, .dec, on: &calc)
        #expect(calc.pc == 2)
        press(.shiftG, .hex, on: &calc)
        #expect(calc.pc == 3)
        // Bit 0 of 0 is clear. From the last line the skip goes to line 000.
        press(.d0, .enter, .d0, .shiftF, .d6, on: &calc)
        #expect(calc.pc == 0)
        // And from line 000 it goes to line 001.
        press(.shiftG, .d6, .d0, on: &calc)
        #expect(calc.pc == 1)
    }

    @Test func aFailedTestOnTheLastLineCarriesOnFromLineOne() {
        var calc = Calculator()
        // 001 R/S, 002 LBL A, 003 1, 004 x=0.
        press(.shiftG, .rs, .rs, .shiftG, .gto, .a, .d1, .shiftG, .add, .shiftG, .rs, on: &calc)
        press(.gsb, .a, on: &calc)
        // The test fails on the last line, and the program runs on into line 001's R/S.
        #expect(calc.lcd.text == "1 h")
        #expect(calc.pc == 2)
        #expect(!calc.running)
    }

    @Test func aReturnToLineZeroIsTakenAsTheKeyGoesDown() {
        var calc = Calculator()
        // 001 1, 002 +, 003 LBL 4, 004 R/S, 005 GSB 4: the call is on the last line.
        press(.shiftG, .rs, .d1, .add, .shiftG, .gto, .d4, .rs, .gsb, .d4, .shiftG, .rs, on: &calc)
        press(.d0, .gsb, .d4, .sst, .sst, .sst, on: &calc)
        #expect(calc.pc == 5)
        #expect(calc.returnStack == [6])
        // Flag 0 is clear, so F? 0 skips the last line and leaves the program at line 000.
        press(.shiftG, .d6, .d0, on: &calc)
        #expect(calc.pc == 0)
        calc.keyDown(.sst)
        #expect(calc.lcd.text == "000-")
        #expect(calc.returnStack.isEmpty)
        calc.keyUp()
        // Passing line 000 was the whole of the step.
        #expect(calc.pc == 1)
        #expect(calc.lcd.text == "0 h")
    }

    @Test func aCallOneTooDeepEnablesStackLift() {
        var calc = Calculator()
        // 001 LBL 5, 002 CLx, 003 GSB 5, 004 RTN: CLx disables stack lift before each call.
        press(.shiftG, .rs, .shiftG, .gto, .d5, .shiftG, .bsp, .gsb, .d5, .shiftG, .gsb, .shiftG, .rs, on: &calc)
        press(.d9, .enter, .gsb, .d5, on: &calc)
        #expect(calc.error == 5)
        // The key that clears the error does nothing else, and the 6 then lifts the stack.
        press(.bsp, .d6, on: &calc)
        #expect(calc.x == 6)
        #expect(calc.y == 0)
        #expect(calc.z == 9)
    }

    @Test func aMissingLabelLeavesStackLiftAsItWas() {
        var calc = Calculator()
        // 001 LBL 5, 002 3, 003 ENTER, 004 GSB E, 005 RTN: there is no label E.
        press(.shiftG, .rs, .shiftG, .gto, .d5, .d3, .enter, .gsb, .e, .shiftG, .gsb, .shiftG, .rs, on: &calc)
        press(.d7, .gsb, .d5, on: &calc)
        #expect(calc.error == 4)
        // ENTER left stack lift disabled, so the 6 replaces the 3 in X.
        press(.bsp, .d6, on: &calc)
        #expect(calc.x == 6)
        #expect(calc.y == 3)
        #expect(calc.z == 7)
    }

    @Test func fAfterAHalfKeyedFunctionStillChecksItsDigit() {
        var calc = Calculator()
        // SF takes a flag from 0 to 5. With f keyed after it, 7 is still too large.
        press(.d5, .enter, .d3, .shiftG, .d4, .shiftF, .d7, on: &calc)
        #expect(calc.error == 1)
        press(.bsp, on: &calc)
        #expect(calc.lcd.text == "3 h")

        // A digit SF would have taken runs as its f function: SB sets bit 3 of the 5.
        press(.shiftG, .d4, .shiftF, .d4, on: &calc)
        #expect(calc.lcd.text == "d h")
        #expect(calc.flags == [false, false, false, false, false, false])

        // GTO . takes decimal digits, and WINDOW takes 0 to 7.
        press(.gto, .dot, .shiftF, .a, on: &calc)
        #expect(calc.error == 1)
        press(.bsp, .shiftF, .enter, .shiftF, .d8, on: &calc)
        #expect(calc.error == 1)
    }

    @Test func fAfterAHalfKeyedFunctionChecksItsDigitInProgramModeToo() {
        var calc = Calculator()
        press(.shiftG, .rs, .shiftG, .d4, .shiftF, .d7, on: &calc)
        #expect(calc.error == 1)
        #expect(calc.program.isEmpty)
        // The key that clears the error does nothing else, and f 4 then goes in as SB.
        press(.bsp, .shiftG, .d4, .shiftF, .d4, on: &calc)
        #expect(calc.lcd.text == "001-  42 4")
    }

    @Test func labelsBranchesAndTestsLeaveAScrolledDisplayAlone() {
        var calc = Calculator()
        // 001 LBL 1, 002 x=0, 003 STO 1, 004 GTO 2, 005 1, 006 LBL 2, 007 RTN.
        press(.shiftG, .rs, .shiftG, .gto, .d1, .shiftG, .add, .sto, .d1, .gto, .d2, .d1, on: &calc)
        press(.shiftG, .gto, .d2, .shiftG, .gsb, .shiftG, .rs, on: &calc)
        press(.bin, .d1, .d0, .d1, .d1, .d0, .d1, .d1, .d1, .d0, .d0, .d1, .gto, .d1, .shiftF, .enter, .d1, on: &calc)
        #expect(calc.lcd.text == "101 b.")
        // Stepping the label and running the rest leave the window where it is.
        press(.sst, on: &calc)
        #expect(calc.lcd.text == "101 b.")
        press(.rs, on: &calc)
        #expect(calc.lcd.text == "101 b.")
        #expect(calc.pc == 0)
    }

    @Test func anErrorInAProgramScrollsTheDisplayBack() {
        var calc = Calculator()
        // 001 ÷, run with zero in X.
        press(.shiftG, .rs, .divide, .shiftG, .rs, on: &calc)
        press(.bin, .d1, .enter, .d0, .shiftF, .enter, .d1, on: &calc)
        #expect(calc.windowOffset != 0)
        press(.rs, on: &calc)
        #expect(calc.error == 0)
        #expect(calc.windowOffset == 0)
    }

    @Test func inFloatingPointModeDSZAndISZTestTheIntegerPart() {
        var calc = Calculator()
        threeLines(into: &calc)
        // I is 1.6. DSZ leaves 0.6, whose integer part is zero, so a line is skipped.
        press(.shiftF, .rcl, .d2, .d1, .dot, .d6, .sto, .sst, .shiftG, .hex, on: &calc)
        #expect(calc.pc == 2)
        // ISZ makes it 1.6 again, and nothing is skipped.
        press(.shiftG, .dec, on: &calc)
        #expect(calc.pc == 2)
        // From -0.4, ISZ leaves 0.6 and skips.
        press(.dot, .d4, .chs, .sto, .sst, .shiftG, .dec, on: &calc)
        #expect(calc.pc == 3)
    }

    @Test func aBitTestLineDoesNothingInFloatingPointMode() {
        var calc = Calculator()
        // 001 4, 002 B?, 003 8: keyed in as an integer program and run in Floating Point mode.
        press(.shiftG, .rs, .d4, .shiftF, .d6, .d8, .shiftG, .rs, .shiftF, .rcl, .d2, on: &calc)
        press(.gto, .dot, .d0, .d0, .d0, .rs, on: &calc)
        #expect(calc.error == nil)
        // B? did not even end the number being keyed in.
        #expect(calc.lcd.text == "48.00")
    }

    @Test func aSteppedDigitLineCarriesOnTheNumberBeingKeyedIn() {
        var calc = Calculator()
        threeLines(into: &calc)
        press(.d9, .sst, on: &calc)
        #expect(calc.lcd.text == "91 h")
        #expect(calc.pc == 2)
    }
}

/// A key pressed while a program runs stops it between two lines, and R/S carries on
/// from there as if it had never stopped.
struct StoppedWhileRunningTests {
    private func press(_ keys: [Key], on calc: inout Calculator) {
        for key in keys { calc.press(key) }
    }

    /// Keys a program in, starts it, and checks that stopping it after every possible
    /// number of lines and resuming gives what an uninterrupted run gives.
    private func stopAndResume(program: [Key], start: [Key], stopKey: Key = .rs) {
        var whole = Calculator()
        press([.shiftG, .rs] + program + [.shiftG, .rs] + start, on: &whole)
        var lines = 0
        var reference = whole
        while reference.running, lines < 10_000 {
            reference.step()
            lines += 1
        }
        #expect(!reference.running)
        #expect(lines > 20)

        for stop in 1..<lines {
            var calc = whole
            calc.run(maxSteps: stop)
            #expect(calc.running)
            calc.press(stopKey)
            // The key only stops the program: it does nothing of its own.
            #expect(!calc.running, "after \(stop) lines")
            calc.press(.rs)
            calc.run()
            #expect(calc.lcd.text == reference.lcd.text, "after \(stop) lines")
            #expect([calc.x, calc.y, calc.z, calc.t] == [reference.x, reference.y, reference.z, reference.t], "after \(stop) lines")
            #expect(calc.indexBits == reference.indexBits, "after \(stop) lines")
            #expect(calc.returnStack == reference.returnStack, "after \(stop) lines")
            #expect(calc.pc == reference.pc, "after \(stop) lines")
        }
    }

    @Test func aKeyPressedInTheMiddleOfANumberLetsItFinish() {
        var calc = Calculator()
        // LBL A, 1, 2, ENTER, 3, RTN.
        press([.shiftG, .rs, .shiftG, .gto, .a, .d1, .d2, .enter, .d3, .shiftG, .gsb, .shiftG, .rs, .gsb, .a], on: &calc)
        calc.run(maxSteps: 2)
        // The program has keyed in the 1. The 2 and the ENTER that ends the number run
        // before it stops, so it stops on line 005.
        calc.press(.rs)
        #expect(!calc.running)
        #expect(calc.lcd.text == "12 h")
        #expect(calc.pc == 5)
        calc.press(.rs)
        calc.run()
        #expect(calc.lcd.text == "3 h")
        #expect([calc.x, calc.y, calc.z] == [3, 0x12, 0])
    }

    @Test func aCountingLoop() {
        // LBL A, 20, STO I, 0, LBL B, 1, +, DSZ, GTO B, RTN.
        stopAndResume(
            program: [.shiftG, .gto, .a, .d2, .d0, .sto, .sst, .d0, .shiftG, .gto, .b, .d1, .add, .shiftG, .hex, .gto, .b, .shiftG, .gsb],
            start: [.gsb, .a])
    }

    @Test func subroutinesThreeDeepStoppedWithADigit() {
        stopAndResume(
            program: [
                .shiftG, .gto, .a, .d1, .d0, .sto, .sst, .d0, .shiftG, .gto, .b, .gsb, .c, .shiftG, .hex, .gto, .b, .shiftG, .gsb,
                .shiftG, .gto, .c, .d1, .gsb, .d, .add, .shiftG, .gsb,
                .shiftG, .gto, .d, .d2, .gsb, .e, .add, .shiftG, .gsb,
                .shiftG, .gto, .e, .d3, .enter, .add, .shiftG, .gsb,
            ],
            start: [.gsb, .a], stopKey: .d5)
    }

    @Test func digitLinesEnterAndClearX() {
        // The stops fall between digit lines and after ENTER and CLx, where stack lift is off.
        stopAndResume(
            program: [
                .shiftG, .gto, .a, .d1, .d4, .sto, .sst, .shiftG, .gto, .b, .d1, .d2, .enter, .d3, .d4, .add, .shiftG, .bsp,
                .d5, .d6, .enter, .shiftG, .hex, .gto, .b, .shiftG, .gsb,
            ],
            start: [.gsb, .a])
    }

    @Test func aSubroutineThatRunsOffTheEndOfMemory() {
        stopAndResume(
            program: [
                .shiftG, .gto, .a, .d1, .d0, .sto, .sst, .d0, .shiftG, .gto, .b, .gsb, .c, .shiftG, .hex, .gto, .b, .d7, .shiftG, .gsb,
                .shiftG, .gto, .c, .d3, .d4, .add, .d1,
            ],
            start: [.gsb, .a], stopKey: .enter)
    }

    @Test func aLoopInFloatingPointMode() {
        stopAndResume(
            program: [.shiftG, .gto, .a, .d1, .d6, .sto, .sst, .d0, .shiftG, .gto, .b, .d1, .dot, .d5, .add, .shiftG, .hex, .gto, .b, .shiftG, .gsb],
            start: [.shiftF, .rcl, .d2, .gsb, .a], stopKey: .sst)
    }
}

/// ON `×`, the self-test, which ends with everything on the glass lit.
struct SelfTestTests {
    /// Off, then ON held while `×` goes down, then both let go.
    private func selfTested(_ calc: inout Calculator) {
        calc.press(.on)
        calc.keyDown(.on)
        calc.keyDown(.multiply)
        calc.keyUp()
    }

    @Test func onWithMultiplyLightsEverything() {
        var calc = Calculator()
        selfTested(&calc)
        #expect(calc.lcd.text == "-8,8,8,8,8,8,8,8,8,8,")
        #expect(calc.lcd == .everythingLit)
        #expect(calc.lcd.begin && calc.lcd.dmy && calc.lcd.user && calc.lcd.prgm)
    }

    @Test func theNextKeyOnlyClearsIt() {
        var calc = Calculator()
        calc.press(.d7)
        calc.press(.enter)
        let before = calc.lcd
        selfTested(&calc)
        calc.press(.d5)
        #expect(calc.lcd == before)
        calc.press(.d5)
        #expect(calc.lcd != before)
    }

    @Test func onSwitchesOffFromIt() {
        var calc = Calculator()
        selfTested(&calc)
        calc.press(.on)
        #expect(!calc.isOn)
        calc.press(.on)
        #expect(calc.lcd != .everythingLit)
    }

    @Test func multiplyWithoutOnHeldIsOrdinary() {
        var calc = Calculator()
        calc.press(.on)
        calc.press(.on)
        calc.press(.multiply)
        #expect(calc.lcd != .everythingLit)
    }
}
