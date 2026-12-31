import Foundation

func clock(_ seconds: Int) -> String {
    String(format: "%02d:%02d", max(0, seconds) / 60, max(0, seconds) % 60)
}

struct Action: Codable, Hashable, Identifiable {
    var id = UUID()
    var time: Int
    var seconds: Int?
    var height: Int?
    var route: PourRoute?
    var weight: Int?  // Cumulative target, nil for a swirl
}

struct Recipe: Codable, Hashable, Identifiable {
    var id = UUID()
    var gentlePour: Bool?
    var brewer: String?
    var kettle: String?
    var name = "Ma recette"
    var dose = 15
    var temperature = 96
    var clicks = 95
    var grinderName: String?
    var grindSetting: String?
    var grindLabel: String { grindSetting ?? "\(clicks) clics" }

    mutating func adapt(to grinder: Equipment) {
        if grinder.mode == .k6 {
            grindSetting = nil
        } else if grinderName != grinder.name || grindSetting == nil || grinder.mode == .ground {
            grindSetting = grinder.defaultSetting
        }
        grinderName = grinder.name
    }
    var finish = 180
    var latest = 180
    var steps = [Action(time: 0, weight: 50), Action(time: 45, weight: 250)]

    var water: Int { steps.compactMap(\.weight).last ?? 0 }
    var duration: String { clock(finish) + (latest > finish ? " – " + clock(latest) : "") }
    var ratio: String { "1 : " + (Double(water) / Double(max(1, dose))).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "fr_FR"))) }
    var turns: String {
        let turns = clicks / 60
        let extra = clicks % 60
        let suffix = extra == 1 ? "clic" : "clics"
        guard turns > 0 else { return "\(extra) \(suffix)" }
        let whole = turns == 1 ? "1 tour" : "\(turns) tours"
        return extra == 0 ? whole : "\(whole) + \(extra) \(suffix)"
    }
    var valid: Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              (5...40).contains(dose), (60...100).contains(temperature), (1...240).contains(clicks),
              steps.first?.time == 0, steps.first?.weight != nil,
              finish <= latest, latest <= 1200, (25...1000).contains(water) else { return false }
        var previous = -1, total = 0
        for (index, step) in steps.enumerated() {
            if let height = step.height, !(1...20).contains(height) { return false }
            if let seconds = step.seconds {
                let limit = index + 1 < steps.count ? steps[index + 1].time : finish
                guard seconds > 0, seconds <= 1200, step.time >= 0, step.time < finish,
                      step.time + seconds <= limit else { return false }
            }
            guard step.time > previous, step.time < finish else { return false }
            previous = step.time
            if let grams = step.weight {
                guard grams > total, grams <= 1000 else { return false }
                total = grams
            }
        }
        return Set(steps.map(\.id)).count == steps.count
    }

    // Always scale from the selected original to avoid accumulated rounding.
    func scaled(to amount: Int) -> Recipe {
        var result = self
        result.dose = amount
        // Out-of-range drafts must stay invalid without trapping during conversion.
        guard (5...40).contains(amount), (5...40).contains(dose) else {
            result.steps = []
            return result
        }
        result.steps = steps.map { step in
            var adjusted = step
            if let weight = step.weight {
                guard (1...1000).contains(weight) else { return step }
                adjusted.weight = Int((Double(weight * amount) / Double(dose)).rounded())
            }
            return adjusted
        }
        return result
    }

    static let originals: [Recipe] = [
        Recipe(name: "Style Hoffmann", steps: [
            Action(time: 0, seconds: 10, route: .circles, weight: 50),
            Action(time: 10, seconds: 5),
            Action(time: 45, seconds: 15, route: .circles, weight: 100),
            Action(time: 70, seconds: 10, route: .circles, weight: 150),
            Action(time: 90, seconds: 10, route: .circles, weight: 200),
            Action(time: 110, seconds: 10, route: .circles, weight: 250),
            Action(time: 120)
        ]),
        Recipe(name: "Tanat", dose: 12, temperature: 92, finish: 135, latest: 150,
               steps: [Action(time: 0, weight: 50), Action(time: 30, weight: 100),
                       Action(time: 60, weight: 150), Action(time: 90, weight: 200)]),
        Recipe(name: "Café indien", temperature: 93, steps: [
            Action(time: 0, weight: 40), Action(time: 40, weight: 150), Action(time: 80, weight: 250)
        ])
    ]
}

struct Session: Codable, Identifiable, Equatable {
    var id = UUID()
    var recipe: Recipe
    var bagID: UUID?
    var origin = Date()
    var pause: Date?

    func elapsed(_ now: Date) -> Int {
        Int(min(86400 * 365, max(0, (pause ?? now).timeIntervalSince(origin))))
    }

    mutating func toggle(_ now: Date) {
        if let pause {
            origin = origin.addingTimeInterval(now.timeIntervalSince(pause))
            self.pause = nil
        } else { pause = now }
    }

    mutating func correct(_ seconds: Int, at now: Date) {
        origin = origin.addingTimeInterval(-Double(max(-elapsed(now), seconds)))
    }
}

struct Phase {
    enum Motion: Equatable { case bloom, pour, swirl, soak, drain }
    let pour: Pour?
    let motion: Motion
    let stage: String
    let instruction: String
    let target: Int
    let delta: Int
    let next: String
    let remaining: Int
    let start: Int
    let boundary: Int
    let gestureEnd: Int
    var isPouring: Bool { motion == .bloom || motion == .pour }
    let nextLabel: String

    init(_ r: Recipe, _ second: Int) {
        let index = r.steps.lastIndex { $0.time <= second } ?? 0
        let current = r.steps[index]
        let pourCount = r.steps.prefix(index + 1).count { $0.weight != nil }
        let upcoming = r.steps.dropFirst(index + 1).first
        let plan = r.pour(at: index)
        let total = plan?.total ?? r.steps.prefix(index).last { $0.weight != nil }?.weight ?? 0
        let extra = plan?.amount ?? 0
        target = total
        start = current.time
        pour = plan
        let stop = plan?.end ?? min(current.time + (current.seconds ?? 3), upcoming?.time ?? r.finish)
        gestureEnd = stop
        delta = second < stop ? extra : 0
        let end = second < r.finish ? r.finish : r.latest
        boundary = second < stop ? stop : (upcoming?.time ?? end)
        remaining = max(0, boundary - second)
        let totalPours = r.steps.count { $0.weight != nil }
        let count = "\(pourCount) / \(totalPours)"
        if second < stop {
            if current.weight == nil {
                motion = .swirl
                stage = r.swirlTitle(at: current.time)
                instruction = "Fais un petit cercle avec le porte-filtre"
            } else {
                motion = pourCount == 1 ? .bloom : .pour
                stage = (pourCount == 1 ? "Pré-infusion" : "Versement") + " · \(count)"
                instruction = "Verse \(extra) g" + (pourCount > 1 ? " de plus" : "")
            }
        } else {
            motion = upcoming == nil ? .drain : .soak
            stage = second >= r.finish ? "Fin prévue" : (upcoming == nil ? "Égouttage" : "Attente · \(count)")
            instruction = upcoming == nil ? "Laisse égoutter" : "Laisse infuser"
        }
        if let upcoming, boundary == upcoming.time {
            next = upcoming.weight.map { "Verse \($0 - total) g de plus" } ?? r.swirlTitle(at: upcoming.time)
            nextLabel = upcoming.weight == nil ? "Rotation douce" : next
        } else if boundary == stop && second < stop {
            next = current.weight == nil ? "Fin du geste" : "Arrête de verser"
            nextLabel = upcoming == nil ? "Égouttage" : "Attente"
        } else {
            next = remaining > 0 ? "Fin prévue" : "Termine dès la dernière goutte"
            nextLabel = next
        }
    }
}


enum PourRoute: String, Codable, CaseIterable {
    case spiral = "Spirale aller-retour"
    case circles = "Petits cercles"
    case center = "Centre fixe"
}

struct Pour {
    let start: Int
    let seconds: Int
    let amount: Int
    let total: Int
    let height: Int
    let route: PourRoute
    let bloom: Bool
    let nextStart: Int?
    var end: Int { start + seconds }
    var wait: Int? { nextStart.map { $0 - end } }
    var rate: Double { Double(amount) / Double(seconds) }
    var flow: String {
        // Never round a small positive target to zero.
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "fr_FR"))
        return rate < 0.1 ? "< 0,1 g/s" : rate.formatted(format) + " g/s"
    }
    var agitation: String { height <= 4 || rate < 4 ? "douce" : "modérée" }
    var lesson: String {
        if bloom {
            return "Mouille les zones sèches. Le CO₂ libéré forme des bulles. Cette pré-infusion aide l’eau à pénétrer plus uniformément."
        }
        if route == .center {
            return "Un filet fixe peut creuser le centre. L’eau risque de suivre un chemin préférentiel (channeling) et de laisser certaines zones peu extraites, avec une tasse à la fois acide et sèche."
        }
        if nextStart == nil {
            return "Une forte agitation peut déplacer les particules fines et colmater le filtre. Si l’écoulement ralentit et la tasse devient asséchante, essaie un bec plus bas."
        }
        return "La hauteur et le débit changent l’impact du jet. Un filet continu réparti sur le café favorise une extraction homogène. S’il éclabousse, rapproche le bec."
    }
}

extension Recipe {
    func swirlTitle(at time: Int) -> String {
        if !steps.contains(where: { $0.time > time && $0.weight != nil }) { return "Rotation finale" }
        return steps.filter { $0.time < time && $0.weight != nil }.count == 1
            ? "Rotation de pré-infusion" : "Rotation douce"
    }

    func swirlTip(at time: Int) -> String {
        if !steps.contains(where: { $0.time > time && $0.weight != nil }) {
            return "Si le filtre est plein, attends. Sinon, égalise doucement le lit puis laisse égoutter. Une rotation trop forte peut colmater le filtre."
        }
        return "Mouille les zones sèches sans faire remonter la mouture sur les parois. Repose le porte-filtre sans refaire la tare."
    }

    mutating func configurePour(using book: Library, bagID: UUID?) {
        let roast = book.bags.first { $0.id == bagID }?.roast.lowercased() ?? ""
        kettle = book.equipment[1].name
        brewer = book.equipment[2].name
        // Conservative starting point for unfamiliar spouts or darker roasts.
        gentlePour = roast.contains("fonc") || roast.contains("sombre") || roast.contains("dark")
            || book.equipment[1].name != Equipment.defaults[1].name
    }

    func pour(at index: Int) -> Pour? {
        guard steps.indices.contains(index), let total = steps[index].weight else { return nil }
        let action = steps[index]
        let previous = steps.prefix(index).last { $0.weight != nil }?.weight ?? 0
        let limit = index + 1 < steps.count ? steps[index + 1].time : finish
        guard total > previous, previous >= 0, total <= 1000, action.time >= 0,
              limit <= 1200, limit > action.time else { return nil }
        let amount = total - previous
        let gentle = gentlePour == true
        let speed = gentle ? 4 : 5
        let duration = min(limit - action.time, max(1, action.seconds ?? ((amount + speed - 1) / speed)))
        let next = steps.dropFirst(index + 1).first { $0.weight != nil }?.time
        return Pour(start: action.time, seconds: duration, amount: amount, total: total,
                    height: action.height ?? (index == 0 || gentle ? 3 : 6),
                    route: action.route ?? (gentle && index > 0 ? .circles : .spiral),
                    bloom: index == 0, nextStart: next)
    }
}
