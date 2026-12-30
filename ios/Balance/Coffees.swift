import SwiftUI
import PhotosUI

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
    @Environment(Store.self) private var store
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
                                        Text(bag.roaster).captionStyle()
                                        Text(bag.name).editorial(.title2)
                                        Text("\(bag.country) · \(bag.remaining) g").font(.subheadline).foregroundStyle(.secondary)
                                        ProgressView(value: Double(bag.remaining), total: Double(bag.weight))
                                    }
                                }.padding(.vertical, 8)
                            }.listRowBackground(Color.clear)
                            .swipeActions {
                                Button("Modifier") { draft = bag }.tint(.pine)
                            }
                        }
                    }
                }
            }
        }.listStyle(.plain).paper().navigationTitle("Cafés")
        .toolbar { Button("Ajouter", systemImage: "plus") { draft = Bag() } }
        .sheet(item: $draft) { bag in NavigationStack { BagEditor(bag: bag) } }
    }
}

struct BagEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var bag: Bag
    @State private var picker: PhotosPickerItem?
    @State private var photoError = false

    var body: some View {
        Form {
            Section("Sachet") {
                TextField("Nom du café", text: $bag.name)
                TextField("Torréfacteur", text: $bag.roaster)
                PhotosPicker(selection: $picker, matching: .images) {
                    HStack {
                        BagImage(bag: bag).frame(width: 55, height: 70).clipped()
                        Text("Choisir une photo")
                    }
                }
                if bag.photo != nil { Button("Retirer la photo") { bag.photo = nil; picker = nil } }
                if photoError { Text("Photo illisible. Essaie une autre image.") }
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
                    if state == .empty { bag.remaining = 0 }
                    if state == .sealed { bag.remaining = bag.weight; bag.opened = nil }
                    if state == .open && bag.opened == nil { bag.opened = .now }
                }
                if bag.state != .sealed { optionalDate("Date d’ouverture", $bag.opened) }
                LabeledContent("Prix (€)") {
                    TextField("Facultatif", value: $bag.price, format: .number).keyboardType(.decimalPad)
                }
                LabeledContent("Poids (g)") {
                    TextField("Poids", value: $bag.weight, format: .number).keyboardType(.numberPad)
                        .onChange(of: bag.weight) { old, new in if bag.remaining == old { bag.remaining = new } }
                }
                LabeledContent("Reste (g)") {
                    TextField("Reste", value: $bag.remaining, format: .number).keyboardType(.numberPad)
                }
            } header: { Text("Stock") } footer: {
                if !bag.valid { Text("Indique un nom et un poids valide. Le reste doit être positif, sauf pour un sachet terminé (0 g).") }
            }.multilineTextAlignment(.trailing)
            Section("Notes") {
                TextField("Profil aromatique", text: $bag.aromas, axis: .vertical)
                TextField("Notes personnelles", text: $bag.notes, axis: .vertical)
            }
        }.paper().toolbar(.visible, for: .navigationBar).navigationTitle("Fiche café").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Enregistrer") {
                    if let i = store.book.bags.firstIndex(where: { $0.id == bag.id }) { store.book.bags[i] = bag }
                    else { store.book.bags.append(bag) }
                    if bag.state == .open { store.coffee = bag.id }
                    else if store.coffee == bag.id { store.coffee = nil }
                    dismiss()
                }.disabled(!bag.valid)
            }
        }
        .task(id: picker) {
            guard let picker else { return }
            photoError = false
            guard let data = try? await picker.loadTransferable(type: Data.self),
                  let source = UIImage(data: data),
                  let image = await source.byPreparingThumbnail(ofSize: CGSize(width: 1100, height: 1100)),
                  let jpeg = image.jpegData(compressionQuality: 0.8) else { photoError = true; return }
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
                    Text([bag.roaster,bag.origin,bag.variety,bag.process,bag.roast].filter { !$0.isEmpty }.joined(separator: " · "))
                    if let date = bag.roasted { LabeledContent("Torréfié le") { Text(date, style: .date) } }
                    if let date = bag.opened { LabeledContent("Ouvert le") { Text(date, style: .date) } }
                    if let price = bag.price { LabeledContent("Prix") { Text(price, format: .currency(code: "EUR")) } }
                    LabeledContent(bag.state.rawValue, value: "\(bag.remaining) / \(bag.weight) g")
                    if !bag.aromas.isEmpty { Text(bag.aromas).italic() }
                    if !bag.notes.isEmpty { Text(bag.notes) }
                }.listRowBackground(Color.clear)
                if let best = cups.filter({ $0.rating > 0 }).max(by: { $0.rating < $1.rating }) {
                    Section("Meilleure tasse · \(best.rating) sur 5") {
                        Text(best.recipe.name + " · \(best.recipe.clicks) clics")
                    }
                }
                Section("Prochaine préparation") {
                    if let last = cups.first { Text(last.advice.text) }
                    let r = cups.first?.suggestion ?? store.book.recipes[0]
                    if bag.state == .open {
                        Button("Préparer · \(r.name) · \(r.clicks) clics") { store.prepare(r, with: bag.id) }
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
