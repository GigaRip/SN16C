// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import Foundation

/// Legends and grid position for one key on the 4 × 10 keyboard.
///
/// Legend strings use a little markup: `{x}` is an italic serif variable,
/// `|I|` an upright serif letter, `[n]` a subscript,
/// `‹x›` an italic serif variable as tall as the capitals beside it,
/// `«x»` a heavier, sturdier italic variable for a key face,
/// and a hair space (U+200A) a small fixed gap.
struct KeySpec: Identifiable {
    let key: Key
    let label: String
    let fLabel: String?
    let gLabel: String?
    let row: Int
    let col: Int

    var id: Key { key }

    init(_ key: Key, _ label: String, f: String? = nil, g: String? = nil, row: Int, col: Int) {
        self.key = key
        self.label = label
        self.fLabel = f
        self.gLabel = g
        self.row = row
        self.col = col
    }
}

/// A gold bracket grouping several f-shifted legends (SHOW, CLEAR, SET COMPL).
struct KeyGroup: Identifiable {
    let title: String
    let row: Int
    let firstCol: Int
    let lastCol: Int
    /// True when the keys below also carry their own gold legends under the bracket.
    let hasLabelsBelow: Bool

    var id: String { title }
}

enum KeyLayout {
    static let keys: [KeySpec] = [
        KeySpec(.a, "A", f: "SL", g: "LJ", row: 0, col: 0),
        KeySpec(.b, "B", f: "SR", g: "ASR", row: 0, col: 1),
        KeySpec(.c, "C", f: "RL", g: "RLC", row: 0, col: 2),
        KeySpec(.d, "D", f: "RR", g: "RRC", row: 0, col: 3),
        KeySpec(.e, "E", f: "RLn", g: "RLC[n]", row: 0, col: 4),
        KeySpec(.f, "F", f: "RRn", g: "RRC[n]", row: 0, col: 5),
        KeySpec(.d7, "7", f: "MASKL", g: "#B", row: 0, col: 6),
        KeySpec(.d8, "8", f: "MASKR", g: "ABS", row: 0, col: 7),
        KeySpec(.d9, "9", f: "RMD", g: "DBLR", row: 0, col: 8),
        KeySpec(.divide, "÷", f: "XOR", g: "DBL÷", row: 0, col: 9),

        KeySpec(.gsb, "GSB", f: "{x}≷(\u{200A}i\u{200A})", g: "RTN", row: 1, col: 0),
        KeySpec(.gto, "GTO", f: "{x}≷|I|", g: "LBL", row: 1, col: 1),
        KeySpec(.hex, "HEX", g: "DSZ", row: 1, col: 2),
        KeySpec(.dec, "DEC", g: "ISZ", row: 1, col: 3),
        KeySpec(.oct, "OCT", g: "√{x}", row: 1, col: 4),
        KeySpec(.bin, "BIN", g: "1/{x}", row: 1, col: 5),
        KeySpec(.d4, "4", f: "SB", g: "SF", row: 1, col: 6),
        KeySpec(.d5, "5", f: "CB", g: "CF", row: 1, col: 7),
        KeySpec(.d6, "6", f: "B?", g: "F?", row: 1, col: 8),
        KeySpec(.multiply, "×", f: "AND", g: "DBL×", row: 1, col: 9),

        KeySpec(.rs, "R/S", f: "(\u{200A}i\u{200A})", g: "P/R", row: 2, col: 0),
        KeySpec(.sst, "SST", f: "|I|", g: "BST", row: 2, col: 1),
        KeySpec(.rollDown, "R↓", f: "PRGM", g: "R↑", row: 2, col: 2),
        KeySpec(.swap, "«x»≷«y»", f: "REG", g: "PSE", row: 2, col: 3),
        KeySpec(.bsp, "BSP", f: "PREFIX", g: "CL\u{200A}‹x›", row: 2, col: 4),
        KeySpec(.enter, "ENTER", f: "WINDOW", g: "LST\u{200A}‹x›", row: 2, col: 5),
        KeySpec(.d1, "1", f: "1'S", g: "‹x›≤‹y›", row: 2, col: 6),
        KeySpec(.d2, "2", f: "2'S", g: "‹x›<0", row: 2, col: 7),
        KeySpec(.d3, "3", f: "UNSGN", g: "‹x›>‹y›", row: 2, col: 8),
        KeySpec(.subtract, "−", f: "NOT", g: "‹x›>0", row: 2, col: 9),

        KeySpec(.on, "ON", row: 3, col: 0),
        KeySpec(.shiftF, "f", row: 3, col: 1),
        KeySpec(.shiftG, "g", row: 3, col: 2),
        KeySpec(.sto, "STO", f: "WSIZE", g: "<", row: 3, col: 3),
        KeySpec(.rcl, "RCL", f: "FLOAT", g: ">", row: 3, col: 4),
        KeySpec(.d0, "0", f: "MEM", g: "‹x›≠‹y›", row: 3, col: 6),
        KeySpec(.dot, "•", f: "STATUS", g: "‹x›≠0", row: 3, col: 7),
        KeySpec(.chs, "CHS", f: "EEX", g: "‹x›=‹y›", row: 3, col: 8),
        KeySpec(.add, "+", f: "OR", g: "‹x›=0", row: 3, col: 9),
    ]

    static let groups: [KeyGroup] = [
        KeyGroup(title: "SHOW", row: 1, firstCol: 2, lastCol: 5, hasLabelsBelow: false),
        KeyGroup(title: "CLEAR", row: 2, firstCol: 2, lastCol: 4, hasLabelsBelow: true),
        KeyGroup(title: "SET COMPL", row: 2, firstCol: 6, lastCol: 8, hasLabelsBelow: true),
    ]
}
