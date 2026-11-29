import SwiftUI

/// Seven-segment LCD with the annunciator row underneath.
struct LCDView: View {
    let lcd: LCD

    private static let ink = Color(red: 0.10, green: 0.12, blue: 0.10)
    private static let glass = Color(red: 0.62, green: 0.66, blue: 0.57)

    // Segments: a top, b upper-right, c lower-right, d bottom, e lower-left, f upper-left, g middle.
    private static let segments: [Character: String] = [
        "0": "abcdef", "1": "bc", "2": "abdeg", "3": "abcdg", "4": "bcfg",
        "5": "acdfg", "6": "acdefg", "7": "abc", "8": "abcdefg", "9": "abcdfg",
        "A": "abcefg", "b": "cdefg", "C": "adef", "d": "bcdeg", "E": "adefg",
        "F": "aefg", "h": "cefg", "o": "cdeg", "r": "eg", "P": "abefg", "-": "g",
    ]

    var body: some View {
        Canvas { context, size in
            let cellWidth = size.width / CGFloat(LCD.cellCount + 1)
            let glyphWidth = cellWidth * 0.52
            let glyphHeight = size.height * 0.50
            let top = size.height * 0.16

            for (index, cell) in lcd.cells.enumerated() {
                let originX = cellWidth * (CGFloat(index) + 0.6)
                let lit = Self.segments[cell.char] ?? ""
                for name in "abcdefg" {
                    let path = segmentPath(name, x: originX, y: top, w: glyphWidth, h: glyphHeight)
                    context.fill(path, with: .color(Self.ink.opacity(lit.contains(name) ? 1 : 0.035)))
                }
                let dot = CGRect(x: originX + glyphWidth + 4, y: top + glyphHeight - 1.5, width: 3.5, height: 3.5)
                context.fill(Path(dot), with: .color(Self.ink.opacity(cell.dot || cell.comma ? 1 : 0.035)))
                if cell.comma {
                    var tail = Path()
                    tail.move(to: CGPoint(x: dot.maxX, y: dot.maxY))
                    tail.addLine(to: CGPoint(x: dot.minX - 1.5, y: dot.maxY + 5))
                    tail.addLine(to: CGPoint(x: dot.minX + 1, y: dot.maxY))
                    tail.closeSubpath()
                    context.fill(tail, with: .color(Self.ink))
                }
            }

            let annunciators: [(String, Bool, CGFloat)] = [
                ("f", lcd.f, 0.30), ("g", lcd.g, 0.38), ("C", lcd.carry, 0.62),
                ("G", lcd.outOfRange, 0.72), ("PRGM", false, 0.88),
            ]
            for (label, on, position) in annunciators where on {
                let text = Text(label).font(.system(size: size.height * 0.15, weight: .semibold)).foregroundStyle(Self.ink)
                context.draw(text, at: CGPoint(x: size.width * position, y: size.height * 0.86))
            }
        }
        .background(Self.glass)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).stroke(.black.opacity(0.35), lineWidth: 1))
    }

    private func segmentPath(_ name: Character, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) -> Path {
        let t = w * 0.2
        let gap: CGFloat = 0.8
        let mid = y + h / 2
        let bottom = y + h

        func horizontal(_ yc: CGFloat) -> [CGPoint] {
            let x0 = x + gap, x1 = x + w - gap
            return [
                CGPoint(x: x0, y: yc), CGPoint(x: x0 + t / 2, y: yc - t / 2), CGPoint(x: x1 - t / 2, y: yc - t / 2),
                CGPoint(x: x1, y: yc), CGPoint(x: x1 - t / 2, y: yc + t / 2), CGPoint(x: x0 + t / 2, y: yc + t / 2),
            ]
        }
        func vertical(_ xc: CGFloat, _ from: CGFloat, _ to: CGFloat) -> [CGPoint] {
            let y0 = from + gap, y1 = to - gap
            return [
                CGPoint(x: xc, y: y0), CGPoint(x: xc + t / 2, y: y0 + t / 2), CGPoint(x: xc + t / 2, y: y1 - t / 2),
                CGPoint(x: xc, y: y1), CGPoint(x: xc - t / 2, y: y1 - t / 2), CGPoint(x: xc - t / 2, y: y0 + t / 2),
            ]
        }

        let points: [CGPoint]
        switch name {
        case "a": points = horizontal(y)
        case "g": points = horizontal(mid)
        case "d": points = horizontal(bottom)
        case "f": points = vertical(x, y, mid)
        case "b": points = vertical(x + w, y, mid)
        case "e": points = vertical(x, mid, bottom)
        default: points = vertical(x + w, mid, bottom)
        }

        // Lean the digits to the right like the real display.
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.x + (bottom - $0.y) * 0.1, y: $0.y) })
        path.closeSubpath()
        return path
    }
}
