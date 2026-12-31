import SwiftUI
import FoundationModels
import PhotosUI
import ImageIO

private actor BagPhotoProcessor {
    static let shared = BagPhotoProcessor()

    // Decode at the saved size to avoid allocating a full-resolution camera image.
    func thumbnail(_ data: Data) -> Data? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1100
        ]
        guard !Task.isCancelled,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return UIImage(cgImage: image).jpegData(compressionQuality: 0.8)
    }
}

struct BagImage: View {
    let bag: Bag
    var body: some View {
        if let data = bag.photo, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            Canvas { g, size in
                let s = min(size.width / 60, size.height / 80)
                g.translateBy(x: size.width/2, y: size.height/2)
                g.scaleBy(x: s, y: s)
                var path = Path()
                path.addLines([CGPoint(x:-21,y:-34),CGPoint(x:21,y:-34),CGPoint(x:19,y:-25),
                               CGPoint(x:24,y:33),CGPoint(x:-24,y:33),CGPoint(x:-19,y:-25)])
                path.closeSubpath()
                g.fill(path, with:.color(.panel))
                g.stroke(path, with:.color(.pine),lineWidth:1.6)
                for y in [-30,-25,27] {
                    var seam = Path()
                    seam.addLines([CGPoint(x:-20,y:y),CGPoint(x:20,y:y)])
                    g.stroke(seam,with:.color(.pine),lineWidth:1)
                }
                g.fill(Path(ellipseIn:CGRect(x:-13,y:-14,width:26,height:26)),with:.color(.clay))
                g.draw(Text(String(bag.country.prefix(2)).uppercased()).font(.system(size:10,weight:.bold)).foregroundColor(.parchment), at:CGPoint(x:0,y:-1))
            }
        }
    }
}

struct CollectionView: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(Store.self) private var store
    @State private var importingCoffee = false
    @State private var draft: Bag?
    var body: some View {
        List {
            if store.book.bags.isEmpty {
                ContentUnavailableView("Ton premier sachet", systemImage: "bag",
                                       description: Text("Ajoute un café pour suivre tes réglages et ton stock."))
                Button("Ajouter un café") { draft = Bag() }
            }
            ForEach(BagState.allCases, id: \.self) { state in
                let bags = store.book.bags.filter { $0.state == state }
                if !bags.isEmpty {
                    Section(state.rawValue) {
                        ForEach(bags) { bag in
                            NavigationLink { BagDetail(id: bag.id) } label: {
                                HStack(spacing: 15) {
                                    BagImage(bag: bag).frame(width: 60, height: 80).clipShape(RoundedRectangle(cornerRadius: 7))
                                    VStack(alignment: .leading, spacing: 5) {
                                        if !bag.roaster.isEmpty { Text(bag.roaster).captionStyle() }
                                        Text(bag.name).editorial(.title2).foregroundStyle(Color.pine)
                                        Text([bag.country, "\(bag.remaining) g"].filter { !$0.isEmpty }.joined(separator: " · ")).font(.balance(.subheadline)).foregroundStyle(.secondary)
                                        ProgressView(value: Double(bag.remaining), total: Double(bag.weight))
                                            .accessibilityHidden(true)
                                            .tint(bag.remaining < 30 ? Color.clay : Color.pine)
                                    }
                                }.padding(.vertical, 8)
                            }.listRowBackground(Color.panel)
                            .swipeActions {
                                Button("Modifier") { draft = bag }.tint(.pine)
                            }
                        }
                    }
                }
            }
        }.listStyle(.insetGrouped).paper().navigationTitle("Cafés")
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: store.book.bags.map(\.id))
        .toolbar {
            Button("Importer un café", systemImage: "doc.on.clipboard") { importingCoffee = true }
            Button("Ajouter", systemImage: "plus") { draft = Bag() }
        }
        .sheet(isPresented: $importingCoffee) { ExchangeView(kind: .coffee) }
        .sheet(item: $draft) { bag in NavigationStack { BagEditor(bag: bag) } }
    }
}

struct BagEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var bag: Bag
    @State private var picker: PhotosPickerItem?
    @State private var photoError = false
    @State private var loadingPhoto = false
    @State private var weight: String
    @State private var remaining: String
    @State private var price: String

    init(bag: Bag) {
        _bag = State(initialValue: bag)
        _weight = State(initialValue: String(bag.weight))
        _remaining = State(initialValue: String(bag.remaining))
        _price = State(initialValue: bag.price.map { String($0).replacingOccurrences(of: ".", with: ",") } ?? "")
    }

    private var amount: Double? {
        Double(price.replacingOccurrences(of: ",", with: "."))
    }

    private var stockError: String? {
        guard let total = Int(weight), (1...50000).contains(total) else {
            return "Indique un poids entre 1 et 50 000 g."
        }
        guard let left = Int(remaining), (0...total).contains(left) else {
            return "Le reste doit être compris entre 0 et le poids du sachet."
        }
        if bag.state == .open, left == 0 { return "Choisis « Terminé » si le sachet est vide." }
        if !price.isEmpty, amount?.isFinite != true || (amount ?? 0) < 0 { return "Vérifie le prix, par exemple 12,50." }
        return nil
    }

    var body: some View {
        Form {
            Section {
                TextField("Nom du café", text: $bag.name).accessibilityHint("Obligatoire")
                TextField("Torréfacteur", text: $bag.roaster)
                PhotosPicker(selection: $picker, matching: .images) {
                    HStack {
                        BagImage(bag: bag).frame(width: 55, height: 70).clipped()
                        Text(bag.photo == nil ? "Choisir une photo" : "Changer de photo")
                    }
                }
                if loadingPhoto {
                    ProgressView("Préparation de la photo…")
                    Button("Annuler le chargement") { picker = nil; loadingPhoto = false }
                }
                if bag.photo != nil {
                    Button("Retirer la photo", role: .destructive) {
                        bag.photo = nil
                        picker = nil
                        photoError = false
                        loadingPhoto = false
                    }
                }
                if photoError { Text("Photo illisible. Essaie une autre image.") }
            } header: { Text("Sachet") } footer: {
                Text("Le nom du café est obligatoire. Tu peux compléter les autres informations plus tard.")
            }
            Section("Origine") {
                TextField("Pays", text: $bag.country)
                TextField("Région", text: $bag.region)
                TextField("Ferme", text: $bag.farm)
                TextField("Variété", text: $bag.variety)
                TextField("Procédé", text: $bag.process)
                TextField("Torréfaction", text: $bag.roast)
                optionalDate("Date de torréfaction", $bag.roasted)
            }
            Section {
                Picker("Statut", selection: $bag.state) {
                    ForEach(BagState.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.onChange(of: bag.state) { _, state in
                    if state == .empty { remaining = "0" }
                    if state == .sealed { remaining = weight; bag.opened = nil }
                    if state == .open && bag.opened == nil { bag.opened = .now }
                }
                if bag.state != .sealed { optionalDate("Date d’ouverture", $bag.opened) }
                LabeledContent("Prix (€)") {
                    TextField("Facultatif", text: $price).keyboardType(.decimalPad).accessibilityLabel("Prix en euros")
                }
                LabeledContent("Poids (g)") {
                    TextField("Poids", text: $weight).keyboardType(.numberPad)
                        .accessibilityLabel("Poids du sachet en grammes")
                        .onChange(of: weight) { old, new in
                            if bag.state == .sealed || (bag.state == .open && remaining == old) {
                                remaining = new
                            }
                        }
                }
                LabeledContent("Reste (g)") {
                    if bag.state == .open {
                        TextField("Reste", text: $remaining).keyboardType(.numberPad)
                            .accessibilityLabel("Quantité restante en grammes")
                    } else { Text(remaining) }
                }
            } header: { Text("Stock") } footer: {
                if let stockError { Text(stockError).foregroundStyle(Color.clay) }
                else { Text("Une préparation terminée déduit automatiquement la dose du sachet ouvert.") }
            }.multilineTextAlignment(.trailing)
            Section("Notes") {
                TextField("Profil aromatique", text: $bag.aromas, axis: .vertical)
                TextField("Notes personnelles", text: $bag.notes, axis: .vertical)
            }
        }.paper().scrollDismissesKeyboard(.interactively).toolbar(.visible, for: .navigationBar).navigationTitle("Fiche café").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Enregistrer") {
                    guard let total = Int(weight), let left = Int(remaining) else { return }
                    bag.weight = total
                    bag.remaining = left
                    bag.price = amount
                    bag.name = bag.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard bag.valid else { return }
                    if let i = store.book.bags.firstIndex(where: { $0.id == bag.id }) { store.book.bags[i] = bag }
                    else { store.book.bags.append(bag) }
                    if bag.state == .open { store.coffee = bag.id }
                    else if store.coffee == bag.id { store.coffee = nil }
                    dismiss()
                }.disabled(loadingPhoto || stockError != nil || bag.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .task(id: picker) {
            guard let picker else { return }
            photoError = false
            loadingPhoto = true
            defer { if !Task.isCancelled { loadingPhoto = false } }
            guard let data = try? await picker.loadTransferable(type: Data.self),
                  !Task.isCancelled,
                  let jpeg = await BagPhotoProcessor.shared.thumbnail(data) else {
                if !Task.isCancelled { photoError = true }
                return
            }
            if !Task.isCancelled { bag.photo = jpeg }
        }
    }

    @ViewBuilder private func optionalDate(_ title: String, _ date: Binding<Date?>) -> some View {
        Toggle(title, isOn: Binding(get: { date.wrappedValue != nil }, set: { date.wrappedValue = $0 ? .now : nil }))
        if date.wrappedValue != nil {
            DatePicker(title, selection: Binding(get: { date.wrappedValue ?? .now }, set: { date.wrappedValue = $0 }),
                       in: ...Date.now, displayedComponents: .date).labelsHidden()
        }
    }
}

struct BagDetail: View {
    let id: UUID
    @Environment(Store.self) private var store
    @State private var edit: Bag?
    var body: some View {
        if let bag = store.book.bags.first(where: { $0.id == id }) {
            let cups = store.book.cups.filter { $0.bagID == id }
            List {
                Section {
                    BagImage(bag: bag).frame(height: 180).clipped()
                    Text(bag.name).editorial()
                    let details = [bag.roaster, bag.origin, bag.variety, bag.process, bag.roast].filter { !$0.isEmpty }
                    if !details.isEmpty { Text(details.joined(separator: " · ")) }
                    if let date = bag.roasted { LabeledContent("Torréfié le") { Text(date, style: .date) } }
                    if let date = bag.opened { LabeledContent("Ouvert le") { Text(date, style: .date) } }
                    if let price = bag.price { LabeledContent("Prix") { Text(price, format: .currency(code: "EUR")) } }
                    LabeledContent(bag.state.rawValue, value: "\(bag.remaining) / \(bag.weight) g")
                    if !bag.aromas.isEmpty { Text(bag.aromas).italic() }
                    if !bag.notes.isEmpty { Text(bag.notes) }
                }.listRowBackground(Color.clear)
                if let best = cups.filter({ $0.rating > 0 }).max(by: { $0.rating < $1.rating }) {
                    Section("Meilleure tasse · \(best.rating) sur 5") {
                        Text(best.recipe.name + " · \(best.recipe.grindLabel)")
                    }
                }
                let review = BagReview(history: cups, bagID: id)
                if let review {
                    BagCoach(review: review)
                } else {
                    Section("Conseils du sachet") {
                        Text("Donne une note sur 5 à trois tasses de ce sachet et indique ce que tu as goûté.")
                    }
                }
                Section("Prochaine préparation") {
                    if review == nil, let last = cups.first { Text(last.advice.text) }
                    let r = review?.trial ?? (review == nil ? cups.first?.suggestion : cups.first?.recipe) ?? store.book.recipes[0]
                    if bag.state == .open {
                        if bag.remaining < r.dose {
                            Text("Il reste \(bag.remaining) g pour une dose de \(r.dose) g. Ajuste la dose dans Préparer.").foregroundStyle(Color.clay)
                        }
                        Button(review?.trial == nil ? "Préparer · \(r.name)" : "Essayer à \(r.temperature) °C") { store.prepare(r, with: bag.id) }
                            .disabled(bag.remaining < r.dose)
                    } else { Button("Modifier le statut du sachet") { edit = bag } }
                }
                Trend(cups: cups)
                Section("Historique") {
                    if cups.isEmpty { Text("Aucune extraction pour ce café.") }
                    ForEach(cups) { cup in CupLink(cup: cup) }
                }
            }.paper().navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Modifier") { edit = bag } }
            .sheet(item: $edit) { bag in NavigationStack { BagEditor(bag: bag) } }
        }
    }
}


struct BagCoach: View {
    let review: BagReview
    @State private var explanation: String?
    @State private var generating = false
    @State private var failed = false

    private var available: Bool {
        guard #available(iOS 26, *) else { return false }
        let model = SystemLanguageModel.default
        return model.availability == .available && model.supportsLocale(Locale(identifier: "fr_FR"))
    }

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text(review.ratings).editorial(.title2).monospacedDigit().foregroundStyle(Color.pine)
                Text(review.finding).font(.balance(.subheadline)).foregroundStyle(Color.clay)
                Text(review.advice)
                if review.waterChanged {
                    Label("L’eau a changé. Utilise la même pour le prochain essai afin de mieux comparer.", systemImage: "drop")
                        .font(.balance(.footnote))
                }
            }.padding(.vertical, 6)
            if available {
                if let explanation {
                    Label("Apple Intelligence", systemImage: "sparkles").captionStyle()
                    Text(explanation)
                } else if generating {
                    ProgressView("Analyse sur cet iPhone…")
                    Button("Annuler l’analyse") { generating = false }
                } else {
                    Button(failed ? "Réessayer l’analyse" : "Analyser mes 3 notes", systemImage: "sparkles") {
                        failed = false
                        generating = true
                    }
                        .buttonStyle(.borderless)
                    if failed { Text("Modèle indisponible pour le moment. Le conseil du carnet reste disponible.").font(.balance(.footnote)) }
                }
            }
        } header: {
            Text("Ce sachet · 3 dernières notes")
        } footer: {
            Text(available ? "Apple Intelligence utilise tes notes et tes commentaires sur cet iPhone." : "Conseil calculé sur l’iPhone sans IA. Le modèle Apple en français est indisponible sur cet appareil.")
        }
        .listRowBackground(Color.panel)
        .onChange(of: review.modelInput) {
            generating = false
            explanation = nil
            failed = false
        }
        .task(id: generating) {
            guard generating, #available(iOS 26, *) else { return }
            let input = review.modelInput
            do {
                let session = LanguageModelSession(instructions: Instructions { review.instructions })
                let response = try await session.respond(to: input)
                guard !Task.isCancelled else { return }
                explanation = response.content
            } catch {
                guard !Task.isCancelled else { return }
                failed = true
            }
            generating = false
        }
    }
}
