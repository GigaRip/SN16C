// -----------------------------------------------------------------------------
// Copyright © 2026 GigaRip LLC.
//
// Licensed under the MIT License or the Apache License, Version 2.0, at your
// option. See LICENSE-MIT and LICENSE-APACHE in the repository root.
//
// SPDX-License-Identifier: MIT OR Apache-2.0
// -----------------------------------------------------------------------------

import SwiftUI

/// The underside of the calculator: the quick-reference label printed on the
/// real machine's back (errors, which operations set the C and G flags, how
/// the shifts move bits, and the flag numbers), on the moulded case.
struct BackView: View {
    /// The size the label is laid out at. It is scaled to whatever size the view is given.
    static let size = CGSize(width: 802, height: 562)
    private static let ink = Color(white: 0.86)
    private static let line: CGFloat = 1.4

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / Self.size.width, y: size.height / Self.size.height)
            drawCase(&context, Self.size)
            drawBatteryDiagram(&context)
            drawErrorTable(&context)
            drawFlagTable(&context)
            drawSetFlagTable(&context)
            drawCredit(&context)
        }
    }

    // MARK: Helpers

    private func text(
        _ context: inout GraphicsContext, _ string: String, at point: CGPoint, size: CGFloat = 11,
        anchor: UnitPoint = .center, color: Color = BackView.ink, font: String = "Helvetica-Bold"
    ) {
        context.draw(Text(string).font(.custom(font, size: size)).foregroundStyle(color), at: point, anchor: anchor)
    }

    private func stroke(_ context: inout GraphicsContext, _ path: Path, width: CGFloat = BackView.line) {
        context.stroke(path, with: .color(Self.ink), style: StrokeStyle(lineWidth: width, lineJoin: .miter))
    }

    private func lines(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        return path
    }

    /// A line ending in a solid arrowhead at its last point.
    private func arrow(_ context: inout GraphicsContext, _ points: [CGPoint]) {
        stroke(&context, lines(points), width: 1.1)
        let tip = points[points.count - 1], from = points[points.count - 2]
        let angle = atan2(tip.y - from.y, tip.x - from.x)
        var head = Path()
        head.move(to: tip)
        head.addLine(to: CGPoint(x: tip.x - 6 * cos(angle - 0.42), y: tip.y - 6 * sin(angle - 0.42)))
        head.addLine(to: CGPoint(x: tip.x - 6 * cos(angle + 0.42), y: tip.y - 6 * sin(angle + 0.42)))
        head.closeSubpath()
        context.fill(head, with: .color(Self.ink))
    }

    /// A key legend in its outlined box, centred on `center`.
    private func keyBox(_ context: inout GraphicsContext, _ label: String, center: CGPoint, width: CGFloat) {
        let rect = CGRect(x: center.x - width / 2, y: center.y - 8, width: width, height: 16)
        stroke(&context, Path(roundedRect: rect, cornerRadius: 1), width: 1.3)
        // Text is centred on its line, which leaves room for descenders, so a legend in
        // capitals sits high. Lower those to centre the capitals themselves.
        let drop: CGFloat = label.contains(where: \.isUppercase) ? 1 : 0
        text(&context, label, at: CGPoint(x: center.x, y: center.y + drop), size: 10.5)
    }

    // MARK: Case

    /// The label's outline: one sticker, notched at the corners to clear the feet
    /// and stepped at the top left to clear the battery door.
    private static let sticker: Path = {
        let corners = [
            // Outer edges line up with the feet's outer edges; each notch clears its foot by 4 points.
            CGPoint(x: 10, y: 110), CGPoint(x: 210, y: 110), CGPoint(x: 210, y: 54), CGPoint(x: 714, y: 54),
            CGPoint(x: 714, y: 110), CGPoint(x: 792, y: 110), CGPoint(x: 792, y: 448), CGPoint(x: 714, y: 448),
            CGPoint(x: 714, y: 522), CGPoint(x: 88, y: 522), CGPoint(x: 88, y: 448), CGPoint(x: 10, y: 448),
        ]
        // Round every corner a little, as a die-cut label has.
        var path = Path()
        let count = corners.count
        for index in 0..<count {
            let corner = corners[index], next = corners[(index + 1) % count]
            if index == 0 {
                path.move(to: CGPoint(x: (corner.x + next.x) / 2, y: (corner.y + next.y) / 2))
            }
            let after = corners[(index + 2) % count]
            path.addArc(tangent1End: next, tangent2End: after, radius: 5)
        }
        path.closeSubpath()
        return path
    }()

    private func drawCase(_ context: inout GraphicsContext, _ size: CGSize) {
        let caseColor = Color(white: 0.115)
        let body = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 12)
        context.fill(body, with: .linearGradient(
            Gradient(colors: [Color(white: 0.135), caseColor, Color(white: 0.085)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
        context.stroke(body, with: .color(Color(white: 0.27)), lineWidth: 1)

        // The lip along the front edge.
        context.stroke(
            lines([CGPoint(x: 10, y: 544), CGPoint(x: size.width - 10, y: 544)]), with: .color(Color(white: 0.05)), lineWidth: 1.5)

        // Battery door: it runs up to the top edge, with three grip ridges near the top.
        var door = Path()
        door.addLines([
            CGPoint(x: 89, y: 0), CGPoint(x: 89, y: 16), CGPoint(x: 94, y: 16), CGPoint(x: 94, y: 106),
            CGPoint(x: 206, y: 106), CGPoint(x: 206, y: 0),
        ])
        context.fill(door, with: .color(Color(white: 0.145)))
        context.stroke(door, with: .color(Color(white: 0.04)), lineWidth: 1.5)
        for index in 0..<3 {
            let y = 41 + CGFloat(index) * 7
            context.stroke(
                lines([CGPoint(x: 99, y: y), CGPoint(x: 201, y: y)]), with: .color(Color(white: 0.06)), lineWidth: 2.5)
            context.stroke(
                lines([CGPoint(x: 99, y: y + 2), CGPoint(x: 201, y: y + 2)]), with: .color(Color(white: 0.22)), lineWidth: 0.7)
        }

        // Along the top the case slopes away to a thinner edge. The slope catches the
        // light, and ends in a crease that runs the full width, door included, just
        // above the grips.
        let crease: CGFloat = 33
        var slope = context
        slope.clip(to: body)
        slope.fill(
            Path(CGRect(x: 0, y: 0, width: size.width, height: crease)),
            with: .linearGradient(
                Gradient(colors: [Color.white.opacity(0.075), Color.white.opacity(0.03)]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: crease)))
        context.stroke(
            lines([CGPoint(x: 1, y: crease), CGPoint(x: size.width - 1, y: crease)]), with: .color(Color(white: 0.05)), lineWidth: 1.5)
        context.stroke(
            lines([CGPoint(x: 1, y: crease + 1.5), CGPoint(x: size.width - 1, y: crease + 1.5)]),
            with: .color(Color(white: 0.2)), lineWidth: 0.7)

        // Rubber feet, one in each corner.
        for foot in [
            CGRect(x: 10, y: 58, width: 74, height: 48), CGRect(x: 718, y: 58, width: 74, height: 48),
            CGRect(x: 10, y: 452, width: 74, height: 48), CGRect(x: 718, y: 452, width: 74, height: 48),
        ] {
            let shape = Path(roundedRect: foot, cornerRadius: 4)
            context.fill(shape, with: .linearGradient(
                Gradient(colors: [Color(red: 0.20, green: 0.21, blue: 0.24), Color(red: 0.15, green: 0.16, blue: 0.18)]),
                startPoint: CGPoint(x: 0, y: foot.minY), endPoint: CGPoint(x: 0, y: foot.maxY)))
            context.stroke(shape, with: .color(Color(white: 0.05)), lineWidth: 1)
        }

        // The printed label: a matte black sticker, darker than the case it is stuck to.
        context.fill(Self.sticker, with: .color(Color(white: 0.045)))
        context.stroke(Self.sticker, with: .color(Color(white: 0.17)), lineWidth: 0.8)
    }

    private func drawBatteryDiagram(_ context: inout GraphicsContext) {
        // The battery type: a button cell seen from its positive face, with its designation.
        let cell = CGRect(x: 42, y: 150, width: 26, height: 26)
        stroke(&context, Path(ellipseIn: cell), width: 1.3)
        stroke(&context, Path(ellipseIn: cell.insetBy(dx: 3.5, dy: 3.5)), width: 0.7)
        stroke(&context, lines([CGPoint(x: cell.midX - 4.5, y: cell.midY), CGPoint(x: cell.midX + 4.5, y: cell.midY)]), width: 1.3)
        stroke(&context, lines([CGPoint(x: cell.midX, y: cell.midY - 4.5), CGPoint(x: cell.midX, y: cell.midY + 4.5)]), width: 1.3)
        text(&context, "LR44", at: CGPoint(x: cell.maxX + 3, y: cell.maxY - 5), size: 8, anchor: .leading)

        // Three cells side by side, each drawn end-on to its neighbour with a rounded cap.
        for index in 0..<3 {
            let x = 112 + CGFloat(index) * 33
            let top: CGFloat = 132, bottom: CGFloat = 196
            var cell = Path()
            cell.move(to: CGPoint(x: x, y: top))
            cell.addLine(to: CGPoint(x: x + 14, y: top))
            cell.addQuadCurve(to: CGPoint(x: x + 22, y: top + 10), control: CGPoint(x: x + 22, y: top))
            cell.addLine(to: CGPoint(x: x + 22, y: bottom - 10))
            cell.addQuadCurve(to: CGPoint(x: x + 14, y: bottom), control: CGPoint(x: x + 22, y: bottom))
            cell.addLine(to: CGPoint(x: x, y: bottom))
            cell.closeSubpath()
            stroke(&context, cell, width: 1.4)
            // The terminal cap on the rounded end.
            var cap = Path()
            cap.move(to: CGPoint(x: x + 22, y: top + 9))
            cap.addQuadCurve(to: CGPoint(x: x + 27, y: top + 15), control: CGPoint(x: x + 27, y: top + 9))
            cap.addLine(to: CGPoint(x: x + 27, y: bottom - 15))
            cap.addQuadCurve(to: CGPoint(x: x + 22, y: bottom - 9), control: CGPoint(x: x + 27, y: bottom - 9))
            stroke(&context, cap, width: 1.1)
        }
        text(&context, "#1", at: CGPoint(x: 189, y: 162), size: 9)
    }

    // MARK: Tables

    private func drawErrorTable(_ context: inout GraphicsContext) {
        let left: CGFloat = 30, top: CGFloat = 207, width: CGFloat = 264, header: CGFloat = 22, row: CGFloat = 24.5
        let entries = [
            "y÷0, √−4,…", "FLOAT>9,GTO.>9,WINDOW>7,F>5", "MASK,B,RL,RR>WSIZE;WSIZE>64",
            "Rn>MEM", "LBL?,GTO>MEM,PRGM>203", ">4 RTN", "R≠FLOAT",
        ]
        let bottom = top + header + row * CGFloat(entries.count)
        stroke(&context, Path(CGRect(x: left, y: top, width: width, height: bottom - top)), width: 1.8)
        stroke(&context, lines([CGPoint(x: left + 18, y: top), CGPoint(x: left + 18, y: bottom)]))
        text(&context, "Error", at: CGPoint(x: left + 18 + (width - 18) / 2, y: top + header / 2 + 1), size: 12)
        for (index, entry) in entries.enumerated() {
            let y = top + header + row * CGFloat(index)
            stroke(&context, lines([CGPoint(x: left, y: y), CGPoint(x: left + width, y: y)]))
            text(&context, String(index), at: CGPoint(x: left + 9, y: y + row / 2), size: 12)
            if index == 5 {
                text(&context, ">4", at: CGPoint(x: left + 22, y: y + row / 2), size: 12, anchor: .leading)
                keyBox(&context, "RTN", center: CGPoint(x: left + 58, y: y + row / 2), width: 30)
            } else {
                text(&context, entry, at: CGPoint(x: left + 22, y: y + row / 2), size: 12, anchor: .leading)
            }
        }
    }

    private func drawSetFlagTable(_ context: inout GraphicsContext) {
        let left: CGFloat = 664, top: CGFloat = 207, width: CGFloat = 94, header: CGFloat = 23, row: CGFloat = 24.5
        let entries = ["", "", "", "0…0A7", "C", "G"]
        let bottom = top + header + row * CGFloat(entries.count)
        stroke(&context, Path(CGRect(x: left, y: top, width: width, height: bottom - top)), width: 1.8)
        stroke(&context, lines([CGPoint(x: left + 18, y: top), CGPoint(x: left + 18, y: bottom)]))
        text(&context, "SF", at: CGPoint(x: left + 18 + (width - 18) / 2, y: top + header / 2 + 1), size: 12)
        for (index, entry) in entries.enumerated() {
            let y = top + header + row * CGFloat(index)
            stroke(&context, lines([CGPoint(x: left, y: y), CGPoint(x: left + width, y: y)]))
            text(&context, String(index), at: CGPoint(x: left + 9, y: y + row / 2), size: 12)
            text(&context, entry, at: CGPoint(x: left + 23, y: y + row / 2), size: 12, anchor: .leading)
        }
    }

    private func drawFlagTable(_ context: inout GraphicsContext) {
        let left: CGFloat = 316, top: CGFloat = 78, right: CGFloat = 636
        let opRight = left + 68, cRight = opRight + 21, gRight = cRight + 21
        let header: CGFloat = 24, row: CGFloat = 29.6
        // (key legends, carry, out-of-range, note). × = affected, – – = unchanged, o = cleared.
        let rows: [([String], String, String, String)] = [
            (["+", "−"], "×", "×", ""), (["×"], "– –", "×", ""), (["÷"], "×", "×", "RMD≠0 → C"),
            (["√x"], "×", "– –", "RMD≠0 → C"), (["CHS", "ABS"], "– –", "×", ""),
            (["DBL×"], "– –", "o", "y · x → (X&Y)"), (["DBL÷"], "×", "o", "(y&z) ÷ x → X ; RMD≠0 → C"),
            (["SL"], "×", "– –", ""), (["SR"], "×", "– –", ""), (["ASR"], "×", "– –", ""), (["RL"], "×", "– –", ""),
            (["RR"], "×", "– –", ""), (["RLC"], "×", "– –", ""), (["RRC"], "×", "– –", ""),
        ]
        let bottom = top + header + row * CGFloat(rows.count)
        stroke(&context, Path(CGRect(x: left, y: top, width: right - left, height: bottom - top)), width: 1.8)
        for x in [opRight, cRight, gRight] {
            stroke(&context, lines([CGPoint(x: x, y: top), CGPoint(x: x, y: bottom)]))
        }
        text(&context, "C", at: CGPoint(x: (opRight + cRight) / 2, y: top + header / 2 + 1), size: 12)
        text(&context, "G", at: CGPoint(x: (cRight + gRight) / 2, y: top + header / 2 + 1), size: 12)

        for (index, entry) in rows.enumerated() {
            let y = top + header + row * CGFloat(index)
            let middle = y + row / 2
            // The shift diagrams share one open panel: from SR down, the row lines stop just
            // past the G column, leaving a short tick on each side of the panel.
            if index >= 8 {
                stroke(&context, lines([CGPoint(x: left, y: y), CGPoint(x: gRight + 6, y: y)]))
                stroke(&context, lines([CGPoint(x: right - 6, y: y), CGPoint(x: right, y: y)]))
            } else {
                stroke(&context, lines([CGPoint(x: left, y: y), CGPoint(x: right, y: y)]))
            }

            let (keys, carry, range, note) = entry
            if keys.count == 2 {
                let width: CGFloat = keys[0].count > 1 ? 27 : 17
                keyBox(&context, keys[0], center: CGPoint(x: left + 34 - width / 2 - 1.5, y: middle), width: width)
                keyBox(&context, keys[1], center: CGPoint(x: left + 34 + width / 2 + 1.5, y: middle), width: width)
            } else {
                keyBox(&context, keys[0], center: CGPoint(x: left + 34, y: middle), width: keys[0].count > 2 ? 40 : (keys[0].count > 1 ? 28 : 18))
            }
            text(&context, carry, at: CGPoint(x: (opRight + cRight) / 2, y: middle), size: 11)
            text(&context, range, at: CGPoint(x: (cRight + gRight) / 2, y: middle), size: 11)
            if !note.isEmpty {
                text(&context, note, at: CGPoint(x: gRight + 8, y: middle), size: 11.5, anchor: .leading)
            } else if index >= 7 {
                drawShiftDiagram(&context, index - 7, y: middle, from: gRight + 14, to: right - 12)
            }
        }
    }

    /// The bit-movement pictures for SL, SR, ASR, RL, RR, RLC and RRC.
    private func drawShiftDiagram(_ context: inout GraphicsContext, _ kind: Int, y: CGFloat, from x0: CGFloat, to x1: CGFloat) {
        let leftward = [0, 3, 5].contains(kind)  // SL, RL, RLC move bits left
        let box: CGFloat = 11, gap: CGFloat = 18, loop = y + 11
        // The carry box sits at the end the bits fall off; the word fills the rest. On the
        // right the box stands hard against the loop; on the left it is set in from it.
        let carryX = leftward ? x0 + 12 : x1 - 5 - box
        // SL and SR have no loop, and share one shorter word: its right end in line with
        // the words of ASR, RR and RRC, its left end set in to leave room for the C or o.
        let plainShift = kind < 2
        let wordLeft = plainShift ? x0 + 33 : leftward ? carryX + box + gap : x0 + 12
        let wordRight = plainShift ? x1 - 5 - box - gap : leftward ? x1 - 12 : carryX - gap
        let word = CGRect(x: wordLeft, y: y - 4.5, width: wordRight - wordLeft, height: 9)

        stroke(&context, Path(word), width: 1.1)
        // SL's carry box sits out at the left edge, in line with the loops on the rows
        // below and with SR's o.
        let carry = CGRect(x: kind == 0 ? x0 + 3 : carryX, y: y - box / 2, width: box, height: box)
        stroke(&context, Path(carry), width: 1.1)
        text(&context, "C", at: CGPoint(x: carry.midX, y: y), size: 8.5)

        if leftward {
            arrow(&context, [CGPoint(x: wordRight - 5, y: y), CGPoint(x: wordLeft + 4, y: y)])
            arrow(&context, [CGPoint(x: wordLeft, y: y), CGPoint(x: carry.maxX, y: y)])
        } else {
            arrow(&context, [CGPoint(x: wordLeft + 5, y: y), CGPoint(x: wordRight - 4, y: y)])
            arrow(&context, [CGPoint(x: wordRight, y: y), CGPoint(x: carry.minX, y: y)])
        }

        switch kind {
        case 0:  // SL: a zero comes in at the right
            // The o stands where the carry boxes of the rightward rows do.
            text(&context, "o", at: CGPoint(x: x1 - 5 - box / 2, y: y - 1), size: 11)
            arrow(&context, [CGPoint(x: x1 - 5 - box, y: y), CGPoint(x: wordRight, y: y)])
        case 1:  // SR: a zero comes in at the left
            text(&context, "o", at: CGPoint(x: x0 + 3 + box / 2, y: y - 1), size: 11)
            arrow(&context, [CGPoint(x: x0 + 3 + box, y: y), CGPoint(x: wordLeft, y: y)])
        case 2:  // ASR: the sign bit is copied back into itself
            arrow(&context, [
                CGPoint(x: wordLeft + 12, y: y + 4.5), CGPoint(x: wordLeft + 12, y: loop), CGPoint(x: wordLeft - 9, y: loop),
                CGPoint(x: wordLeft - 9, y: y), CGPoint(x: wordLeft, y: y),
            ])
        case 3:  // RL: the bit leaving the left re-enters at the right
            arrow(&context, [
                CGPoint(x: wordLeft - gap / 2, y: y), CGPoint(x: wordLeft - gap / 2, y: loop), CGPoint(x: x1 - 3, y: loop),
                CGPoint(x: x1 - 3, y: y), CGPoint(x: wordRight, y: y),
            ])
        case 4:  // RR
            arrow(&context, [
                CGPoint(x: wordRight + gap / 2, y: y), CGPoint(x: wordRight + gap / 2, y: loop), CGPoint(x: x0 + 3, y: loop),
                CGPoint(x: x0 + 3, y: y), CGPoint(x: wordLeft, y: y),
            ])
        case 5:  // RLC: the loop runs through the carry
            arrow(&context, [
                CGPoint(x: carry.minX, y: y), CGPoint(x: x0 + 3, y: y), CGPoint(x: x0 + 3, y: loop), CGPoint(x: x1 - 3, y: loop),
                CGPoint(x: x1 - 3, y: y), CGPoint(x: wordRight, y: y),
            ])
        default:  // RRC
            arrow(&context, [
                CGPoint(x: carry.maxX, y: y), CGPoint(x: x1 - 3, y: y), CGPoint(x: x1 - 3, y: loop), CGPoint(x: x0 + 3, y: loop),
                CGPoint(x: x0 + 3, y: y), CGPoint(x: wordLeft, y: y),
            ])
        }
    }

    private func drawCredit(_ context: inout GraphicsContext) {
        let linesOfText = ["\u{201C}Built with admiration and care", "by softwarenerd using AI.\u{201D}"]
        for (index, string) in linesOfText.enumerated() {
            // Its top is level with the top of the bottom-left foot, as the notice is on the real label.
            let point = CGPoint(x: index == 0 ? 100 : 105, y: 452 + CGFloat(index) * 13.5)
            context.draw(
                Text(string).font(.custom("Helvetica-Bold", size: 9.5)).kerning(0.6).foregroundStyle(Self.ink),
                at: point, anchor: .topLeading)
        }
    }
}
