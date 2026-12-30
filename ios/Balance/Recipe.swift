import Foundation

func clock(_ seconds: Int) -> String {
    String(format: "%02d:%02d", max(0, seconds) / 60, max(0, seconds) % 60)
}

struct Action: Codable, Hashable, Identifiable {
    var id = UUID()
    var time: Int
    var weight: Int?  // Cumulative target, nil for a swirl
}

struct Recipe: Codable, Hashable, Identifiable {
    var id = UUID()
    var name = "Ma recette"
    var dose = 15
    var temperature = 96
    var clicks = 95
    var finish = 180
    var latest = 180
    var steps = [Action(time: 0, weight: 50), Action(time: 45, weight: 250)]

    var water: Int { steps.compactMap(\.weight).last ?? 0 }
    var duration: String { clock(finish) + (latest > finish ? " – " + clock(latest) : "") }
    var ratio: String { "1 : " + (Double(water) / Double(max(1, dose))).formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "fr_FR"))) }
    var turns: String { "\(clicks / 60) tour\(clicks >= 120 ? "s" : "") + \(clicks % 60) clics" }
    var valid: Bool {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              (5...40).contains(dose), (60...100).contains(temperature), (1...240).contains(clicks),
              steps.first?.time == 0, steps.first?.weight != nil,
              finish <= latest, latest <= 1200, (25...1000).contains(water) else { return false }
        var previous = -1, total = 0
        for step in steps {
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
        result.steps = steps.map { step in
            var adjusted = step
            adjusted.weight = step.weight.map { Int((Double($0 * amount) / Double(dose)).rounded()) }
            return adjusted
        }
        return result
    }

    static let originals: [Recipe] = [
        Recipe(name: "Style Hoffmann", steps: [
            Action(time: 0, weight: 50), Action(time: 10), Action(time: 45, weight: 100),
            Action(time: 70, weight: 150), Action(time: 90, weight: 200),
            Action(time: 110, weight: 250), Action(time: 120)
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
    let motion: Motion
    let stage: String
    let instruction: String
    let target: Int
    let delta: Int
    let next: String
    let remaining: Int
    let start: Int
    let boundary: Int

    init(_ r: Recipe, _ second: Int) {
        let index = r.steps.lastIndex { $0.time <= second } ?? 0
        let current = r.steps[index]
        let pours = r.steps.prefix(index + 1).compactMap(\.weight)
        let upcoming = r.steps.dropFirst(index + 1).first
        let total = pours.last ?? 0
        let extra = total - (pours.dropLast().last ?? 0)
        target = total
        delta = current.weight == nil ? 0 : extra
        start = current.time
        // At ~5 g/s this is a gesture guide, never a scale reading.
        let stop = min(current.time + (current.weight == nil ? 3 : (extra + 4) / 5),
                       upcoming?.time ?? r.finish)
        let end = second < r.finish ? r.finish : r.latest
        boundary = second < stop ? stop : (upcoming?.time ?? end)
        remaining = max(0, boundary - second)
        let count = "\(pours.count) / \(r.steps.compactMap(\.weight).count)"
        if second < stop {
            if current.weight == nil {
                motion = .swirl
                stage = "Tourbillon · \(count)"
                instruction = "Fais tourner le V60"
            } else {
                motion = pours.count == 1 ? .bloom : .pour
                stage = (pours.count == 1 ? "Pré-infusion" : "Versement") + " · \(count)"
                instruction = "Verse \(extra) g" + (pours.count > 1 ? " de plus" : "")
            }
        } else {
            motion = upcoming == nil ? .drain : .soak
            stage = second >= r.finish ? "Fin prévue" : (upcoming == nil ? "Égouttage" : "Attente · \(count)")
            instruction = upcoming == nil ? "Laisse égoutter" : "Laisse infuser"
        }
        if let upcoming, boundary == upcoming.time {
            next = upcoming.weight.map { "Verse \($0 - total) g de plus" } ?? "Tourbillon"
        } else if boundary == stop && second < stop {
            next = "Fin du geste estimée"
        } else {
            next = remaining > 0 ? "Fin prévue" : "Termine dès la dernière goutte"
        }
    }
}
