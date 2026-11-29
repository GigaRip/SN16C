import SwiftUI

enum Metrics {
    static let keyWidth: CGFloat = 56
    static let keyHeight: CGFloat = 54
    static let legendHeight: CGFloat = 26
    static let pitchX: CGFloat = 74
    static let pitchY: CGFloat = 88

    static let keyboardWidth = pitchX * 9 + keyWidth
    static let keyboardHeight = pitchY * 3 + legendHeight + keyHeight
}

enum Palette {
    static let body = Color(red: 0.11, green: 0.11, blue: 0.12)
    static let panel = Color(red: 0.115, green: 0.115, blue: 0.12)
    static let gold = Color(red: 0.91, green: 0.66, blue: 0.22)
    static let blue = Color(red: 0.22, green: 0.62, blue: 0.90)
    static let legend = Color(white: 0.91)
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
                .frame(width: 400)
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
                        height: 11)
                    .offset(
                        x: Metrics.pitchX * CGFloat(group.firstCol),
                        y: Metrics.pitchY * CGFloat(group.row) + (group.hasLabelsBelow ? -3 : 8))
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
