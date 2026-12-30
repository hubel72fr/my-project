import SwiftUI

extension Color {
    static func ink(_ day: UInt32, _ night: UInt32) -> Color {
        Color(uiColor: UIColor { style in
            let rgb = style.userInterfaceStyle == .dark ? night : day
            return UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }
    static let parchment = ink(0xF8F5ED, 0x121D19)
    static let pine = ink(0x17493C, 0xB3D9BC)
    static let clay = ink(0xA4482D, 0xF49D77)
    static let panel = ink(0xFFFEFA, 0x20312B)
}

extension View {
    func paper() -> some View {
        scrollContentBackground(.hidden).background(Color.parchment.ignoresSafeArea())
    }
    func editorial(_ size: Font.TextStyle = .title) -> some View {
        font(.system(size, design: .serif, weight: .medium))
    }
    func captionStyle() -> some View {
        font(.caption.weight(.semibold)).tracking(1.3).textCase(.uppercase).foregroundStyle(Color.clay)
    }
}

struct Primary: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(Color.parchment)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Color.pine, in: Capsule())
            .opacity(configuration.isPressed ? 0.78 : 1)
    }
}

struct Metric: View {
    let title: String
    let value: String
    init(_ title: String, _ value: String) { self.title = title; self.value = value }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.medium)).monospacedDigit()
        }.accessibilityElement(children: .combine)
    }
}

struct Plan: View {
    let recipe: Recipe
    var body: some View {
        ForEach(recipe.steps) { action in
            HStack {
                Text(clock(action.time)).monospacedDigit().foregroundStyle(Color.clay)
                Spacer()
                Text(action.weight.map { "Jusqu’à \($0) g" } ?? "Tourbillon")
            }.accessibilityElement(children: .combine)
        }
    }
}
