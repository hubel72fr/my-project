import SwiftUI

extension Font {
    static func balance(_ style: TextStyle) -> Font {
        let size: CGFloat = switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
        return .custom("ZenKakuGothicNew-Regular", size: size, relativeTo: style)
    }
}

struct Wordmark: View {
    @ScaledMetric private var size: CGFloat

    init(size: CGFloat) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: .title)
    }

    var body: some View {
        Text(verbatim: "balance")
            .font(.custom("ZenKakuGothicNew-Medium", fixedSize: size))
            .tracking(-0.03 * size)
            .lineLimit(1)
            .minimumScaleFactor(0.55)
    }
}

enum Layout {
    static let gutter: CGFloat = 20
    static let panelRadius: CGFloat = 22
    static let hitTarget: CGFloat = 44
}

extension Color {
    static func ink(_ day: UInt32, _ night: UInt32) -> Color {
        Color(uiColor: UIColor { style in
            let dark = style.userInterfaceStyle == .dark
            let rgb = dark ? night : day
            let highContrast = style.accessibilityContrast == .high
            let factor = highContrast && (day == 0x17493C || day == 0xA4482D) ? (dark ? 1.18 : 0.75) : 1.0
            func channel(_ shift: Int) -> CGFloat {
                min(1, CGFloat((rgb >> shift) & 255) * CGFloat(factor) / 255)
            }
            return UIColor(red: channel(16), green: channel(8), blue: channel(0), alpha: 1)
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
        font(.balance(size))
    }
    func captionStyle() -> some View {
        font(.balance(.caption)).tracking(1.3).textCase(.uppercase).foregroundStyle(Color.clay)
    }
}

struct Primary: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.balance(.headline)).foregroundStyle(Color.parchment)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Color.pine, in: Capsule())
            .scaleEffect(configuration.isPressed && !reduced ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(reduced ? nil : .easeOut(duration: 0.13), value: configuration.isPressed)
    }
}

struct Metric: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    let title: String
    let value: String
    init(_ title: String, _ value: String) { self.title = title; self.value = value }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.balance(.subheadline)).foregroundStyle(Color.pine)
            Text(value).font(.balance(.title3)).monospacedDigit()
                .contentTransition(reduced ? .identity : .numericText())
                .animation(reduced ? nil : .easeOut(duration: 0.16), value: value)
        }.accessibilityElement(children: .combine)
    }
}

struct Plan: View {
    let recipe: Recipe
    var body: some View {
        ForEach(Array(recipe.steps.enumerated()), id: \.element.id) { index, action in
            if let pour = recipe.pour(at: index) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(clock(pour.start)) – \(clock(pour.end)) · \(pour.seconds) s")
                        .monospacedDigit().foregroundStyle(Color.clay)
                    Text("+\(pour.amount) g → \(pour.total) g · \(pour.flow)").font(.balance(.headline))
                    Text("\(pour.route.rawValue) · ≈ \(pour.height) cm · agitation \(pour.agitation)")
                    if let wait = pour.wait {
                        Text("Avant le prochain versement · \(wait) s")
                    } else if action.id == recipe.steps.last?.id { Text("Puis laisse égoutter") }
                    if pour.rate > 10 {
                        Text("Débit élevé. Si ton bec ne le permet pas, espace les gestes ou réduis la quantité.").foregroundStyle(Color.clay)
                    }
                    DisclosureGroup("Pourquoi ce geste ?") { Text(pour.lesson).padding(.top, 4) }
                }.font(.balance(.subheadline)).frame(maxWidth: .infinity, alignment: .leading)
            } else if action.weight == nil {
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(clock(action.time)) · \(recipe.swirlTitle(at: action.time))").foregroundStyle(Color.clay)
                    Text("Pose la bouilloire. Déplace le porte-filtre en petit cercle sans verser.")
                    Text(recipe.swirlTip(at: action.time)).foregroundStyle(.secondary)
                }.font(.balance(.subheadline))
            }
        }
        Text("Débits cibles et hauteurs indicatives au-dessus de la surface. Adapte le filet au café et au bec. Évite le papier en pointillés.")
            .font(.balance(.footnote)).foregroundStyle(.secondary)
    }
}
