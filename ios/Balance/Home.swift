import SwiftUI

struct Home: View {
    @Environment(Store.self) private var store
    @State private var edit: Recipe?
    @State private var dose = 15
    @State private var heat = 96
    @State private var grind = 95

    private var brew: Recipe {
        var r = store.selected.scaled(to: dose)
        r.clicks = grind
        r.temperature = heat
        return r
    }

    var body: some View {
        @Bindable var model = store
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Text("balance").italic().editorial(.title2)
                    if store.demonstration { Text("Démo").captionStyle() }
                    Spacer()
                    Menu {
                        Button("Créer une recette", systemImage: "plus") { edit = Recipe() }
                        Button("Modifier la recette", systemImage: "pencil") { edit = brew }
                        Button("Dupliquer", systemImage: "doc.on.doc") {
                            var copy = brew
                            copy.id = UUID()
                            copy.name = "Copie de " + copy.name
                            edit = copy
                        }
                    } label: { Image(systemName: "ellipsis.circle").font(.title2).frame(width: 44, height: 44) }
                    .accessibilityLabel("Gérer les recettes")
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text(store.book.cups.first?.recipe.id == store.selected.id ? "Dernière recette" : "Filtre · V60").captionStyle()
                    Menu {
                        if let last = store.book.cups.first {
                            Button("Dernière tasse · " + last.recipe.name) { store.selected = last.recipe }
                        }
                        ForEach(store.book.recipes) { r in
                            Button(r.name + " · " + r.duration) { store.selected = r }
                        }
                    } label: {
                        HStack {
                            Text(store.selected.name).editorial(.largeTitle).multilineTextAlignment(.leading)
                            Image(systemName: "chevron.down").font(.headline)
                        }
                    }
                    Illustration(scene: .hero).frame(height: 175)
                    HStack {
                        Image(systemName: "bag")
                        Picker("Sachet ouvert", selection: $model.coffee) {
                            Text("Sans sachet").tag(nil as UUID?)
                            ForEach(store.book.bags.filter { $0.state == .open }) { bag in
                                Text("\(bag.name) · \(bag.remaining) g").tag(Optional(bag.id))
                            }
                        }.labelsHidden().accessibilityLabel("Sachet ouvert")
                        Spacer()
                        NavigationLink { BagEditor(bag: Bag()) } label: {
                            Image(systemName: "plus").frame(width: 44, height: 44)
                        }.accessibilityLabel("Ajouter un sachet")
                    }
                }
                Divider()
                Stepper(value: $dose, in: 5...40) {
                    HStack(spacing: 24) {
                        Metric("Café", "\(dose) g")
                        Metric("Eau", "\(brew.water) g")
                    }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 135), spacing: 12)], alignment: .leading, spacing: 18) {
                    Metric("Ratio", brew.ratio)
                    Metric("Durée", brew.duration)
                    Metric("Température", "\(heat) °C")
                    Metric("Mouture", "\(grind) clics")
                }
                DisclosureGroup("Ajuster les réglages") {
                    VStack(alignment: .leading, spacing: 12) {
                        Stepper("Eau · \(heat) °C", value: $heat, in: 60...100)
                        Stepper("\(grind) clics", value: $grind, in: 1...240)
                        Text(store.book.equipment[0].name + " · " + brew.turns).font(.footnote)
                    }.padding(.top)
                }
                DisclosureGroup("Plan de versement") {
                    VStack(spacing: 14) { Plan(recipe: brew) }.padding(.top)
                }
                if !brew.valid { Text("Dose incompatible avec ce plan de versement.").foregroundStyle(Color.clay) }
                if let bag = store.book.bags.first(where: { $0.id == store.coffee }), bag.remaining < dose {
                    Text("Il reste seulement \(bag.remaining) g. Vérifie ton stock.").foregroundStyle(Color.clay)
                }
            }.padding(.horizontal, 22).padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            Button { store.prepare(brew, with: store.coffee) } label: {
                Label("Préparer ce café", systemImage: "arrow.right")
            }.buttonStyle(Primary()).disabled(!brew.valid).opacity(brew.valid ? 1 : 0.4)
                .padding(.horizontal, 20).padding(.vertical, 10).background(.ultraThinMaterial)
        }
        .paper().navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .navigationBar)
        .onChange(of: store.selected, initial: true) { _, r in
            dose = r.dose
            heat = r.temperature
            grind = r.clicks
        }
        .sheet(item: $edit) { recipe in NavigationStack { RecipeEditor(recipe: recipe) } }
    }
}

struct RecipeEditor: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var recipe: Recipe
    var body: some View {
        Form {
            Section("Recette") {
                TextField("Nom", text: $recipe.name)
                Stepper("Café · \(recipe.dose) g", value: $recipe.dose, in: 5...40)
                Stepper("Eau · \(recipe.temperature) °C", value: $recipe.temperature, in: 60...100)
                Stepper("\(recipe.clicks) clics", value: $recipe.clicks, in: 1...240)
                Text(recipe.turns).foregroundStyle(.secondary)
                Stepper("Fin · " + clock(recipe.finish), value: $recipe.finish, in: 10...1200, step: 5)
                    .onChange(of: recipe.finish) { old, new in
                        if old == recipe.latest || new > recipe.latest { recipe.latest = new }
                    }
                Stepper("Fin au plus tard · " + clock(recipe.latest), value: $recipe.latest, in: recipe.finish...1200, step: 5)
            }
            Section {
                ForEach($recipe.steps) { $step in
                    VStack(alignment: .leading) {
                        Stepper("À " + clock(step.time), value: $step.time, in: 0...1199)
                        Toggle("Tourbillon", isOn: Binding(get: { step.weight == nil },
                                                             set: { step.weight = $0 ? nil : 50 }))
                        if step.weight != nil {
                            LabeledContent("Cumul (g)") {
                                TextField("Grammes", value: $step.weight, format: .number)
                                    .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                            }
                        }
                    }
                }.onDelete { recipe.steps.remove(atOffsets: $0) }
                Button("Ajouter une étape") {
                    let time = (recipe.steps.last?.time ?? -30) + 30
                    recipe.steps.append(Action(time: min(time, 1199), weight: recipe.water + 50))
                }
                LabeledContent("Eau totale", value: "\(recipe.water) g")
            } header: { Text("Versements") } footer: {
                if !recipe.valid {
                    Text("Indique un nom. Commence par un versement à 00:00. Augmente les temps et les poids cumulés à chaque versement, avant la fin (25 à 1 000 g au total).")
                }
            }
        }.paper().navigationTitle("Recette").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Enregistrer") {
                    if let i = store.book.recipes.firstIndex(where: { $0.id == recipe.id }) { store.book.recipes[i] = recipe }
                    else { store.book.recipes.append(recipe) }
                    store.selected = recipe
                    dismiss()
                }.disabled(!recipe.valid)
            }
        }
    }
}
