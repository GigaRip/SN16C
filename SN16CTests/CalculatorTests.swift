import Foundation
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

    private func press(_ keys: Key..., on calc: inout Calculator) {
        for key in keys { calc.press(key) }
    }

    @Test func powerOnState() {
        var calc = Calculator()
        #expect(calc.lcd.text == "0 h")
        press(.shiftF, .dot, on: &calc)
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
        #expect(calc.registers[31] == 0xAB)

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
        press(.shiftF, .dot, on: &calc)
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
        press(.shiftF, .bsp, on: &calc)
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
        #expect(calc.lcd.text == "-1.234568 06")
        press(.shiftF, .rcl, .d0, on: &calc)
        #expect(calc.lcd.text == "-1,234,568.")

        // Too small for FIX 2: falls back to scientific.
        typeFloat(".0001", into: &calc)
        calc.press(.enter)
        press(.shiftF, .rcl, .d2, on: &calc)
        #expect(calc.lcd.text == "1.00    -04")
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
        press(.sto, .d1, on: &calc)
        press(.shiftF, .rcl, .d4, on: &calc)
        press(.rcl, .d1, on: &calc)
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
        #expect(calc.lcd.text == "3.")
    }
}
