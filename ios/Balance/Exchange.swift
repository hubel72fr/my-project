import SwiftUI
import UniformTypeIdentifiers

// External documents deliberately have no database IDs, photos or notebook settings.
enum ExchangeKind: String {
    case recipe = "recette"
    case coffee = "cafe"

    var title: String { self == .recipe ? "Importer une recette" : "Importer un café" }

    var example: String {
        switch self {
        case .recipe:
            return """
            {"type":"recette","nom":"Filtre doux","cafe_g":15,"temperature_c":94,"fin_s":180,"fin_max_s":195,"clics_k6":95,"etapes":[{"a_s":0,"total_g":50,"duree_s":10,"hauteur_cm":3,"trajet":"spirale"},{"a_s":10,"rotation":true,"duree_s":4},{"a_s":45,"total_g":150,"duree_s":20,"trajet":"cercles"},{"a_s":80,"total_g":250,"duree_s":20},{"a_s":105,"rotation":true}]}
            """
        case .coffee:
            return """
            {"type":"cafe","nom":"Exemple","torrefacteur":"Exemple","pays":"Colombie","region":"Cauca","ferme":null,"variete":"Castillo","procede":"Lavé","torrefaction":"Claire","torrefie_le":"2026-03-15","ouvert_le":null,"poids_g":250,"reste_g":250,"statut":"ferme","prix_eur":14.5,"aromes":"Pêche, jasmin","notes":""}
            """
        }
    }

    var prompt: String {
        let rules: String
        switch self {
        case .recipe:
            rules = """
            Convertis ma méthode de café filtre manuel en une recette Balance ou propose une recette si je le demande.
            Champs obligatoires : type recette, nom, cafe_g entier de 5 à 40, temperature_c de 60 à 100, fin_s de 10 à 1200, etapes.
            En option : fin_max_s entre fin_s et 1200, clics_k6 de 1 à 240 seulement pour un KINGrinder K6, ou reglage (texte) pour mon autre moulin.
            Toutes les mesures sont entières. De 1 à 60 étapes. a_s est le départ en secondes depuis 0, strictement croissant avant fin_s. Premier versement à 0.
            À chaque versement, total_g est le poids CUMULÉ croissant, maximum 1000, au moins 25 au dernier. Optionnels : duree_s positive, hauteur_cm de 1 à 20, trajet parmi spirale, cercles, centre.
            Pour une rotation, écris rotation:true sans total_g, trajet ni hauteur_cm. Une durée ne doit pas dépasser le début du geste suivant ou la fin. Les attentes sont implicites. Vérifie les cumuls et les temps. Ne convertis pas les clics d’un moulin à l’autre.
            """
        case .coffee:
            rules = """
            Lis ma photo de sachet, ma fiche produit ou ma description. Prépare une seule fiche café Balance.
            Obligatoire : type cafe, nom, poids_g entier de 1 à 50000. Demande-moi les données obligatoires absentes. N’invente rien.
            Les autres champs de l’exemple sont facultatifs. Omettre ou mettre null si inconnu. Dates AAAA-MM-JJ. Prix en euros avec point décimal. Les arômes et les notes sont du texte.
            statut parmi ouvert, ferme, termine. reste_g entier entre 0 et poids_g, nul si terminé et égal au poids si fermé. Sans indication, omets le statut et les dates. Ne déduis pas la date de torréfaction de la date limite.
            """
        }
        return """
        \(rules)
        Réponds uniquement par un objet JSON valide sans Markdown, sans unités dans les nombres. Ne recopie pas les valeurs de cet exemple. Respecte les clés exactes.
        \(example)

        Ma demande ou ma photo :
        """
    }
}

struct ExchangeError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum ExchangeDraft {
    case recipe(Recipe)
    case coffee(Bag)

    static let maximumBytes = 65_536

    static func parse(_ text: String, kind: ExchangeKind, grinder: Equipment) throws -> Self {
        guard text.utf8.count <= maximumBytes else { throw ExchangeError("Le texte dépasse 64 Ko. Importe une seule fiche.") }
        var body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if body.hasPrefix("```"), body.hasSuffix("```") {
            body = body.components(separatedBy: .newlines).dropFirst().dropLast().joined(separator: "\n")
        }
        let data = Data(body.utf8)
        let decoder = JSONDecoder()
        do {
            struct Header: Decodable { let type: String }
            let header = try decoder.decode(Header.self, from: data)
            guard header.type == kind.rawValue else {
                throw ExchangeError("Mauvais type de fiche. Utilise le prompt « \(kind.title) ».")
            }
            switch kind {
            case .recipe: return .recipe(try decoder.decode(RecipeInput.self, from: data).make(grinder))
            case .coffee: return .coffee(try decoder.decode(CoffeeInput.self, from: data).make())
            }
        } catch DecodingError.keyNotFound(let key, _) {
            throw ExchangeError("Il manque le champ « \(key.stringValue) ». Demande à l’IA de compléter la fiche.")
        } catch DecodingError.typeMismatch(_, let context) {
            throw ExchangeError("Vérifie le format de « \(context.codingPath.last?.stringValue ?? "type") ». Écris les nombres sans unité.")
        } catch let error as ExchangeError { throw error }
        catch { throw ExchangeError("Colle uniquement la réponse JSON complète, de la première accolade à la dernière.") }
    }
}

private struct RecipeInput: Decodable {
    let nom: String
    let cafe_g, temperature_c, fin_s: Int
    let fin_max_s, clics_k6: Int?
    let reglage: String?
    let etapes: [Step]

    struct Step: Decodable {
        let a_s: Int
        let total_g, duree_s, hauteur_cm: Int?
        let rotation: Bool?
        let trajet: String?
    }

    func make(_ grinder: Equipment) throws -> Recipe {
        guard (1...60).contains(etapes.count), (10...1200).contains(fin_s),
              (5...40).contains(cafe_g), (60...100).contains(temperature_c) else {
            throw ExchangeError("Vérifie la dose (5 à 40 g), la température (60 à 100 °C), la fin (10 à 1 200 s) et le nombre d’étapes (1 à 60).")
        }
        var recipe = Recipe(name: nom.trimmingCharacters(in: .whitespacesAndNewlines), dose: cafe_g,
                            temperature: temperature_c, clicks: clics_k6 ?? 95, finish: fin_s, latest: fin_max_s ?? fin_s)
        recipe.adapt(to: grinder)
        if grinder.mode == .custom, let reglage, !reglage.isEmpty { recipe.grindSetting = reglage }
        let paths: [String: PourRoute] = ["spirale": .spiral, "cercles": .circles, "centre": .center]
        var total = 0
        recipe.steps = try etapes.enumerated().map { index, step in
            let rotation = step.rotation == true
            let limit = index + 1 < etapes.count ? etapes[index + 1].a_s : fin_s
            let problem = ExchangeError("Étape \(index + 1) incorrecte. Vérifie le départ en secondes, la durée, le cumul en grammes et le trajet.")
            guard (0..<fin_s).contains(step.a_s), limit > step.a_s, limit <= fin_s,
                  (step.duree_s.map { (1...(limit - step.a_s)).contains($0) } ?? true),
                  (step.hauteur_cm.map { (1...20).contains($0) } ?? true),
                  step.trajet.map({ paths[$0] != nil }) ?? true else { throw problem }
            if rotation {
                guard index > 0, step.total_g == nil, step.hauteur_cm == nil, step.trajet == nil else { throw problem }
            } else {
                guard let grams = step.total_g, grams > total, grams <= 1000 else { throw problem }
                total = grams
            }
            return Action(time: step.a_s, seconds: step.duree_s, height: step.hauteur_cm,
                          route: step.trajet.flatMap { paths[$0] }, weight: step.total_g)
        }
        guard recipe.valid else { throw ExchangeError("Vérifie le nom, les clics, le départ à 0 s, le total d’eau et la durée maximale.") }
        return recipe
    }
}

private struct CoffeeInput: Decodable {
    let nom: String
    let poids_g: Int
    let reste_g: Int?
    let prix_eur: Double?
    let torrefacteur, pays, region, ferme, variete, procede, torrefaction: String?
    let torrefie_le, ouvert_le, statut, aromes, notes: String?

    private func date(_ raw: String?) throws -> Date? {
        guard let raw else { return nil }
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.calendar = Calendar(identifier: .gregorian)
        format.dateFormat = "yyyy-MM-dd"
        guard let value = format.date(from: raw), format.string(from: value) == raw else {
            throw ExchangeError("Date invalide. Utilise le format AAAA-MM-JJ.")
        }
        return value
    }

    func make() throws -> Bag {
        let roasted = try date(torrefie_le)
        let opened = try date(ouvert_le)
        let state: BagState
        switch statut ?? (reste_g == 0 ? "termine" : "ouvert") {
        case "ouvert": state = .open
        case "ferme": state = .sealed
        case "termine": state = .empty
        default: throw ExchangeError("Statut inconnu. Utilise ouvert, ferme ou termine.")
        }
        let remaining = reste_g ?? (state == .empty ? 0 : poids_g)
        let bag = Bag(name: nom.trimmingCharacters(in: .whitespacesAndNewlines), roaster: torrefacteur ?? "",
                      country: pays ?? "", region: region ?? "", farm: ferme ?? "", variety: variete ?? "",
                      process: procede ?? "", roast: torrefaction ?? "", roasted: roasted, opened: opened,
                      price: prix_eur, weight: poids_g, remaining: remaining, aromas: aromes ?? "",
                      notes: notes ?? "", state: state)
        guard bag.valid, state != .sealed || (opened == nil && remaining == poids_g) else {
            throw ExchangeError("Vérifie le nom, le prix et le stock. Un sachet fermé doit être plein et un sachet terminé vide.")
        }
        if let roasted, let opened, opened < roasted { throw ExchangeError("La date d’ouverture précède la torréfaction.") }
        return bag
    }
}


extension FolderBackup {
    func readExchange(_ url: URL) throws -> String {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        var result: Result<String, Error>?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { file in
            result = Result {
                let handle = try FileHandle(forReadingFrom: file)
                defer { try? handle.close() }
                let data = try handle.read(upToCount: ExchangeDraft.maximumBytes + 1) ?? Data()
                guard data.count <= ExchangeDraft.maximumBytes, let text = String(data: data, encoding: .utf8) else {
                    throw ExchangeError("Choisis un fichier texte UTF-8 ou JSON de 64 Ko maximum.")
                }
                return text
            }
        }
        if let error { throw error }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }
}

struct ExchangeView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let kind: ExchangeKind
    @State private var response = ""
    @State private var copied = false
    @State private var draft: ExchangeDraft?
    @State private var problem: String?
    @State private var picking = false
    @State private var reading = false

    var body: some View {
        NavigationStack {
            switch draft {
            case .recipe(let recipe):
                RecipeEditor(recipe: recipe)
            case .coffee(let bag):
                BagEditor(bag: bag)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Retour") { draft = nil } }
                    }
            case nil:
                Form {
                    Section {
                        Text(kind == .recipe
                             ? "Colle le prompt dans ton IA, puis ajoute ta recette ou décris la tasse que tu veux."
                             : "Colle le prompt dans ton IA, puis ajoute la photo du sachet ou sa description.")
                        Button {
                            UIPasteboard.general.string = kind.prompt
                            copied = true
                        } label: {
                            Label(copied ? "Prompt copié" : "Copier le prompt", systemImage: copied ? "checkmark" : "doc.on.doc")
                        }
                        DisclosureGroup("Lire le prompt") {
                            Text(kind.prompt).textSelection(.enabled).font(.balance(.footnote))
                        }
                    } header: { Text("1 · Demander à une IA").foregroundStyle(Color.pine) }
                    Section {
                        PasteButton(payloadType: String.self) { items in
                            if let text = items.first { validate(text) }
                        }.buttonBorderShape(.capsule)
                        Button("Ouvrir un fichier", systemImage: "doc") { picking = true }
                        TextField("Ou colle ici la réponse JSON", text: $response, axis: .vertical)
                            .lineLimit(3...7).autocorrectionDisabled().textInputAutocapitalization(.never)
                            .accessibilityLabel("Réponse JSON")
                            .accessibilityIdentifier("exchangeInput")
                        if reading { ProgressView("Lecture du fichier…") }
                        if let problem { Text(problem).foregroundStyle(Color.clay) }
                        Button("Vérifier la fiche") { validate(response) }
                            .disabled(response.isEmpty)
                    } header: { Text("2 · Importer la réponse").foregroundStyle(Color.pine) } footer: {
                        Text("Vérifie les valeurs proposées avant d’enregistrer. Une nouvelle fiche sera créée. Balance ne transmet rien à une IA.")
                            .foregroundStyle(Color.pine)
                    }.disabled(reading)
                }
                .paper().scrollDismissesKeyboard(.interactively)
                .navigationTitle(kind.title).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                }
                .fileImporter(isPresented: $picking, allowedContentTypes: [.json, .plainText]) { result in
                    guard case .success(let url) = result else { return }
                    reading = true
                    Task {
                        defer { reading = false }
                        do { validate(try await FolderBackup.shared.readExchange(url)) }
                        catch { problem = error.localizedDescription }
                    }
                }
            }
        }
    }

    private func validate(_ text: String) {
        response = text.utf8.count <= ExchangeDraft.maximumBytes ? text : ""
        problem = nil
        do {
            draft = try ExchangeDraft.parse(text, kind: kind, grinder: store.book.equipment[0])
        } catch { problem = error.localizedDescription }
    }
}

#Preview("Importer une recette") {
    ExchangeView(kind: .recipe).environment(Store()).tint(.pine)
}

#Preview("Importer un café · sombre") {
    ExchangeView(kind: .coffee).environment(Store()).tint(.pine).preferredColorScheme(.dark)
}
