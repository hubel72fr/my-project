import Foundation

enum BagState: String, Codable, CaseIterable {
    case open = "Ouvert", sealed = "Fermé", empty = "Terminé"
}

struct Bag: Codable, Identifiable, Hashable {
    var id = UUID()
    var name = ""
    var roaster = ""
    var country = ""
    var region = ""
    var farm = ""
    var variety = ""
    var process = ""
    var roast = ""
    var roasted: Date?
    var opened: Date?
    var price: Double?
    var weight = 250
    var remaining = 250
    var aromas = ""
    var notes = ""
    var photo: Data?
    var state = BagState.open

    var origin: String { [country, region, farm].filter { !$0.isEmpty }.joined(separator: " · ") }
    var valid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (1...50000).contains(weight) && (0...weight).contains(remaining) && (price ?? 0) >= 0 &&
        (state == .empty ? remaining == 0 : remaining > 0)
    }
}

struct Cup: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    var bagID: UUID?
    var coffee: String
    var recipe: Recipe
    var elapsed: Int
    var favorite = false
    var scores = Array(repeating: 0, count: 7)
    var flavors = Set<String>()
    var notes = ""
    var rating: Int { scores[0] }
    static let criteria = ["Ensemble", "Acidité", "Douceur", "Amertume", "Corps", "Équilibre", "Longueur"]
    static let palette = ["Acide", "Faible", "Équilibré", "Amer", "Asséchant", "Fruité", "Floral", "Sucré", "Chocolat", "Noisette", "Épicé", "Thé", "Agrumes"]

    var advice: (text: String, change: Int) {
        let sharp = flavors.contains("Acide") || flavors.contains("Faible")
        let dry = flavors.contains("Amer") || flavors.contains("Asséchant")
        if rating == 5 || flavors.contains("Équilibré") {
            return ("Cette tasse te plaît. Garde ces paramètres pour confirmer le résultat.", 0)
        }
        if sharp && dry {
            return ("Acidité et sécheresse peuvent venir d’un écoulement irrégulier. Garde la mouture et essaie un filet plus régulier.", 0)
        }
        if dry && recipe.clicks <= 236 {
            return ("L’amertume peut aussi venir de la torréfaction. Essaie seulement une mouture plus grossière (+4 clics), à température identique.", 4)
        }
        if sharp && recipe.clicks > 4 {
            return ("L’acidité peut être naturelle. Si le café paraît aussi peu extrait, essaie seulement une mouture plus fine (−4 clics).", -4)
        }
        return ("Garde la même recette et précise tes sensations pour comparer les tasses.", 0)
    }
    var suggestion: Recipe {
        var copy = recipe
        copy.clicks += advice.change
        return copy
    }
}

struct Equipment: Codable, Identifiable {
    var id = UUID()
    var name: String
    var kind: String
    var detail: String
    var how: String
    var memo = ""
    static let defaults: [Equipment] = [
        Equipment(name: "KINGrinder K6", kind: "Moulin manuel", detail: "Réglage par clics, mouture homogène.", how: "Visse doucement jusqu’au zéro sans forcer. Dévisse de 95 clics pour le réglage de départ. 60 clics correspondent à un tour complet."),
        Equipment(name: "CHiATO flowPLAY", kind: "Bouilloire col de cygne", detail: "Contrôle précis de la température et du débit.", how: "Chauffe à la température de la recette. Prévois environ 400 à 450 ml pour rincer le filtre puis préparer ton café."),
        Equipment(name: "Hario V60-02", kind: "Porte-filtre conique", detail: "Extraction manuelle par versements.", how: "Place le filtre, rince-le à l’eau chaude, vide le serveur, ajoute le café et égalise le lit avant de commencer."),
        Equipment(name: "Hario Range Server XGS-60TB", kind: "Serveur en verre", detail: "Récupère le café pendant l’extraction.", how: "Pose le V60 sur le serveur. Vide l’eau de rinçage avant d’ajouter le café moulu."),
        Equipment(name: "Timemore Black Mirror 3", kind: "Balance de précision", detail: "Mesure le poids et suit le temps.", how: "Pose le serveur et le V60, tare à zéro. Pendant l’extraction, suis le poids total sans refaire la tare entre les versements."),
        Equipment(name: "Filtres Hario 02", kind: "Filtres papier", detail: "Format adapté au V60-02.", how: "Plie la couture, installe le filtre dans le cône et rince toute la surface à l’eau chaude.")
    ]
}

struct Library: Codable {
    var version = 1
    var recipes = Recipe.originals
    var equipment = Equipment.defaults
    var bags: [Bag] = []
    var cups: [Cup] = []
    var theme = "Système"
    var sound = true
    var haptics = true
    var warning = true
    var live = true

    static func decode(_ data: Data) throws -> Library {
        let book = try JSONDecoder().decode(Self.self, from: data)
        func unique<T: Identifiable>(_ items: [T]) -> Bool {
            Set(items.map(\.id)).count == items.count
        }
        guard book.version == 1, !book.recipes.isEmpty, book.equipment.count == 6,
              unique(book.recipes), unique(book.bags), unique(book.cups), unique(book.equipment),
              book.recipes.allSatisfy(\.valid), book.bags.allSatisfy(\.valid),
              book.cups.allSatisfy({ cup in
                  cup.recipe.valid && cup.scores.count == 7 && cup.scores.allSatisfy { (0...5).contains($0) }
                  && cup.elapsed >= 0
              }) else { throw CocoaError(.fileReadCorruptFile) }
        return book
    }

    mutating func record(_ session: Session, at now: Date) -> Cup {
        if let existing = cups.first(where: { $0.id == session.id }) { return existing }
        let index = bags.firstIndex { $0.id == session.bagID }
        if let index {
            bags[index].remaining = max(0, bags[index].remaining - session.recipe.dose)
            if bags[index].remaining == 0 { bags[index].state = .empty }
        }
        let cup = Cup(id: session.id, date: now, bagID: session.bagID, coffee: index.map { bags[$0].name } ?? "",
                      recipe: session.recipe, elapsed: session.elapsed(now))
        cups.insert(cup, at: 0)
        return cup
    }

    static var sample: Library {
        var book = Library()
        let a = Bag(name: "El Paraíso", roaster: "Tanat", country: "Colombie", region: "Cauca",
                    variety: "Castillo", process: "Double fermentation", roast: "Claire",
                    opened: .now, remaining: 175, aromas: "Pêche blanche, jasmin")
        let b = Bag(name: "Bombe", roaster: "Kurasu", country: "Éthiopie", region: "Sidama",
                    process: "Lavé", remaining: 210, aromas: "Bergamote, thé noir")
        book.bags = [a, b, Bag(name: "Kerehaklu", country: "Inde", state: .sealed)]
        for i in 0..<7 {
            let bag = i % 3 == 2 ? b : a
            var r = book.recipes[i % 3]
            r.clicks += (i % 3) * 4
            var cup = Cup(date: .now.addingTimeInterval(-Double(i + 1) * 86400), bagID: bag.id,
                          coffee: bag.name, recipe: r, elapsed: r.finish + i, favorite: i == 0)
            cup.scores[0] = [5,4,4,3,4,3,2][i]
            cup.flavors = i == 0 ? ["Floral", "Équilibré"] : ["Acide", "Fruité"]
            book.cups.append(cup)
        }
        return book
    }
}
