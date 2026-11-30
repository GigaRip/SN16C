// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// HP-16C floating-point decimal number: ±d.ddddddddd × 10^exponent, with a
/// ten-digit mantissa and a two-digit exponent. Arithmetic is exact decimal,
/// rounded half-up to ten digits — not IEEE binary.
struct DecimalFloat: Equatable {
    var negative = false
    /// Zero, or ten digits in 1_000_000_000...9_999_999_999.
    var mantissa: UInt64 = 0
    /// Power of ten of the leading mantissa digit, -99...99.
    var exponent = 0

    static let zero = DecimalFloat()

    var isZero: Bool { mantissa == 0 }

    var negated: DecimalFloat {
        isZero ? self : DecimalFloat(negative: !negative, mantissa: mantissa, exponent: exponent)
    }

    var magnitude: DecimalFloat {
        DecimalFloat(negative: false, mantissa: mantissa, exponent: exponent)
    }

    static func pow10(_ n: Int) -> UInt128 {
        (0..<n).reduce(1) { result, _ in result * 10 }
    }

    /// Rounds `coefficient × 10^scale` to ten digits. Overflow clamps to
    /// ±9.999999999 × 10^99; underflow becomes zero.
    static func make(negative: Bool, coefficient: UInt128, scale: Int) -> (value: DecimalFloat, overflow: Bool) {
        guard coefficient != 0 else { return (.zero, false) }
        var coefficient = coefficient
        var scale = scale
        var count = 0
        var probe = coefficient
        while probe != 0 {
            probe /= 10
            count += 1
        }
        if count > 10 {
            let divisor = pow10(count - 10)
            let remainder = coefficient % divisor
            coefficient /= divisor
            if remainder * 2 >= divisor { coefficient += 1 }
            scale += count - 10
            if coefficient == pow10(10) {
                coefficient /= 10
                scale += 1
            }
        } else if count < 10 {
            coefficient *= pow10(10 - count)
            scale -= 10 - count
        }
        let exponent = scale + 9
        if exponent > 99 {
            return (DecimalFloat(negative: negative, mantissa: 9_999_999_999, exponent: 99), true)
        }
        if exponent < -99 { return (.zero, false) }
        return (DecimalFloat(negative: negative, mantissa: UInt64(coefficient), exponent: exponent), false)
    }

    // MARK: - Arithmetic

    static func add(_ a: DecimalFloat, _ b: DecimalFloat) -> (value: DecimalFloat, overflow: Bool) {
        if a.isZero { return (b, false) }
        if b.isZero { return (a, false) }
        let (big, small) = a.exponent >= b.exponent ? (a, b) : (b, a)
        let gap = big.exponent - small.exponent
        // Beyond this the smaller operand cannot reach the rounding digit.
        guard gap <= 20 else { return (big, false) }
        let bigCoefficient = UInt128(big.mantissa) * pow10(gap)
        let smallCoefficient = UInt128(small.mantissa)
        let scale = small.exponent - 9
        if big.negative == small.negative {
            return make(negative: big.negative, coefficient: bigCoefficient + smallCoefficient, scale: scale)
        }
        if bigCoefficient >= smallCoefficient {
            return make(negative: big.negative, coefficient: bigCoefficient - smallCoefficient, scale: scale)
        }
        return make(negative: small.negative, coefficient: smallCoefficient - bigCoefficient, scale: scale)
    }

    static func subtract(_ a: DecimalFloat, _ b: DecimalFloat) -> (value: DecimalFloat, overflow: Bool) {
        add(a, b.negated)
    }

    static func multiply(_ a: DecimalFloat, _ b: DecimalFloat) -> (value: DecimalFloat, overflow: Bool) {
        make(
            negative: a.negative != b.negative,
            coefficient: UInt128(a.mantissa) * UInt128(b.mantissa),
            scale: a.exponent + b.exponent - 18)
    }

    /// Returns nil when dividing by zero.
    static func divide(_ a: DecimalFloat, _ b: DecimalFloat) -> (value: DecimalFloat, overflow: Bool)? {
        guard !b.isZero else { return nil }
        return make(
            negative: a.negative != b.negative,
            coefficient: UInt128(a.mantissa) * pow10(20) / UInt128(b.mantissa),
            scale: a.exponent - b.exponent - 20)
    }

    /// Returns nil for a negative argument.
    var squareRoot: DecimalFloat? {
        guard !negative else { return nil }
        guard !isZero else { return .zero }
        var coefficient = UInt128(mantissa)
        var scale = exponent - 9
        if scale % 2 != 0 {
            coefficient *= 10
            scale -= 1
        }
        coefficient *= Self.pow10(20)
        var root = UInt128(Double(coefficient).squareRoot())
        while root * root > coefficient { root -= 1 }
        while (root + 1) * (root + 1) <= coefficient { root += 1 }
        return Self.make(negative: false, coefficient: root, scale: scale / 2 - 10).value
    }

    // MARK: - 56-bit BCD register format

    private static let signNibble: UInt64 = 9

    /// Fourteen BCD nibbles: mantissa sign, ten mantissa digits, then a
    /// three-digit exponent in ten's-complement form (-17 is stored as 983).
    var word: UInt64 {
        guard !isZero else { return 0 }
        var result: UInt64 = negative ? Self.signNibble : 0
        var divisor: UInt64 = 1_000_000_000
        for _ in 0..<10 {
            result = result << 4 | (mantissa / divisor % 10)
            divisor /= 10
        }
        let field = UInt64(exponent >= 0 ? exponent : 1000 + exponent)
        return result << 12 | (field / 100) << 8 | (field / 10 % 10) << 4 | field % 10
    }

    /// Decodes a register word; nil if it isn't valid floating-point format.
    init?(word: UInt64) {
        guard word >> 56 == 0 else { return nil }
        if word == 0 {
            self = .zero
            return
        }
        let sign = word >> 52
        guard sign == 0 || sign == Self.signNibble else { return nil }
        var mantissa: UInt64 = 0
        for position in stride(from: 12, through: 3, by: -1) {
            let digit = word >> UInt64(position * 4) & 0xF
            guard digit <= 9 else { return nil }
            mantissa = mantissa * 10 + digit
        }
        guard mantissa >= 1_000_000_000 else { return nil }
        let exponentSign = word >> 8 & 0xF
        let tens = word >> 4 & 0xF
        let ones = word & 0xF
        guard exponentSign == 0 || exponentSign == 9, tens <= 9, ones <= 9 else { return nil }
        let field = Int(tens * 10 + ones)
        let exponent = exponentSign == 0 ? field : field - 100
        guard exponent != -100 else { return nil }
        self.init(negative: sign != 0, mantissa: mantissa, exponent: exponent)
    }

    init(negative: Bool = false, mantissa: UInt64 = 0, exponent: Int = 0) {
        self.negative = negative
        self.mantissa = mantissa
        self.exponent = exponent
    }

    // MARK: - Conversion to and from integer mode

    /// `magnitude × 2^binaryExponent`, as produced when FLOAT is pressed in Integer mode.
    static func fromInteger(negative: Bool, magnitude: UInt64, binaryExponent: Int) -> (value: DecimalFloat, overflow: Bool) {
        guard magnitude != 0 else { return (.zero, false) }
        // 2^±400 is already far outside 10^±99 for any 64-bit magnitude.
        if binaryExponent > 400 { return make(negative: negative, coefficient: 1, scale: 200) }
        if binaryExponent < -400 { return (.zero, false) }
        let limit = pow10(36)
        var coefficient = UInt128(magnitude)
        var scale = 0
        for _ in 0..<abs(binaryExponent) {
            if binaryExponent > 0 {
                coefficient *= 2
            } else {
                coefficient *= 5  // halving is ×5 ÷10
                scale -= 1
            }
            if coefficient >= limit {
                coefficient /= 10
                scale += 1
            }
        }
        return make(negative: negative, coefficient: coefficient, scale: scale)
    }

    /// Splits the value into `mantissa × 2^exponent` with 2^31 ≤ mantissa < 2^32,
    /// as produced when leaving Floating Point mode.
    var binaryParts: (mantissa: UInt64, exponent: Int) {
        guard !isZero else { return (0, 0) }
        var value = UInt128(mantissa)
        var binary = 0
        let decimal = exponent - 9
        if decimal > 0 {
            for _ in 0..<decimal {
                value *= 10
                while value >> 100 != 0 {
                    value >>= 1
                    binary += 1
                }
            }
        } else {
            for _ in 0..<(-decimal) {
                while value >> 120 == 0 {
                    value <<= 1
                    binary -= 1
                }
                value /= 10
            }
        }
        let length = 128 - value.leadingZeroBitCount
        if length > 32 {
            let shift = UInt128(length - 32)
            value = (value + (1 << (shift - 1))) >> shift
            binary += length - 32
            if value >> 32 != 0 {
                value >>= 1
                binary += 1
            }
        } else if length < 32 {
            value <<= UInt128(32 - length)
            binary -= 32 - length
        }
        return (UInt64(value), binary)
    }

    /// Integer part of the magnitude, or nil if it is too large for an Int.
    var integerPart: Int? {
        if exponent < 0 { return 0 }
        guard exponent <= 9 else { return nil }
        return Int(mantissa / UInt64(Self.pow10(9 - exponent)))
    }

    // MARK: - Display

    /// LCD cells for FIX `decimals` or scientific notation. FIX falls back to
    /// scientific when the number is too large, or too small to show even one digit.
    func cells(decimals: Int, scientific: Bool) -> [LCD.Cell] {
        if !scientific, let fixed = fixedParts(decimals: decimals) {
            return Self.layout(negative: negative, integer: fixed.integer, fraction: fixed.fraction, exponent: nil)
        }
        // Scientific notation always shows seven mantissa digits, and cuts the rest off
        // rather than rounding: 1.9999999 shows as 1.999999.
        let digits = mantissa / 1000
        let text = Self.padded(digits, to: 7)
        return Self.layout(
            negative: negative,
            integer: String(text.prefix(1)),
            fraction: String(text.dropFirst()),
            exponent: (exponent < 0, Self.padded(UInt64(abs(exponent)), to: 2)))
    }

    private func fixedParts(decimals: Int) -> (integer: String, fraction: String)? {
        if isZero { return ("0", String(repeating: "0", count: decimals)) }
        guard exponent < 10 else { return nil }
        let most = 10 - max(exponent + 1, 1)  // decimals that fit beside the integer digits
        // A number too small for the chosen places gets more of them, up to what fits,
        // until its first digit shows: 0.0045 in FIX 2 is 0.005.
        for places in min(decimals, most)...most {
            if let parts = fixedParts(places: places) { return parts }
        }
        return nil
    }

    /// The number rounded to exactly `places` decimals, or nil if that rounds to zero.
    private func fixedParts(places: Int) -> (integer: String, fraction: String)? {
        var places = places
        let drop = 9 - exponent - places
        guard drop <= 10 else { return nil }
        let divisor = UInt64(Self.pow10(drop))
        let rounded = (mantissa + divisor / 2) / divisor
        guard rounded != 0 else { return nil }
        var text = String(rounded)
        if text.count > 10 {
            guard places > 0 else { return nil }
            text.removeLast()
            places -= 1
        }
        if text.count < places + 1 { text = String(repeating: "0", count: places + 1 - text.count) + text }
        return (String(text.dropLast(places)), String(text.suffix(places)))
    }

    private static func padded(_ value: UInt64, to width: Int) -> String {
        let text = String(value)
        return String(repeating: "0", count: max(0, width - text.count)) + text
    }

    /// Left-justified mantissa with digit separators, plus an optional exponent in the last three cells.
    static func layout(
        negative: Bool, integer: String, fraction: String, exponent: (negative: Bool, digits: String)?,
        showsPoint: Bool = true
    ) -> [LCD.Cell] {
        var cells = [LCD.Cell](repeating: LCD.Cell(), count: LCD.cellCount)
        if negative { cells[0].char = "-" }
        let last = exponent == nil ? 10 : 7
        var position = 1
        let integerDigits = Array(integer)
        for (index, digit) in integerDigits.enumerated() where position <= last {
            cells[position].char = digit
            let remaining = integerDigits.count - 1 - index
            if remaining == 0 {
                cells[position].dot = showsPoint
            } else if remaining % 3 == 0 {
                cells[position].comma = true
            }
            position += 1
        }
        for digit in fraction where position <= last {
            cells[position].char = digit
            position += 1
        }
        if let exponent {
            if exponent.negative { cells[8].char = "-" }
            for (offset, digit) in exponent.digits.suffix(2).enumerated() { cells[9 + offset].char = digit }
        }
        return cells
    }
}

/// Keystrokes of a floating-point number while it is being keyed in.
struct FloatEntry: Codable, Equatable {
    /// Digits as typed, with at most one ".".
    var mantissa = ""
    var negative = false
    /// Two exponent digits once EEX has been pressed.
    var exponent: String?
    var exponentNegative = false

    private var parts: (integer: String, fraction: String) {
        let pieces = mantissa.split(separator: ".", omittingEmptySubsequences: false)
        let integer = pieces.first.map(String.init) ?? ""
        return (integer.isEmpty ? "0" : integer, pieces.count > 1 ? String(pieces[1]) : "")
    }

    var digitCount: Int { mantissa.filter(\.isNumber).count }
    var integerDigitCount: Int { parts.integer.count }

    var value: DecimalFloat { evaluated.value }

    /// The number keyed so far, and whether it has gone out of range: past
    /// 9.999999999 × 10^99, or nonzero but too small to hold.
    var evaluated: (value: DecimalFloat, outOfRange: Bool) {
        let (integer, fraction) = parts
        var scale = -fraction.count
        if let exponent {
            let power = Int(exponent) ?? 0
            scale += exponentNegative ? -power : power
        }
        let coefficient = UInt128(integer + fraction) ?? 0
        let result = DecimalFloat.make(negative: negative, coefficient: coefficient, scale: scale)
        return (result.value, result.overflow || (coefficient != 0 && result.value.isZero))
    }

    var cells: [LCD.Cell] {
        var (integer, fraction) = parts
        if exponent != nil {
            // Digits that would run into the exponent field are hidden but kept.
            integer = String(integer.prefix(7))
            fraction = String(fraction.prefix(7 - integer.count))
        }
        // No decimal point shows until the point key has been pressed.
        return DecimalFloat.layout(
            negative: negative, integer: integer, fraction: fraction,
            exponent: exponent.map { (exponentNegative, $0) }, showsPoint: mantissa.contains("."))
    }
}
