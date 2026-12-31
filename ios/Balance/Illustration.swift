import SwiftUI

enum SceneArt {
    case hero, heat, weigh, adjust, grind, fold, insert, rinse, empty, fill, level, place, tare
    case bloom, pour, swirl, soak, drain
}

struct Illustration: View {
    let scene: SceneArt
    var anchor = Date(timeIntervalSinceReferenceDate: 0)
    var frozen: Date?
    var animateHero = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var lifecycle

    var body: some View {
        TimelineView(.animation(minimumInterval: scene == .hero ? 1 / 24 : 1 / 30,
                                paused: lifecycle != .active || reduced || frozen != nil || (scene == .hero && !animateHero))) { time in
            Canvas { context, size in
                let scale = min(size.width / 320, size.height / 220)
                context.translateBy(x: size.width / 2, y: size.height / 2)
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: -160, y: -110)
                let seconds = (frozen ?? time.date).timeIntervalSince(anchor)
                let phase = (reduced || (scene == .hero && !animateHero)) ? 0.38 : seconds.truncatingRemainder(dividingBy: 3.6) / 3.6
                var drawing = Plate(g: context, t: CGFloat(phase))
                drawing.draw(scene)
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

// A 320 × 220 drawing board. All movements use equipment-local coordinates.
private struct Plate {
    var g: GraphicsContext
    let t: CGFloat
    let ink = Color.pine, paper = Color.panel, accent = Color.clay
    let bean = Color(red: 0.36, green: 0.19, blue: 0.12)
    let water = Color.ink(0x418592, 0x8DCED3)
    var angle: CGFloat { t * 2 * .pi }
    var ease: CGFloat { min(1, max(0, (0.5 - cos(angle) / 2) * 1.5)) }

    func line(_ points: [CGPoint], _ color: Color = .pine, _ width: CGFloat = 2,
              fill: Color? = nil, dash: [CGFloat] = []) {
        var p = Path()
        p.addLines(points)
        if let fill {
            p.closeSubpath()
            g.fill(p, with: .color(fill))
        }
        g.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
    }

    func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: Color, edge: Color = .pine, width: CGFloat = 2) {
        let p = Path(ellipseIn: CGRect(x: x-w/2, y: y-h/2, width: w, height: h))
        g.fill(p, with: .color(fill))
        g.stroke(p, with: .color(edge), lineWidth: width)
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ fill: Color, radius: CGFloat = 5) {
        let path = Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius)
        g.fill(path, with: .color(fill))
        g.stroke(path, with: .color(ink), lineWidth: 2)
    }

    func label(_ value: String, at x: CGFloat, _ y: CGFloat) {
        g.draw(Text(value).font(.system(size: 13, weight: .semibold, design: .monospaced)).foregroundColor(.parchment),
               at: CGPoint(x: x, y: y))
    }

    func cone(_ height: CGFloat = 0, slope: CGFloat = 0) {
        oval(231, 74, 44, 43, .clear, width: 6)
        oval(160, 112, 93, 10, paper)
        line([P(86,45), P(234,45), P(178,109), P(142,109)], fill: paper)
        for i in -3...3 {
            let k = CGFloat(i)
            var rib = Path()
            rib.move(to: P(160 + k*19, 51))
            rib.addQuadCurve(to: P(159 + k*5, 107), control: P(178 + k*12, 80))
            g.stroke(rib, with: .color(ink.opacity(0.65)), lineWidth: 1.5)
        }
        oval(160, 45, 148, 23, paper)
        if height > 0 {
            var rotated = self
            rotated.g.translateBy(x: 160, y: 48)
            rotated.g.rotate(by: .degrees(Double(slope)))
            rotated.oval(0, 0, 106 * height, 12, bean, edge: bean)
        }
    }

    func server(_ amount: CGFloat) {
        oval(215, 151, 42, 42, .clear, width: 6)
        line([P(123,115), P(192,115), P(208,177), P(198,185), P(122,185), P(112,177), P(132,125)],
             fill: paper)
        if amount > 0 {
            let y = 179 - amount * 44
            let color = amount > 0.8 ? water : bean
            line([P(118+amount*12,y), P(202-amount*12,y), P(202,177), P(197,181), P(123,181), P(118,177)],
                 color, 1, fill: color.opacity(0.85))
        }
        for y in stride(from: 139, to: 174, by: 9) {
            line([P(135,CGFloat(y)), P(145,CGFloat(y))], ink, 1.2)
        }
    }

    func scale(_ tare: Bool = false) {
        box(66,186,188,28,ink)
        label(tare ? "0.0 g" : "—.—", at: 160, 200)
        oval(231,200,11,11,paper)
    }

    func spout(_ x: CGFloat, _ y: CGFloat) {
        var p = Path()
        p.move(to: P(x+92, y-28))
        p.addCurve(to: P(x, y), control1: P(x+39,y-31), control2: P(x+55,y-77))
        for (c,w) in [(ink, CGFloat(15)), (paper, CGFloat(11))] {
            g.stroke(p, with: .color(c), lineWidth: w)
        }
        oval(x,y,13,7,ink)
    }

    func bed(_ scene: SceneArt) {
        let move = scene == .swirl
        if move {
            var guide = Path()
            guide.addArc(center: P(160,110), radius: 99, startAngle: .degrees(12), endAngle: .degrees(320), clockwise: false)
            g.stroke(guide, with: .color(accent), style: StrokeStyle(lineWidth: 2, dash: [5,5]))
            line([P(222,47),P(237,46),P(234,31)],accent)
        }
        var b = self
        if move { b.g.translateBy(x: 9*cos(angle*2), y: 9*sin(angle*2)) }
        b.box(225,95,52,30,paper)
        b.oval(160,110,171,171,paper)
        b.oval(160,110,152,152,paper,edge: ink.opacity(0.4))
        let rinsing = scene == .rinse
        let radius: CGFloat = rinsing ? 68 : 59
        if !rinsing {
            b.oval(160,110,132,132,bean,edge: bean)
            for n in 1...96 {
                let k = CGFloat(n)
                let r = sqrt(k) * 6.3
                let x = 160 + r*cos(k*2.4), y = 110 + r*sin(k*2.4)
                let bubble = scene == .bloom || scene == .soak
                let d: CGFloat = bubble ? 3 + 2.8*sin(angle*2+k) : 2
                b.oval(x,y,d,d,.white.opacity(0.17),edge:.clear)
            }
        }
        if scene == .soak || move {
            b.oval(160,110,100 + 11*sin(angle),98,.clear,edge:.white.opacity(0.45))
            return
        }
        let limit = rinsing ? radius * (1 - 0.9*t*t*t) : radius * sin(.pi*t)
        let a = angle * (rinsing ? 1 : 3)
        let x: CGFloat = 160 + limit*cos(a)
        let y: CGFloat = 110 + limit*sin(a)
        var trail: [CGPoint] = []
        for n in 0...90 {
            let u = CGFloat(n)/90
            let r = rinsing ? radius * (1 - 0.9*t*t*t*u*u*u) : radius * sin(.pi*t*u)
            trail.append(P(160+r*cos(a*u),110+r*sin(a*u)))
        }
        b.line(trail,rinsing ? water : .white.opacity(0.65),1.6,dash:[3,4])
        b.oval(x,y,16,16,water.opacity(0.5),edge: water)
        b.line([P(x+18,y-27), P(x,y)], water, 4)
        b.spout(x+18,y-27)
    }

    mutating func draw(_ scene: SceneArt) {
        if [.bloom, .pour, .swirl, .soak, .rinse].contains(scene) { bed(scene); return }
        oval(160,190,224,13,ink.opacity(0.08),edge:.clear)
        switch scene {
        case .hero, .drain, .place, .tare:
            if scene == .place || scene == .tare { scale(scene == .tare && ease > 0.6) }
            if scene == .place { g.translateBy(x: 0, y: -29*(1-ease)) }
            server(scene == .hero ? 0.63 : scene == .drain ? 0.4 + t*0.28 : 0)
            cone(1)
            if scene == .tare {
                oval(231,200,14+ease*22,14+ease*22,.clear,edge:accent,width:3)
                line([P(250,163), P(232,193)],accent,5)
            }
            if scene == .hero || scene == .drain {
                for i in 0...1 {
                    let u = (t*3 + CGFloat(i)*0.5).truncatingRemainder(dividingBy: 1)
                    oval(160,119 + u*u*32,5,8,bean,edge:bean)
                }
                if scene == .hero {
                    for i in 0...2 {
                        let x = 55 + CGFloat(i)*14
                        oval(x,182 - CGFloat(i%2)*10,13,9,bean,edge:bean)
                        line([P(x-4,181-CGFloat(i%2)*10),P(x+4,183-CGFloat(i%2)*10)],paper,1)
                    }
                }
            }
        case .heat:
            oval(218,132,65,84,.clear,width:8)
            var neck = Path()
            neck.move(to:P(110,166))
            neck.addCurve(to:P(35,78), control1:P(55,181), control2:P(85,65))
            g.stroke(neck,with:.color(ink),lineWidth:10)
            line([P(124,87),P(195,87),P(222,184),P(97,184)],fill:paper)
            box(117,78,85,11,ink)
            box(152,68,16,10,accent)
            for i in 0..<3 {
                let x = CGFloat(i)*25 + 135
                let y = 66 - t*24
                var steam = Path()
                steam.move(to:P(x,y))
                steam.addCurve(to:P(x,y-34),control1:P(x+14*sin(angle),y-13),control2:P(x-13,y-21))
                g.stroke(steam,with:.color(ink.opacity(1-Double(t))),lineWidth:3)
            }
            line([P(160,164),P(160,154-44*ease)],accent,5)
            oval(160,163,13,13,accent,edge:accent)
        case .weigh, .fill:
            if scene == .weigh {
                scale()
                line([P(90,144),P(230,144),P(205,184),P(115,184)],fill:paper)
            } else { g.translateBy(x:0,y:78); cone(t) }
            let end: CGFloat = scene == .weigh ? 144 : 45
            let top = end - 92
            var cup = self
            cup.g.translateBy(x:201,y:top)
            cup.g.rotate(by:.degrees(-45 - 50*Double(ease)))
            cup.box(-28,-26,61,65,ink)
            for i in 0..<18 {
                let f = (t*3+CGFloat(i)*0.11).truncatingRemainder(dividingBy:1)
                let d: CGFloat = scene == .weigh ? 9 : 3
                oval(166+CGFloat(i%5)*6-12,top+22+f*f*69,d,d*0.8,bean,edge:bean)
            }
        case .adjust, .grind:
            box(125,68,70,122,paper,radius:12)
            box(125,80,70,58,ink)
            box(122,54,76,23,accent)
            for i in 0..<9 {
                let offset = scene == .adjust ? (t*32).truncatingRemainder(dividingBy:8) : 0
                let x = 124+CGFloat(i)*8+offset
                line([P(x,56),P(x,64)],paper,1.5)
            }
            line([P(160,78),P(160,86)],paper,3)
            let x = scene == .grind ? 160 + 88*cos(angle*2) : 248
            let y = scene == .grind ? 30 + 15*sin(angle*2) : 30
            line([P(160,53),P(160,28),P(x,y)],ink,6)
            oval(x,y,26,30,bean)
            if scene == .adjust { line([P(106,59),P(84,59),P(92,51)],accent,3) }
        case .fold:
            line([P(65,55),P(160,190),P(255,55),P(212,39),P(160,34),P(108,39)],fill:paper)
            line([P(75,54),P(160,190)],ink,1.4,dash:[4,4])
            line([P(75,54),P(62+ease*26,54),P(160,190)],accent,1,fill:accent.opacity(0.5))
            line([P(41,97),P(119,87),P(109,79)],accent,3)
        case .insert:
            var base = self
            base.g.translateBy(x:0,y:77)
            base.cone()
            let y = 22+ease*96
            line([P(97,y),P(160,y+61*(1-ease)),P(223,y)],fill:paper)
            oval(160,y,126,17,paper)
        case .empty:
            g.translateBy(x:120,y:94)
            g.rotate(by:.degrees(-108*Double(ease)))
            g.translateBy(x:-123,y:-115)
            server(ease < 0.85 ? 0.9 : 0)
            if ease > 0.75 {
                g.translateBy(x:123,y:115)
                g.rotate(by:.degrees(108*Double(ease)))
                line([P(0,0),P(-9,20),P(-9,102)],water,5)
            }
        case .level:
            g.translateBy(x:12*sin(angle*4),y:43)
            cone(1,slope:7*(1-t))
        default: break
        }
    }

    private func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x:x,y:y) }
}


struct PourDrawing: View {
    let pour: Pour
    let origin: Date
    let paused: Date?
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var lifecycle

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: lifecycle != .active || reduced || paused != nil)) { tick in
            Canvas { context, size in
                let seconds = (paused ?? tick.date).timeIntervalSince(origin) - Double(pour.start)
                let progress = reduced ? 0.62 : min(1, max(0, seconds / Double(pour.seconds)))
                let scale = min(size.width / 320, size.height / 144)
                context.translateBy(x: size.width / 2, y: size.height / 2)
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: -160, y: -72)
                draw(&context, progress: progress)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(pour.route.rawValue), bec à environ \(pour.height) centimètres")
    }

    private static func point(_ t: Double, route: PourRoute) -> CGPoint {
        let angle = t * 8 * Double.pi
        let radius: Double
        switch route {
        case .spiral: radius = 44 * (1 - abs(2 * t - 1))
        case .circles: radius = 19
        case .center: radius = 0
        }
        return CGPoint(x: 77 + cos(angle) * radius, y: 72 + sin(angle) * radius)
    }

    private static func disk(_ x: Double, _ y: Double, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    // Geometry is immutable in the drawing’s coordinate space. Reuse it across
    // animation frames, independently from the clock and current recipe.
    private static let routes = Dictionary(uniqueKeysWithValues: PourRoute.allCases.map { route in
        let points = (0...120).map { point(Double($0) / 120, route: route) }
        var path = Path()
        path.addLines(points)
        return (route, (points, path))
    })

    private static let grounds: Path = {
        var path = Path()
        for i in 1...105 {
            let r = sqrt(Double(i) / 106) * 52
            let a = Double(i) * 2.4
            path.addPath(disk(77 + r * cos(a), 72 + r * sin(a), 1.1))
        }
        return path
    }()

    private func draw(_ g: inout GraphicsContext, progress: Double) {
        guard let (points, route) = Self.routes[pour.route] else { return }
        let water = Color.ink(0x26728B, 0x85D6ED)
        g.fill(Self.disk(77, 72, 65), with: .color(.clay.opacity(0.13)))
        g.stroke(Self.disk(77, 72, 61), with: .color(.clay), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
        g.fill(Self.disk(77, 72, 54), with: .color(.clay.opacity(0.32)))
        g.fill(Self.grounds, with: .color(.white.opacity(0.38)))
        if pour.bloom {
            var layer = g
            layer.clip(to: Self.disk(77, 72, 54))
            let wetColor = Color.ink(0x70412C, 0x975C40)
            let current = Self.point(progress, route: pour.route)
            if pour.route == .center {
                layer.fill(Self.disk(77, 72, 5 + progress * 44), with: .color(wetColor))
            } else {
                var wet = Path()
                wet.addLines(Array(points.prefix(1 + Int(progress * 120))))
                wet.addLine(to: current)
                layer.stroke(wet, with: .color(wetColor), style: StrokeStyle(lineWidth: 16 + 24 * progress, lineCap: .round))
            }
        }
        g.stroke(route, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 1.6, dash: [3, 3]))
        let p = Self.point(progress, route: pour.route)
        g.fill(Self.disk(p.x, p.y, 7), with: .color(.white))
        g.fill(Self.disk(p.x, p.y, 5), with: .color(water))

        let y = 93 - min(72, Double(pour.height) * 6)
        var cone = Path()
        cone.addLines([CGPoint(x: 173, y: 78), CGPoint(x: 227, y: 135), CGPoint(x: 255, y: 135), CGPoint(x: 309, y: 78)])
        g.stroke(cone, with: .color(.pine), lineWidth: 2)
        var coffee = Path()
        coffee.addLines([CGPoint(x: 190, y: 96), CGPoint(x: 228, y: 134), CGPoint(x: 254, y: 134), CGPoint(x: 292, y: 96)])
        g.fill(coffee, with: .color(.clay.opacity(0.4)))
        var spout = Path()
        spout.move(to: CGPoint(x: 311, y: y - 15))
        spout.addCurve(to: CGPoint(x: 241, y: y), control1: CGPoint(x: 281, y: y + 22), control2: CGPoint(x: 266, y: y - 18))
        g.stroke(spout, with: .color(.pine), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        g.stroke(spout, with: .color(.panel), lineWidth: 5)
        var jet = Path()
        jet.move(to: CGPoint(x: 241, y: y + 3))
        jet.addLine(to: CGPoint(x: 241, y: 96))
        g.stroke(jet, with: .color(water), lineWidth: min(8, 2 + pour.rate * 0.55))
        g.stroke(jet, with: .color(.white.opacity(0.75)), style: StrokeStyle(lineWidth: 1.5, dash: [4, 8], dashPhase: -progress * Double(pour.seconds) * min(180, 16 * pour.rate)))
        var ruler = Path()
        ruler.addLines([CGPoint(x: 213, y: y), CGPoint(x: 205, y: y), CGPoint(x: 205, y: 96), CGPoint(x: 213, y: 96)])
        g.stroke(ruler, with: .color(.pine), lineWidth: 1.5)
        g.draw(Text("≈ \(pour.height) cm").font(.caption.bold()).foregroundColor(.pine), at: CGPoint(x: 192, y: y - 10))
    }
}
