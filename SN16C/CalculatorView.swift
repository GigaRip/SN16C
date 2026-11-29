import SwiftUI

private enum Metrics {
    static let keyWidth: CGFloat = 58
    static let keyHeight: CGFloat = 46
    static let legendHeight: CGFloat = 26
    static let pitchX: CGFloat = 74
    static let pitchY: CGFloat = 84

    static let keyboardWidth = pitchX * 9 + keyWidth
    static let keyboardHeight = pitchY * 3 + legendHeight + keyHeight
}

private enum Palette {
    static let body = Color(red: 0.11, green: 0.11, blue: 0.12)
    static let panel = Color(red: 0.07, green: 0.07, blue: 0.08)
    static let gold = Color(red: 0.87, green: 0.60, blue: 0.20)
    static let blue = Color(red: 0.33, green: 0.68, blue: 0.88)
    static let trim = Color(red: 0.72, green: 0.73, blue: 0.74)
    static let bezel = LinearGradient(
        colors: [Color(white: 0.80), Color(white: 0.62), Color(white: 0.72)],
        startPoint: .top, endPoint: .bottom)
}

struct CalculatorView: View {
    let model: CalculatorModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            bezel
            keyboard
            nameplate
        }
        .padding(14)
        .background(Palette.body)
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onKeyPress(phases: .down) { press in
            guard let key = Self.key(for: press) else { return .ignored }
            model.press(key)
            return .handled
        }
        .onAppear { focused = true }
    }

    private var bezel: some View {
        HStack(spacing: 0) {
            Spacer().frame(width: 96)
            LCDView(lcd: model.calculator.lcd)
                .frame(width: 400, height: 72)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(white: 0.86)))
            Spacer()
            Badge()
                .padding(.trailing, 28)
        }
        .padding(.vertical, 22)
        .frame(maxWidth: .infinity)
        .background(Palette.bezel)
    }

    private var keyboard: some View {
        ZStack(alignment: .topLeading) {
            ForEach(KeyLayout.groups) { group in
                GroupBracket(title: group.title)
                    .frame(
                        width: Metrics.pitchX * CGFloat(group.lastCol - group.firstCol) + Metrics.keyWidth,
                        height: 12)
                    .offset(
                        x: Metrics.pitchX * CGFloat(group.firstCol),
                        y: Metrics.pitchY * CGFloat(group.row) + (group.hasLabelsBelow ? 0 : 10))
            }
            ForEach(KeyLayout.keys) { spec in
                KeyCell(spec: spec) { model.press(spec.key) }
                    .offset(x: Metrics.pitchX * CGFloat(spec.col), y: Metrics.pitchY * CGFloat(spec.row))
            }
        }
        .frame(width: Metrics.keyboardWidth, height: Metrics.keyboardHeight, alignment: .topLeading)
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 18)
        .background(Palette.panel)
        .overlay(Rectangle().stroke(Palette.trim, lineWidth: 1.5).padding(5))
    }

    private var nameplate: some View {
        HStack {
            Text("S N · 1 6 C")
                .font(.system(size: 11, weight: .semibold))
                .kerning(4)
                .foregroundStyle(Palette.trim)
            Rectangle().fill(Palette.trim).frame(height: 5)
        }
        .padding(.horizontal, 6)
        .padding(.top, 6)
    }

    /// Mac keyboard shortcuts for the unshifted keys.
    private static func key(for press: KeyPress) -> Key? {
        switch press.key {
        case .return: return .enter
        case .delete: return .bsp
        default: break
        }
        switch press.characters.lowercased() {
        case "0": return .d0
        case "1": return .d1
        case "2": return .d2
        case "3": return .d3
        case "4": return .d4
        case "5": return .d5
        case "6": return .d6
        case "7": return .d7
        case "8": return .d8
        case "9": return .d9
        case "a": return .a
        case "b": return .b
        case "c": return .c
        case "d": return .d
        case "e": return .e
        case "f": return .f
        case "+": return .add
        case "-": return .subtract
        case "*": return .multiply
        case "/": return .divide
        case ".": return .dot
        default: return nil
        }
    }
}

/// Corner badge: an "sn" roundel over the model number.
private struct Badge: View {
    private let silver = Color(white: 0.84)

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                RoundedRectangle(cornerRadius: 6).stroke(silver, lineWidth: 1.5)
                Circle().stroke(silver, lineWidth: 1.5).padding(2.5)
                Text("sn")
                    .font(.system(size: 17, weight: .heavy))
                    .italic()
                    .foregroundStyle(silver)
                    .offset(y: -1)
            }
            .frame(width: 46, height: 32)
            Text("16C")
                .font(.system(size: 15, weight: .heavy))
                .foregroundStyle(silver)
                .frame(width: 46, height: 19)
                .overlay(RoundedRectangle(cornerRadius: 2).stroke(silver, lineWidth: 1.5))
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 3).fill(Palette.panel))
    }
}

/// A key with its gold f-legend above it.
private struct KeyCell: View {
    let spec: KeySpec
    let action: () -> Void

    private var isEnter: Bool { spec.key == .enter }

    var body: some View {
        VStack(spacing: 0) {
            Text(spec.fLabel ?? " ")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Palette.gold)
                .fixedSize()
                .frame(width: Metrics.keyWidth, height: Metrics.legendHeight, alignment: .bottom)
                .padding(.bottom, 2)
                .frame(height: Metrics.legendHeight)
            Button(action: action) { face }
                .buttonStyle(KeyButtonStyle(fill: fill))
                .frame(
                    width: Metrics.keyWidth,
                    height: isEnter ? Metrics.keyHeight + Metrics.pitchY : Metrics.keyHeight)
        }
    }

    private var fill: Color {
        switch spec.key {
        case .shiftF: Palette.gold
        case .shiftG: Palette.blue
        default: Color(white: 0.17)
        }
    }

    private var face: some View {
        VStack(spacing: 0) {
            Group {
                if isEnter {
                    VStack(spacing: -1) {
                        ForEach(Array(spec.label.enumerated()), id: \.offset) { _, letter in
                            Text(String(letter))
                        }
                    }
                    .font(.system(size: 14, weight: .bold))
                } else {
                    Text(spec.label)
                        .font(.system(size: spec.label.count > 2 ? 14 : 19, weight: .bold))
                }
            }
            .foregroundStyle(spec.key == .shiftF || spec.key == .shiftG ? .black : .white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let gLabel = spec.gLabel {
                Text(gLabel)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Palette.blue)
                    .frame(maxWidth: .infinity)
                    .frame(height: 14)
                    .background(Color.black.opacity(0.35))
            }
        }
    }
}

private struct KeyButtonStyle: ButtonStyle {
    let fill: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                LinearGradient(
                    colors: [fill.opacity(0.95), fill.opacity(0.75)],
                    startPoint: .top, endPoint: .bottom))
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color(white: 0.32), lineWidth: 1))
            .shadow(color: .black.opacity(0.7), radius: 1, y: configuration.isPressed ? 0 : 2)
            .offset(y: configuration.isPressed ? 1.5 : 0)
            .brightness(configuration.isPressed ? -0.08 : 0)
            .contentShape(Rectangle())
    }
}

private struct GroupBracket: View {
    let title: String

    var body: some View {
        ZStack {
            BracketShape()
                .stroke(Palette.gold, lineWidth: 1)
                .padding(.top, 5)
            Text(title)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Palette.gold)
                .padding(.horizontal, 4)
                .background(Palette.panel)
        }
    }
}

private struct BracketShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return path
    }
}
