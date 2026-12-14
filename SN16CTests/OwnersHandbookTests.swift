// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation
import Testing
@testable import SN16C

/// Worked examples from the HP-16C Computer Scientist Owner's Handbook (00016-90001, April
/// 1982), in the order the handbook gives them, keyed in as printed, with every display the
/// handbook shows checked.
///
/// A shifted function is written as the shift followed by the key it is printed on, so
/// `f *` is AND, `g GTO` is LBL, `f STO` is WSIZE and `f RCL` is FLOAT. Digits are written
/// together as a number. `steps:N` ending a step lets the program its last key starts run N lines.
/// A display starting with `held` is the one shown while the step's last key is down, and a
/// step with no keys checks the display as it stands. A display ending in brackets is checked for its annunciators too: exactly those of f, g,
/// G (the out-of-range flag), C and P (PRGM) that the brackets name, in that order.
@Suite struct OwnersHandbookTests {
    private static let names: [String: Key] = [
        "f": .shiftF, "g": .shiftG, "ENTER": .enter, "+": .add, "-": .subtract, "*": .multiply, "/": .divide,
        "BSP": .bsp, "CHS": .chs, "STO": .sto, "RCL": .rcl, "GSB": .gsb, "GTO": .gto, "HEX": .hex, "DEC": .dec,
        "OCT": .oct, "BIN": .bin, "R/S": .rs, "SST": .sst, "Rdn": .rollDown, "x<>y": .swap, "ON": .on, ".": .dot,
        "0": .d0, "1": .d1, "2": .d2, "3": .d3, "4": .d4, "5": .d5, "6": .d6, "7": .d7, "8": .d8, "9": .d9,
        "A": .a, "B": .b, "C": .c, "D": .d, "E": .e, "F": .f,
    ]

    /// The keys a step names. A name that is not a key is recorded as a failure and left out.
    private func keys(_ text: Substring, in step: String) -> [Key] {
        if let key = Self.names[String(text)] { return [key] }
        let digits = text.compactMap { Self.names[String($0)] }
        guard digits.count == text.count else {
            Issue.record("\"\(text)\" in \"\(step)\" is not a key name.")
            return []
        }
        return digits
    }

    /// Plays each step and compares the display with the handbook's. A step with no display
    /// is only keyed. A program a key starts runs to its end, or for as many lines as the
    /// step allows.
    private func check(_ steps: [(keys: String, shows: String?)], sourceLocation: SourceLocation = #_sourceLocation) {
        var calculator = Calculator()
        for (number, step) in steps.enumerated() {
            var tokens = step.keys.split(separator: " ")
            var limit = 1_000_000
            if let last = tokens.last, last.hasPrefix("steps:") {
                limit = Int(last.dropFirst(6)) ?? limit
                tokens.removeLast()
            }
            let pressed = tokens.flatMap { keys($0, in: step.keys) }
            let held = step.shows?.hasPrefix("held ") ?? false
            var heldText = ""
            for (index, key) in pressed.enumerated() {
                let last = index == pressed.count - 1
                if held, last {
                    calculator.keyDown(key)
                    heldText = calculator.lcd.text
                    calculator.keyUp()
                } else {
                    // A key pressed while a program runs is what stops it, so nothing is run first.
                    calculator.press(key)
                }
                if calculator.running { calculator.run(maxSteps: last ? limit : 1_000_000) }
            }
            guard var shows = step.shows else { continue }
            if held { shows = String(shows.dropFirst(5)) }
            // The handbook's spacing inside a display is not the LCD's, so runs of blanks count as one.
            let tidy = (held ? heldText : calculator.lcd.text).split(separator: " ").joined(separator: " ")
            if shows.hasSuffix("]"), let open = shows.lastIndex(of: "[") {
                let wanted = String(shows[shows.index(after: open)...].dropLast())
                shows = String(shows[..<open]).trimmingCharacters(in: .whitespaces)
                let lcd = calculator.lcd
                let lit = [(lcd.f, "f"), (lcd.g, "g"), (lcd.outOfRange, "G"), (lcd.carry, "C"), (lcd.prgm, "P")]
                    .filter(\.0).map(\.1).joined()
                #expect(lit == wanted, "step \(number + 1), \(step.keys): annunciators", sourceLocation: sourceLocation)
            }
            #expect(tidy == shows, "step \(number + 1), \(step.keys)", sourceLocation: sourceLocation)
        }
    }

    /// Page 11: integer arithmetic in base 2, and the carry that a division with a
    /// remainder sets.
    @Test func quickLookIntegerCalculations() {
        check([
            ("g BSP BIN", "0 b"),
            ("1111 ENTER 1 -", "1110 b"),
            ("1111 ENTER 11 *", "101101 b"),
            ("10 /", "10110 b [C]"),
            ("1111 f *", "110 b"),
        ])
    }

    /// Page 12: floating-point decimal arithmetic.
    @Test func quickLookFloatingPointCalculations() {
        check([
            ("f RCL 4 BSP", "0.0000"),
            ("4.9 CHS ENTER 6 /", "-0.8167"),
            ("60 g OCT", "7.7460"),
        ])
    }

    /// Pages 12 and 13: a program that adds 1 for ever, pausing to show each sum in binary.
    /// The handbook stops it by hand at 22. Here it is let run the 109 lines that get it there.
    @Test func quickLookProgram() {
        check([
            ("g R/S", "000-"),
            ("f Rdn", "000-"),
            ("g GTO A", "001-43,22, A"),
            ("1", "002- 1"),
            ("+", "003- 40"),
            ("f BIN", "004- 42 26"),
            ("GTO A", "005- 22 A"),
            ("g R/S", nil),
            ("DEC", nil),
            ("16 f STO", nil),
            ("0", "0 d"),
            ("GSB A steps:109", nil),
            ("R/S", "22 d"),
        ])
    }

    /// Page 17: the f and g annunciators, each replacing the other, and CLEAR PREFIX, which
    /// cancels a shift or a half-keyed STO.
    @Test func gettingStartedPrefixKeys() {
        check([
            ("f", "0 h [f]"),
            ("g", "0 h [g]"),
            ("f BSP", "0 h []"),
            ("STO f BSP 7", "7 h []"),
        ])
    }

    /// Page 18: BSP takes off the last digit while a number is being keyed and clears the
    /// display once it is finished. CLx clears it either way.
    @Test func gettingStartedClearingTheDisplay() {
        check([
            ("HEX", nil),
            ("1234", "1234 h"),
            ("BSP", "123 h"),
            ("1", "1231 h"),
            ("ENTER", "1231 h"),
            ("BSP", "0 h"),
            ("12", "12 h"),
            ("g BSP", "0 h"),
        ])
    }

    /// Page 18: NOT of zero at the word size of 16.
    @Test func gettingStartedOneNumberFunction() {
        check([
            ("0", "0 h"),
            ("f -", "FFFF h"),
        ])
    }

    /// Page 19: (6 + 7) × (9 − 3) in base 10.
    @Test func gettingStartedChainCalculation() {
        check([
            ("DEC", nil),
            ("6 ENTER", "6 d"),
            ("7 +", "13 d"),
            ("9 ENTER", "9 d"),
            ("3 -", "6 d"),
            ("*", "78 d"),
        ])
    }

    /// Page 22: the three stack movements. A digit lifts the stack, SL leaves it alone and +
    /// drops it.
    @Test func stackLiftAndDrop() {
        check([
            ("BIN", nil),
            ("1", "1 b"),
            ("f A", "10 b"),
            ("g BSP 1 ENTER", nil),
            ("+", "10 b"),
        ])
    }

    /// Page 23: the stack filled with 1, 2, 3 and 4. The handbook draws all four registers.
    /// Here they are read by rolling the stack down a full turn.
    @Test func stackFilledWithEnter() {
        check([
            ("HEX", nil),
            ("1", "1 h"),
            ("ENTER", "1 h"),
            ("2", "2 h"),
            ("ENTER", "2 h"),
            ("3", "3 h"),
            ("ENTER", "3 h"),
            ("4", "4 h"),
            ("Rdn", "3 h"),
            ("Rdn", "2 h"),
            ("Rdn", "1 h"),
            ("Rdn", "4 h"),
        ])
    }

    /// Page 24: LAST X brings back a wrong addend so that it can be subtracted again.
    @Test func lastXToCorrectAMistake() {
        check([
            ("BIN", nil),
            ("1010 ENTER", "1010 b"),
            ("10 +", "1100 b"),
            ("g ENTER", "10 b"),
            ("-", "1010 b"),
            ("11 +", "1101 b"),
        ])
    }

    /// Page 25: CLx disables stack lift, so the A that follows writes over the zero, and +
    /// drops the stack and leaves A in LAST X. The handbook draws the registers. Here they
    /// are read by rolling the stack down a full turn.
    @Test func stackDropAndLastX() {
        check([
            ("1 ENTER 2 ENTER 3 ENTER 4", "4 h"),
            ("g BSP", "0 h"),
            ("A", "A h"),
            ("+", "d h"),
            ("Rdn", "2 h"),
            ("Rdn", "1 h"),
            ("Rdn", "1 h"),
            ("Rdn", "d h"),
            ("g ENTER", "A h"),
        ])
    }

    /// Page 26: 3[4 + 5(6 + 7)], worked from the inside out.
    @Test func nestedCalculation() {
        check([
            ("DEC", nil),
            ("6 ENTER 7 +", "13 d"),
            ("5 *", "65 d"),
            ("4 +", "69 d"),
            ("3 *", "207 d"),
        ])
    }

    /// Pages 26 and 27: masking three numbers with a constant kept in LAST X.
    @Test func constantFromLastX() {
        check([
            ("BIN", nil),
            ("10001001 ENTER", "10001001 b"),
            ("1111", "1111 b"),
            ("f *", "1001 b"),
            ("10101111", "10101111 b"),
            ("g ENTER", "1111 b"),
            ("f *", "1111 b"),
            ("11110101 g ENTER", "1111 b"),
            ("f *", "101 b"),
        ])
    }

    /// Page 27: the same masks with the constant filling the stack. BSP clears each result
    /// and disables stack lift, so the next number writes over it.
    @Test func constantFromTheStack() {
        check([
            ("BIN", nil),
            ("1111 ENTER", "1111 b"),
            ("ENTER ENTER", "1111 b"),
            ("10001001 f *", "1001 b"),
            ("BSP", "0 b"),
            ("10101111 f *", "1111 b"),
            ("BSP", "0 b"),
            ("11110101 f *", "101 b"),
        ])
    }

    /// Page 29: SHOW OCT shows the number in octal for as long as the key is held.
    @Test func showInAnotherBase() {
        check([
            ("HEX F", "F h"),
            ("BIN", "1111 b"),
            ("f OCT", "held 17 o"),
            ("", "1111 b"),
        ])
    }

    /// Page 31: the table of all sixteen 4-bit patterns, read in decimal in 1's Complement,
    /// 2's Complement and Unsigned modes. Each pattern is keyed in binary at a word size of 4.
    @Test func fourBitPatternsInEachComplementMode() {
        check([
            ("4 f STO f 1", nil),
            ("BIN 0111 DEC", "7 d"),
            ("BIN 0110 DEC", "6 d"),
            ("BIN 0101 DEC", "5 d"),
            ("BIN 0100 DEC", "4 d"),
            ("BIN 0011 DEC", "3 d"),
            ("BIN 0010 DEC", "2 d"),
            ("BIN 0001 DEC", "1 d"),
            ("BIN 0000 DEC", "0 d"),
            ("BIN 1111 DEC", "-0 d"),
            ("BIN 1110 DEC", "-1 d"),
            ("BIN 1101 DEC", "-2 d"),
            ("BIN 1100 DEC", "-3 d"),
            ("BIN 1011 DEC", "-4 d"),
            ("BIN 1010 DEC", "-5 d"),
            ("BIN 1001 DEC", "-6 d"),
            ("BIN 1000 DEC", "-7 d"),
        ])
        check([
            ("4 f STO f 2", nil),
            ("BIN 0111 DEC", "7 d"),
            ("BIN 0110 DEC", "6 d"),
            ("BIN 0101 DEC", "5 d"),
            ("BIN 0100 DEC", "4 d"),
            ("BIN 0011 DEC", "3 d"),
            ("BIN 0010 DEC", "2 d"),
            ("BIN 0001 DEC", "1 d"),
            ("BIN 0000 DEC", "0 d"),
            ("BIN 1111 DEC", "-1 d"),
            ("BIN 1110 DEC", "-2 d"),
            ("BIN 1101 DEC", "-3 d"),
            ("BIN 1100 DEC", "-4 d"),
            ("BIN 1011 DEC", "-5 d"),
            ("BIN 1010 DEC", "-6 d"),
            ("BIN 1001 DEC", "-7 d"),
            ("BIN 1000 DEC", "-8 d"),
        ])
        check([
            ("4 f STO f 3", nil),
            ("BIN 0111 DEC", "7 d"),
            ("BIN 0110 DEC", "6 d"),
            ("BIN 0101 DEC", "5 d"),
            ("BIN 0100 DEC", "4 d"),
            ("BIN 0011 DEC", "3 d"),
            ("BIN 0010 DEC", "2 d"),
            ("BIN 0001 DEC", "1 d"),
            ("BIN 0000 DEC", "0 d"),
            ("BIN 1111 DEC", "15 d"),
            ("BIN 1110 DEC", "14 d"),
            ("BIN 1101 DEC", "13 d"),
            ("BIN 1100 DEC", "12 d"),
            ("BIN 1011 DEC", "11 d"),
            ("BIN 1010 DEC", "10 d"),
            ("BIN 1001 DEC", "9 d"),
            ("BIN 1000 DEC", "8 d"),
        ])
    }

    /// Page 32: a number cut to 8 bits and widened again. The page's text adds that a word
    /// size above 64 is Error 2 and that 0 sets a word size of 64.
    @Test func wordSize() {
        check([
            ("DEC 16 f STO", nil),
            ("f 2", nil),
            ("32767 ENTER", "32767 d"),
            ("8 f STO", "-1 d"),
            ("16 f STO", "255 d"),
            ("65 f STO", "Error 2"),
            ("BSP", "65 d"),
            ("0 f STO", nil),
            ("f .", "held 2-64-0000"),
        ])
    }

    /// Page 33: FF00 FF00 FF00 FF00 at a word size of 64, seen eight binary digits at a time
    /// through windows 0 to 7. A window above 7 is Error 1.
    @Test func windows() {
        check([
            ("0 f STO", nil),
            ("FF00FF00FF00FF00", nil),
            ("BIN", "00000000 .b"),
            ("f ENTER 1", "11111111 .b."),
            ("f ENTER 2", "00000000 .b."),
            ("f ENTER 3", "11111111 .b."),
            ("f ENTER 4", "00000000 .b."),
            ("f ENTER 5", "11111111 .b."),
            ("f ENTER 6", "00000000 .b."),
            ("f ENTER 7", "11111111 b."),
            ("f ENTER 0", "00000000 .b"),
            ("f ENTER 8", "Error 1"),
        ])
    }

    /// Page 34: scrolling a nine-digit binary number, as in the diagram and the example
    /// under it.
    @Test func scrolling() {
        check([
            ("BIN", nil),
            ("11111111 ENTER", "11111111 b"),
            ("1 +", "00000000 .b"),
            ("g RCL", "10000000 b."),
            ("g STO", "00000000 .b"),
            ("g RCL", "10000000 b."),
            ("f ENTER 1", "1 b."),
            ("f ENTER 0", "00000000 .b"),
        ])
    }

    /// Pages 35 and 36: one 8-bit word shown in each base and each complement mode.
    @Test func displayAndInternalRepresentation() {
        check([
            ("HEX", nil),
            ("8 f STO", nil),
            ("BSP", "0 h"),
            ("62", "62 h"),
            ("OCT", "142 o"),
            ("BIN", "1100010 b"),
            ("DEC", "98 d"),
            ("62", "62 d"),
            ("OCT", "76 o"),
            ("62", "62 o"),
            ("HEX", "32 h"),
            ("f 2", "32 h"),
            ("CHS", "CE h"),
            ("OCT", "316 o"),
            ("BIN", "11001110 b"),
            ("DEC", "-50 d"),
            ("f 1", "-49 d"),
            ("f 3", "206 d"),
            ("f 1", "-49 d"),
            ("CHS", "49 d"),
            ("2", "2 d"),
            ("5", "25 d"),
            ("4", "-001 d"),
            ("f 3", "254 d"),
        ])
    }

    /// Pages 36 to 38: STATUS as first turned on, with flag 2 set, and with flags 0, 2 and 3
    /// set. Flag 3 shows leading zeros, the complement mode leads the status display, and
    /// flags 4 and 5 light C and G without appearing in it.
    @Test func flagsAndStatus() {
        check([
            ("f .", "held 2-16-0000"),
            ("g 42", nil),
            ("f .", "held 2-16-0100"),
            ("g 40 g 43", nil),
            ("f .", "held 2-16-1101"),
            ("", "0000 h []"),
            ("g 53", "0 h"),
            ("f 1 f .", "held 1-16-0101"),
            ("f 3 f .", "held 0-16-0101"),
            ("g 44", "0 h [C]"),
            ("g 45", "0 h [GC]"),
            ("f .", "held 0-16-0101"),
            ("g 54 g 55", "0 h []"),
        ])
    }

    /// Page 40: an addition that carries sets flag 4 and lights C. The next one clears it.
    @Test func carryFlag() {
        check([
            ("HEX FFFF ENTER", "FFFF h"),
            ("1 +", "0 h [C]"),
            ("1 +", "1 h []"),
        ])
    }

    /// Page 41: 32767 × 2 overflows a 16-bit word, which sets flag 5 and lights G.
    @Test func outOfRangeFlag() {
        check([
            ("DEC 32767 ENTER", "32767 d"),
            ("2 *", "32766 d [G]"),
            ("g 55", "32766 d []"),
        ])
    }

    /// Page 41: 5A0 hexadecimal divided by 177764 octal.
    @Test func divisionAcrossBases() {
        check([
            ("HEX 5A0 ENTER", "5A0 h"),
            ("OCT 177764", "177764 o"),
            ("/", "177610 o []"),
            ("HEX", "FF88 h"),
        ])
    }

    /// Page 42: the four worked sums in 1's Complement at a word size of 4, where a carry
    /// adds 1 to the result and a borrow subtracts 1.
    @Test func carryAndBorrowInOnesComplement() {
        check([
            ("4 f STO f 1 g 43 BIN", nil),
            ("1110 ENTER 1110 +", "1101 b [C]"),
            ("1100 ENTER 0011 +", "1111 b []"),
            ("0011 ENTER 0100 -", "1110 b [C]"),
            ("0110 ENTER 0101 -", "0001 b []"),
        ])
    }

    /// Pages 42 and 43: the four worked sums in 2's Complement at a word size of 4. The first
    /// is also out of range.
    @Test func carryInTwosComplement() {
        check([
            ("4 f STO f 2 g 43 BIN", nil),
            ("1010 ENTER 1100 +", "0110 b [GC]"),
            ("0110 ENTER 0001 +", "0111 b []"),
            ("1010 ENTER 1100 -", "1110 b [C]"),
            ("0110 ENTER 0001 -", "0101 b []"),
        ])
    }

    /// Page 43: 7 + 6 at a word size of 4 sets flag 5 and leaves flag 4 clear.
    @Test func sevenPlusSixInFourBits() {
        check([
            ("4 f STO BIN", nil),
            ("111 ENTER", "111 b"),
            ("110", "110 b"),
            ("+", "1101 b [G]"),
        ])
    }

    /// Page 44: division sets flag 4 when there is a remainder, and RMD gives the remainder.
    @Test func remainderAfterDivision() {
        check([
            ("HEX 66 ENTER", "66 h"),
            ("7 /", "E h [C]"),
            ("2 /", "7 h []"),
            ("4 f 9", "3 h"),
        ])
    }

    /// Page 45: NOT of 0000000011111111 with flag 3 set. The handbook prints the first
    /// display without the period left of the b. The firmware shows the period, because
    /// eight leading zeros lie to the left, and that is what is checked here.
    @Test func notWithLeadingZeros() {
        check([
            ("g 43 BIN 11111111", "11111111 .b"),
            ("f -", "00000000 .b"),
            ("f ENTER 1", "11111111 b."),
        ])
    }

    /// Page 45: 10101 OR 10011.
    @Test func logicalOr() {
        check([
            ("BIN 10101 ENTER", "10101 b"),
            ("10011", "10011 b"),
            ("f +", "10111 b"),
        ])
    }

    /// Page 46: 1010101 XOR 1011101.
    @Test func exclusiveOr() {
        check([
            ("BIN 1010101 ENTER", "1010101 b"),
            ("1011101", "1011101 b"),
            ("f /", "1000 b"),
        ])
    }

    /// Page 47: 1111 left-justified at a word size of 8. The count is in X and the word in Y.
    @Test func leftJustify() {
        check([
            ("8 f STO BIN", nil),
            ("1111", "1111 b"),
            ("g A", "100 b"),
            ("Rdn", "11110000 b"),
        ])
    }

    /// Pages 47 and 48: 01111111 divided by 8 with three shifts right, and 10000000 with
    /// three arithmetic shifts, which keep the sign bit.
    @Test func shiftRightAndArithmeticShiftRight() {
        check([
            ("8 f STO BIN", nil),
            ("g 43", nil),
            ("1111111", "01111111 b"),
            ("f DEC", "held 127 d"),
            ("f B f B f B", "00001111 b [C]"),
            ("f DEC", "held 15 d"),
            ("", "00001111 b"),
            ("10000000", "10000000 b"),
            ("f DEC", "held -128 d"),
            ("g B g B", "11100000 b"),
            ("g B", "11110000 b []"),
            ("f DEC", "held -16 d"),
            ("", "11110000 b"),
        ])
    }

    /// Pages 49 and 50: a 16-bit word held as two 8-bit words, rotated left one place by
    /// passing a bit between them through the carry.
    @Test func rotateSixteenBitsHeldInTwoWords() {
        check([
            ("8 f STO g 43 BIN", nil),
            ("11100", "00011100 b"),
            ("f A", "00111000 b []"),
            ("g ENTER", "00011100 b"),
            ("11100111", "11100111 b"),
            ("g C", "11001110 b [C]"),
            ("x<>y", "00011100 b"),
            ("g C", "00111001 b []"),
            ("x<>y", "11001110 b"),
            ("g 53", "11001110 b"),
        ])
    }

    /// Page 50: clearing bit 3 of 11111111.
    @Test func clearBit() {
        check([
            ("BIN 11111111 ENTER", "11111111 b"),
            ("11", "11 b"),
            ("f 5", "11110111 b"),
        ])
    }

    /// Page 51: the high-order digit taken from ASCII 65 with RRn, MASKR and AND.
    @Test func maskingAnAsciiDigit() {
        check([
            ("HEX 3635 ENTER", "3635 h"),
            ("8 f F", "3536 h"),
            ("4 f 8", "F h"),
            ("f *", "6 h"),
        ])
    }

    /// Page 53: 7 × 6 at a word size of 5, the product split between X and Y.
    @Test func doubleMultiply() {
        check([
            ("5 f STO g 43", nil),
            ("BIN 111 ENTER", "00111 b"),
            ("110 g *", "00001 b"),
            ("x<>y", "01010 b"),
        ])
    }

    /// Page 54: −88 ÷ 11 at a word size of 5, the dividend split between Y and Z.
    @Test func doubleDivide() {
        check([
            ("5 f STO g 43 BIN", nil),
            ("1000 ENTER", "01000 b"),
            ("11101 ENTER", "11101 b"),
            ("1011 g /", "11000 b"),
            ("g 53", "11000 b"),
        ])
    }

    /// Pages 54 and 55: 5714AF2 ÷ 7E14684 to sixteen hexadecimal places, at a word size
    /// of 64 in Unsigned mode.
    @Test func doubleDivideToSixteenHexPlaces() {
        check([
            ("0 f STO", nil),
            ("HEX", nil),
            ("f 3", nil),
            ("0 ENTER", "0 h"),
            ("5714AF2 ENTER", "5714AF2 h"),
            ("7E14684 g /", "7E985d8C .h [C]"),
            ("f ENTER 1", "b0d06F6A h."),
        ])
    }

    /// Page 57: FLOAT leaves y × 2 to the power x in X and clears Y, Z and T. The handbook
    /// draws the registers. Here they are read by rolling the stack down a full turn.
    @Test func floatConvertsTheStack() {
        check([
            ("HEX 1 ENTER 2 ENTER 3 ENTER 0", "0 h"),
            ("f RCL 4", "3.0000"),
            ("Rdn", "0.0000"),
            ("Rdn", "0.0000"),
            ("Rdn", "0.0000"),
            ("Rdn", "3.0000"),
        ])
    }

    /// Page 57: 25E47 hexadecimal as a floating-point number.
    @Test func hexToFloatingPoint() {
        check([
            ("0 f STO HEX", nil),
            ("25E47 ENTER", "25E47 h"),
            ("0", "0 h"),
            ("f RCL 2", "155,207.00"),
        ])
    }

    /// Page 58: CLEAR PREFIX shows all ten digits of the mantissa while the key is held.
    @Test func mantissaDisplay() {
        check([
            ("f RCL 3", nil),
            ("45 g OCT", "6.708"),
            ("f BSP", "held 6708203932"),
            ("", "6.708"),
        ])
    }

    /// Pages 59 and 60: 1.284 × 10⁻¹⁷ as a 32-bit integer times a power of 2.
    @Test func floatingPointToIntegerPair() {
        check([
            ("f RCL 3", nil),
            ("1.284", "1.284"),
            ("f CHS", "1.284 00"),
            ("17 CHS", "1.284 -17"),
            ("DEC", "-88 d"),
            ("x<>y", "73787526 .d"),
            ("f ENTER 1", "39 d."),
        ])
    }

    /// Page 60: 1 taken into Floating Point mode and back comes out as 80000000 × 2⁻³¹.
    /// The word size stays at 56, as the page says below the example.
    @Test func oneThroughFloatAndBack() {
        check([
            ("HEX", nil),
            ("1 ENTER", "1 h"),
            ("0", "0 h"),
            ("f RCL 4", "1.0000"),
            ("HEX", "FFFFFFE1 .h"),
            ("f DEC", "held -31 d"),
            ("x<>y", "80000000 h"),
            ("f .", "held 2-56-0000"),
        ])
    }

    /// Pages 58 and 59, from the text: FLOAT . shows six decimal places, CHS does not end
    /// digit entry, a result past 9.999999999 × 10⁹⁹ becomes that and lights G, and one
    /// under 10⁻⁹⁹ becomes zero. The six places are cut off rather than rounded, which is
    /// what the firmware does.
    @Test func scientificNotationOverflowAndUnderflow() {
        check([
            ("f RCL .", nil),
            ("45 g OCT", "6.708203 00"),
            ("12 CHS 3", "-123"),
            ("ENTER", nil),
            ("1 f CHS 99 ENTER", "1.000000 99 []"),
            ("10 *", "9.999999 99 [G]"),
            ("1 f CHS 99 CHS ENTER", nil),
            ("10 /", "0.000000 00 []"),
        ])
    }

    /// Pages 65 and 66: MEM before and after the first program line is recorded. The page
    /// starts with a Continuous Memory reset, which a new calculator here stands in for.
    @Test func memoryStatus() {
        check([
            ("BSP", "0 h"),
            ("f 0", "held P-0 r-101"),
            ("", "0 h"),
            ("g R/S", "000- [P]"),
            ("1", "001- 1"),
            ("f 0", "held P-6 r-098"),
            ("", "001- 1"),
            ("f Rdn", "000-"),
            ("g R/S", "0 h []"),
        ])
    }

    /// Pages 63 to 66, from the text: at a word size of 64 there are 25 registers, so R.F
    /// does not exist and gives Error 3. At a word size of 16 it does.
    @Test func registersAtAWordSizeOfSixtyFour() {
        check([
            ("0 f STO HEX", nil),
            ("f 0", "held P-0 r-025"),
            ("RCL .F", "Error 3"),
            ("BSP 10 f STO", nil),
            ("RCL .F", "0 h"),
        ])
    }

    /// Page 67: 10⁸ stored in R0, recalled and doubled.
    @Test func storeAndRecallInFloatingPoint() {
        check([
            ("f RCL 0", nil),
            ("f CHS 8", "1 08"),
            ("STO 0", "100,000,000."),
            ("BSP", "0."),
            ("RCL 0", "100,000,000."),
            ("2 *", "200,000,000."),
        ])
    }

    /// Page 67: R0 and R1 run together when the word size doubles and come back unchanged
    /// when it is restored.
    @Test func registersAcrossAWordSizeChange() {
        check([
            ("HEX 10 f STO", nil),
            ("f x<>y", nil),
            ("1234 STO 0", "1234 h"),
            ("5678 STO 1", "5678 h"),
            ("20 f STO", "5678 h"),
            ("RCL 0", "56781234 h"),
            ("RCL 1", "0 h"),
            ("10 f STO", "0 h"),
            ("RCL 0", "1234 h"),
            ("RCL 1", "5678 h"),
        ])
    }

    /// Pages 68 and 69, from the text and the table: an index of A addresses RA, 10
    /// hexadecimal addresses R.0, and 20 hexadecimal a register reached only through (i).
    /// STO f I, the long form, stores as STO I does, and x≷I exchanges X with the Index
    /// register.
    @Test func indexRegisterAndIndirectAddressing() {
        check([
            ("HEX A STO SST", nil),
            ("77 STO R/S", "77 h"),
            ("BSP RCL A", "77 h"),
            ("10 STO f SST", nil),
            ("55 STO R/S", "55 h"),
            ("BSP RCL .0", "55 h"),
            ("20 STO SST", nil),
            ("33 STO R/S", "33 h"),
            ("BSP RCL R/S", "33 h"),
            ("f GTO", "20 h"),
            ("f GTO", "33 h"),
            ("RCL SST", "20 h"),
        ])
    }

    /// Page 70: 3 stored in R326, which exists only at a word size of 4.
    @Test func storeInRegister326() {
        check([
            ("4 f STO", nil),
            ("DEC 0 f STO", nil),
            ("326", "326 d"),
            ("STO SST", "326 d"),
            ("4 f STO", "6 d"),
            ("3 STO R/S", "3 d"),
            ("BSP", "0 d"),
            ("RCL R/S", "3 d"),
            ("f 0", "held P-0 r-406"),
        ])
    }

    /// Pages 72 to 75: a program that joins two 16-bit words into one 32-bit word, keyed in
    /// line by line and run.
    @Test func concatenationProgram() {
        check([
            ("g R/S", "000- [P]"),
            ("f Rdn", "000-"),
            ("g GTO A", "001-43,22, A"),
            ("HEX", "002- 23"),
            ("2", "003- 2"),
            ("0", "004- 0"),
            ("f STO", "005- 42 44"),
            ("g ENTER", "006- 43 36"),
            ("f B", "007- 42 b"),
            ("f E", "008- 42 E"),
            ("f +", "009- 42 40"),
            ("g GSB", "010- 43 21"),
            ("g R/S", "0 h []"),
            ("HEX FFFE ENTER", "FFFE h"),
            ("DDDC", "dddC h"),
            ("GSB A", "dddCFFFE h"),
            ("f .", "held 2-32-0000"),
        ])
    }

    /// Page 77: the two instructions in the keycode table.
    @Test func keycodes() {
        check([
            ("g R/S", "000-"),
            ("g GTO 1", "001-43,22, 1"),
            ("f 3", "002- 42 3"),
        ])
    }

    /// Pages 78 to 80: an exact decimal product up to 39 digits long, from DBL×, DBLR and
    /// DBL÷. The answer is read through windows 0 to 2 of X and Y.
    @Test func doubleLengthMultiplyProgram() {
        check([
            ("f Rdn", nil),
            ("g R/S", "000- [P]"),
            ("g GTO 1", "001-43,22, 1"),
            ("f 3", "002- 42 3"),
            ("g *", "003- 43 20"),
            ("STO 1", "004- 44 1"),
            ("x<>y", "005- 34"),
            ("STO 2", "006- 44 2"),
            ("x<>y", "007- 34"),
            ("RCL 0", "008- 45 0"),
            ("g 9", "009- 43 9"),
            ("RCL 2", "010- 45 2"),
            ("RCL 1", "011- 45 1"),
            ("RCL 0", "012- 45 0"),
            ("g /", "013- 43 10"),
            ("DEC", "014- 24"),
            ("g GSB", "015- 43 21"),
            ("g R/S", nil),
            ("0 f STO DEC", nil),
            ("f 3", nil),
            ("1000000000000000", "00000000 .d"),
            ("0000 STO 0", "00000000 .d"),
            ("12345678987654 ENTER", "78987654 .d"),
            ("987654321234567", "21234567 .d"),
            ("GSB 1", "19326320 .d"),
            ("f ENTER 1", "12 d."),
            ("x<>y", "31035818 .d"),
            ("f ENTER 1", "12676360 .d."),
            ("f ENTER 2", "73 d."),
        ])
    }

    /// Pages 82 and 83: GTO . nnn, SST and BST in Program mode, and a line that does not
    /// exist.
    @Test func movingThroughProgramMemory() {
        check([
            ("g R/S", nil),
            ("f Rdn", nil),
            ("g GTO A", nil),
            ("HEX", nil),
            ("2", nil),
            ("0", nil),
            ("f STO", nil),
            ("g ENTER", nil),
            ("f B", nil),
            ("f E", nil),
            ("f +", nil),
            ("g GSB", nil),
            ("GTO .010", "010- 43 21"),
            ("SST", "000-"),
            ("g SST", "010- 43 21"),
            ("g SST", "009- 42 40"),
            ("GTO .011", "Error 4"),
            ("BSP", "009- 42 40"),
            ("g R/S", "0 h []"),
            ("GTO .002", "0 h"),
            ("g R/S", "002- 23 [P]"),
        ])
    }

    /// Pages 84 and 85: the concatenation program's word size is changed from 32 to 8, then
    /// the program is run one line at a time with SST.
    @Test func editingAndSingleStepping() {
        check([
            ("g R/S", nil),
            ("f Rdn", nil),
            ("g GTO A", nil),
            ("HEX", nil),
            ("2", nil),
            ("0", nil),
            ("f STO", nil),
            ("g ENTER", nil),
            ("f B", nil),
            ("f E", nil),
            ("f +", nil),
            ("g GSB", nil),
            ("GTO .004", "004- 0 [P]"),
            ("BSP BSP", "002- 23"),
            ("8", "003- 8"),
            ("g R/S", nil),
            ("4 f STO", nil),
            ("HEX", nil),
            ("7 ENTER", "7 h"),
            ("6", "6 h"),
            ("GTO A", "6 h"),
            ("SST", "held 001-43,22, A"),
            ("", "6 h"),
            ("SST", "held 002- 23"),
            ("", "6 h"),
            ("SST", "held 003- 8"),
            ("", "8 h"),
            ("SST", "held 004- 42 44"),
            ("", "6 h"),
            ("SST", "held 005- 43 36"),
            ("", "8 h"),
            ("SST", "held 006- 42 b"),
            ("", "4 h"),
            ("SST", "held 007- 42 E"),
            ("", "60 h"),
            ("SST", "held 008- 42 40"),
            ("", "67 h"),
            ("SST", "held 009- 43 21"),
            ("", "67 h"),
        ])
    }

    /// Page 88: with -14 in the Index register, GSB I and GTO I go to label E.
    @Test func indirectBranching() {
        check([
            ("8 f STO DEC", nil),
            ("14 CHS STO SST", "-14 d"),
            ("g R/S", "000- [P]"),
            ("g GTO E", "001-43,22, E"),
            ("5", "002- 5"),
            ("g GSB", "003- 43 21"),
            ("g GTO 1", "004-43,22, 1"),
            ("GTO SST", "005- 22 32"),
            ("g R/S", nil),
            ("GSB SST", "5 d"),
            ("GSB 1", "5 d"),
        ])
    }

    /// Pages 90 to 93: a loop counted down with DSZ sums the bits of R1 to RA into a
    /// double-word checksum. The registers are stored at the handbook's status, 0-04-0000.
    @Test func checksumProgram() {
        check([
            ("g R/S", "000- [P]"),
            ("f Rdn", "000-"),
            ("g GTO D", "001-43,22, d"),
            ("f 3", "002- 42 3"),
            ("4", "003- 4"),
            ("f STO", "004- 42 44"),
            ("HEX", "005- 23"),
            ("A", "006- A"),
            ("STO SST", "007- 44 32"),
            ("0", "008- 0"),
            ("ENTER", "009- 36"),
            ("g GTO 0", "010-43,22, 0"),
            ("RCL R/S", "011- 45 31"),
            ("g 7", "012- 43 7"),
            ("+", "013- 40"),
            ("x<>y", "014- 34"),
            ("0", "015- 0"),
            ("g C", "016- 43 C"),
            ("+", "017- 40"),
            ("x<>y", "018- 34"),
            ("g HEX", "019- 43 23"),
            ("GTO 0", "020- 22 0"),
            ("g GSB", "021- 43 21"),
            ("g R/S", nil),
            ("f 34 f STO", nil),
            ("HEX", nil),
            ("A STO 1", "A h"),
            ("7 STO 2", "7 h"),
            ("B STO 3", "b h"),
            ("1 STO 4", "1 h"),
            ("3 STO 5", "3 h"),
            ("D STO 6", "d h"),
            ("A STO 7", "A h"),
            ("2 STO 8", "2 h"),
            ("D STO 9", "d h"),
            ("6 STO A", "6 h"),
            ("GSB D", "6 h"),
            ("x<>y", "1 h"),
            ("RCL SST", "0 h"),
        ])
    }

    /// Page 95: a fifth nested GSB stops the program with Error 5.
    @Test func subroutineNestingLimit() {
        check([
            ("g R/S", "000- [P]"),
            ("g GTO 1", "001-43,22, 1"),
            ("g DEC", "002- 43 24"),
            ("GSB 1", "003- 21 1"),
            ("g R/S", nil),
            ("GSB 1", "Error 5"),
            ("BSP", nil),
            ("RCL SST", "5 h"),
        ])
    }

    /// Page 96: any one key clears an error display and brings back what was there, and is
    /// not otherwise acted on.
    @Test func errorDisplayIsClearedByAnyKey() {
        check([
            ("DEC 5 ENTER 0 /", "Error 0"),
            ("7", "0 d"),
            ("7", "7 d"),
        ])
    }

    /// Page 96, Error 0: ÷, RMD, DBL÷ and DBLR with a divisor of zero, DBL÷ with a quotient
    /// too large for one word, √x of a negative number and 1/x of zero.
    @Test func errorZero() {
        check([
            ("DEC 5 ENTER 0 /", "Error 0"),
        ])
        check([
            ("DEC 5 ENTER 0 f 9", "Error 0"),
        ])
        check([
            ("DEC 1 ENTER 1 ENTER 0 g /", "Error 0"),
        ])
        check([
            ("HEX 0 ENTER 1 ENTER 1 g /", "Error 0"),
        ])
        check([
            ("DEC 1 ENTER 1 ENTER 0 g 9", "Error 0"),
        ])
        check([
            ("DEC 1 CHS g OCT", "Error 0"),
        ])
        check([
            ("f RCL 20 g BIN", "Error 0"),
        ])
    }

    /// Page 96, Error 1: a flag number above 5, a window number above 7, and FLOAT and GTO .
    /// with a digit above 9.
    @Test func errorOne() {
        check([
            ("g 46", "Error 1"),
        ])
        check([
            ("g 56", "Error 1"),
        ])
        check([
            ("g 66", "Error 1"),
        ])
        check([
            ("f ENTER 8", "Error 1"),
        ])
        check([
            ("f RCL A", "Error 1"),
        ])
        check([
            ("GTO .A", "Error 1"),
        ])
    }

    /// Page 97, Error 2: a bit count or bit number too large for the word size, and a word
    /// size above 64.
    @Test func errorTwo() {
        check([
            ("DEC 17 f 7", "Error 2"),
        ])
        check([
            ("DEC 17 f 8", "Error 2"),
        ])
        check([
            ("DEC 1 ENTER 17 f E", "Error 2"),
        ])
        check([
            ("DEC 1 ENTER 17 f F", "Error 2"),
        ])
        check([
            ("DEC 1 ENTER 18 g E", "Error 2"),
        ])
        check([
            ("DEC 1 ENTER 18 g F", "Error 2"),
        ])
        check([
            ("DEC 1 ENTER 16 f 4", "Error 2"),
        ])
        check([
            ("DEC 1 ENTER 16 f 5", "Error 2"),
        ])
        check([
            ("DEC 1 ENTER 16 f 6", "Error 2"),
        ])
        check([
            ("DEC 65 f STO", "Error 2"),
        ])
    }

    /// Page 97, Error 3: a storage register that does not exist.
    @Test func errorThree() {
        check([
            ("DEC 999 STO SST RCL R/S", "Error 3"),
        ])
        check([
            ("DEC 999 STO SST 1 STO R/S", "Error 3"),
        ])
    }

    /// Page 97, Error 4: a label or a line number that does not exist.
    @Test func errorFour() {
        check([
            ("GTO 7", "Error 4"),
        ])
        check([
            ("GSB 7", "Error 4"),
        ])
        check([
            ("GTO .005", "Error 4"),
        ])
    }

    /// Page 97, Error 6: in Floating Point mode, recalling a register, or using DSZ or ISZ
    /// on an Index register, whose contents are not a floating-point number.
    @Test func errorSix() {
        check([
            ("HEX 38 f STO FFFFFFFFFFFFFF STO 1 f RCL 2 RCL 1", "Error 6"),
        ])
        check([
            ("HEX 38 f STO FFFFFFFFFFFFFF STO SST f RCL 2 RCL SST", "Error 6"),
        ])
        check([
            ("HEX 38 f STO FFFFFFFFFFFFFF STO SST f RCL 2 g HEX", "Error 6"),
        ])
        check([
            ("HEX 38 f STO FFFFFFFFFFFFFF STO SST f RCL 2 g DEC", "Error 6"),
        ])
    }

    /// Pages 116 and 117, Appendix D: the program that converts an IEEE single-precision
    /// number to the calculator's floating-point format, and its four examples.
    @Test func ieeeToCalculatorFormat() {
        check([
            ("f 2 HEX 20 f STO", nil),
            ("g R/S", "000- [P]"),
            ("g GTO B", "001-43,22, b"),
            ("HEX", "002- 23"),
            ("f 2", "003- 42 2"),
            ("2", "004- 2"),
            ("0", "005- 0"),
            ("f STO", "006- 42 44"),
            ("f A", "007- 42 A"),
            ("ENTER", "008- 36"),
            ("ENTER", "009- 36"),
            ("g +", "010- 43 40"),
            ("GTO 2", "011- 22 2"),
            ("1", "012- 1"),
            ("8", "013- 8"),
            ("f 8", "014- 42 8"),
            ("f *", "015- 42 20"),
            ("f /", "016- 42 10"),
            ("g ENTER", "017- 43 36"),
            ("x<>y", "018- 34"),
            ("8", "019- 8"),
            ("f 7", "020- 42 7"),
            ("g CHS", "021- 43 49"),
            ("GTO 4", "022- 22 4"),
            ("Rdn", "023- 33"),
            ("g +", "024- 43 40"),
            ("GTO 3", "025- 22 3"),
            ("x<>y", "026- 34"),
            ("1", "027- 1"),
            ("8", "028- 8"),
            ("f 4", "029- 42 4"),
            ("g GTO 1", "030-43,22, 1"),
            ("g 64", "031-43, 6, 4"),
            ("CHS", "032- 49"),
            ("x<>y", "033- 34"),
            ("8", "034- 8"),
            ("f E", "035- 42 E"),
            ("9", "036- 9"),
            ("7", "037- 7"),
            ("-", "038- 30"),
            ("g 54", "039-43, 5, 4"),
            ("g GTO 2", "040-43,22, 2"),
            ("f RCL .", "041-42,45,48"),
            ("g GSB", "042- 43 21"),
            ("g GTO 3", "043-43,22, 3"),
            ("1", "044- 1"),
            ("8", "045- 8"),
            ("f 4", "046- 42 4"),
            ("x<>y", "047- 34"),
            ("GTO 1", "048- 22 1"),
            ("g GTO 4", "049-43,22, 4"),
            ("Rdn", "050- 33"),
            ("g BSP", "051- 43 35"),
            ("g 0", "052- 43 0"),
            ("GTO 5", "053- 22 5"),
            ("1", "054- 1"),
            ("4", "055- 4"),
            ("5", "056- 5"),
            ("ENTER", "057- 36"),
            ("g GTO 5", "058-43,22, 5"),
            ("x<>y", "059- 34"),
            ("g 64", "060-43, 6, 4"),
            ("CHS", "061- 49"),
            ("g B", "062- 43 b"),
            ("x<>y", "063- 34"),
            ("g 44", "064-43, 4, 4"),
            ("GTO 2", "065- 22 2"),
            ("g R/S", nil),
            ("HEX 80000000", "80000000 h"),
            ("GSB B", "0.000000 00 [C]"),
            ("HEX 7F800000", nil),
            ("GSB B", "9.999999 99 [GC]"),
            ("HEX 00800000", nil),
            ("GSB B", "1.175494-38"),
            ("HEX 3F800001", nil),
            ("GSB B", "1.000000 00"),
            ("f BSP", "held 1000000119"),
        ])
    }

    /// Pages 118 and 119, Appendix D: the program that converts the calculator's
    /// floating-point format to an IEEE single-precision number, and its three examples.
    @Test func calculatorToIeeeFormat() {
        check([
            ("f 2 HEX 20 f STO", nil),
            ("g R/S", "000- [P]"),
            ("g GTO A", "001-43,22, A"),
            ("f 2", "002- 42 2"),
            ("HEX", "003- 23"),
            ("g 54", "004-43, 5, 4"),
            ("g 55", "005-43, 5, 5"),
            ("g CHS", "006- 43 49"),
            ("g GSB", "007- 43 21"),
            ("9", "008- 9"),
            ("D", "009- d"),
            ("+", "010- 40"),
            ("x<>y", "011- 34"),
            ("g 50", "012-43, 5, 0"),
            ("g 2", "013- 43 2"),
            ("g 40", "014-43, 4, 0"),
            ("g 8", "015- 43 8"),
            ("x<>y", "016- 34"),
            ("g 2", "017- 43 2"),
            ("GTO 9", "018- 22 9"),
            ("1", "019- 1"),
            ("+", "020- 40"),
            ("g GTO 6", "021-43,22, 6"),
            ("STO SST", "022- 44 32"),
            ("Rdn", "023- 33"),
            ("2", "024- 2"),
            ("0", "025- 0"),
            ("f STO", "026- 42 44"),
            ("8", "027- 8"),
            ("0", "028- 0"),
            ("+", "029- 40"),
            ("1", "030- 1"),
            ("8", "031- 8"),
            ("f 7", "032- 42 7"),
            ("f *", "033- 42 20"),
            ("g 64", "034-43, 6, 4"),
            ("g DEC", "035- 43 24"),
            ("f A", "036- 42 A"),
            ("RCL SST", "037- 45 32"),
            ("F", "038- F"),
            ("F", "039- F"),
            ("g 3", "040- 43 3"),
            ("GTO 7", "041- 22 7"),
            ("x<>y", "042- 34"),
            ("Rdn", "043- 33"),
            ("Rdn", "044- 33"),
            ("g BSP", "045- 43 35"),
            ("g Rdn", "046- 43 33"),
            ("g Rdn", "047- 43 33"),
            ("g 45", "048-43, 4, 5"),
            ("g GTO 7", "049-43,22, 7"),
            ("Rdn", "050- 33"),
            ("f +", "051- 42 40"),
            ("g 60", "052-43, 6, 0"),
            ("GSB 8", "053- 21 8"),
            ("9", "054- 9"),
            ("f F", "055- 42 F"),
            ("g 54", "056-43, 5, 4"),
            ("g GSB", "057- 43 21"),
            ("g GTO 8", "058-43,22, 8"),
            ("8", "059- 8"),
            ("f 4", "060- 42 4"),
            ("g GSB", "061- 43 21"),
            ("g GTO 9", "062-43,22, 9"),
            ("g 8", "063- 43 8"),
            ("3", "064- 3"),
            ("0", "065- 0"),
            ("g 1", "066- 43 1"),
            ("x<>y", "067- 34"),
            ("Rdn", "068- 33"),
            ("0", "069- 0"),
            ("x<>y", "070- 34"),
            ("f 4", "071- 42 4"),
            ("/", "072- 10"),
            ("0", "073- 0"),
            ("GTO 6", "074- 22 6"),
            ("g R/S", nil),
            ("f RCL .", nil),
            ("8 f CHS 72", "8 72"),
            ("GSB A", "7F800000 h [G]"),
            ("f RCL .", nil),
            ("1.404 f CHS", "1.404 00"),
            ("45 CHS", "1.404 -45"),
            ("GSB A", "1 h"),
            ("f RCL .", nil),
            ("3.141592654", "3.141592654"),
            ("GSB A", "40490Fdb h"),
        ])
    }
}
