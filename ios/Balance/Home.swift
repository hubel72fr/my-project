import SwiftUI

struct Home: View {
    @Environment(Store.self) private var store
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var importingRecipe = false
    @State private var edit: Recipe?
    @State private var dose = 15
    @State private var heat = 96
    @State private var grind = 95

    @State private var setting = ""
    private var grinder: Equipment { store.book.equipment[0] }

    private var currentRecipe: Recipe {
        var r = store.selected.scaled(to: dose)
        r.clicks = grind
        r.adapt(to: grinder)
        if grinder.mode == .custom && !setting.isEmpty { r.grindSetting = setting }
        r.temperature = heat
        r.configurePour(using: store.book, bagID: store.coffee)
        return r
    }

    @ViewBuilder
    private func quantities(_ brew: Recipe) -> some View {
        Metric("Café", "\(dose) g")
        Metric("Eau", "\(brew.water) g")
    }

    var body: some View {
        let brew = currentRecipe
        let canBrew = brew.valid
        let quick = store.book.quickStart == true
        let favorites = store.book.favoriteRecipeIDs ?? []
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Wordmark(size: 28).foregroundStyle(Color.pine)
                    if store.demonstration { Text("Démo").captionStyle() }
                    Spacer()
                    Button {
                        var ids = favorites
                        if !ids.insert(brew.id).inserted { ids.remove(brew.id) }
                        store.book.favoriteRecipeIDs = ids
                    } label: {
                        Image(systemName: favorites.contains(brew.id) ? "star.fill" : "star")
                            .foregroundStyle(Color.clay)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(favorites.contains(brew.id) ? "Retirer des recettes favorites" : "Ajouter aux recettes favorites")
                    .sensoryFeedback(.selection, trigger: favorites) { _, _ in store.book.haptics }
                    Menu {
                        Toggle("Accès direct au chrono", isOn: Binding(
                            get: { store.book.quickStart == true },
                            set: { store.book.quickStart = $0 }
                        ))
                        Divider()
                        Button("Importer une recette", systemImage: "doc.on.clipboard") { importingRecipe = true }
                        Button("Créer une recette", systemImage: "plus") { edit = Recipe() }
                        Button("Modifier la recette", systemImage: "pencil") { edit = brew }
                        Button("Dupliquer", systemImage: "doc.on.doc") {
                            var copy = brew
                            copy.id = UUID()
                            copy.name = "Copie de " + copy.name
                            edit = copy
                        }
                        Menu("Copier une recette d’origine", systemImage: "book") {
                            ForEach(Recipe.originals) { original in
                                Button(original.name) {
                                    var copy = original
                                    copy.id = UUID()
                                    copy.name += " · Original"
                                    edit = copy
                                }
                            }
                        }
                    } label: { Image(systemName: "ellipsis.circle").font(.balance(.title2)).frame(width: 44, height: 44) }
                    .accessibilityLabel("Gérer les recettes")
                }
                VStack(spacing: 10) {
                    Text(store.book.cups.first?.recipe.id == store.selected.id ? "Dernière recette" : "Filtre · " + store.book.equipment[2].name).captionStyle()
                    Menu {
                        if let last = store.book.cups.first {
                            Button("Dernière tasse · " + last.recipe.name) { store.selected = last.recipe }
                        }
                        let saved = store.book.recipes
                        if saved.contains(where: { favorites.contains($0.id) }) {
                            Section("Favoris") {
                                ForEach(saved.filter { favorites.contains($0.id) }) { recipe in
                                    Button(recipe.name + " · " + recipe.duration) { store.selected = recipe }
                                }
                            }
                        }
                        ForEach(saved.filter { !favorites.contains($0.id) }) { recipe in
                            Button(recipe.name + " · " + recipe.duration) { store.selected = recipe }
                        }
                    } label: {
                        HStack {
                            Text(store.selected.name).editorial(.largeTitle).multilineTextAlignment(.center)
                            Image(systemName: "chevron.down").font(.balance(.headline))
                        }
                    }
                    .accessibilityHint("Choisir une recette")
                    Button {
                        guard !store.guide, store.session == nil else { return }
                        store.prepare(brew, with: store.coffee)
                    } label: {
                        VStack(spacing: 5) {
                            Illustration(scene: .hero, animateHero: scenePhase == .active && !store.guide && store.tab == 0 && edit == nil)
                                .frame(height: 148)
                                .background { Circle().fill(Color.clay.opacity(0.10)) }
                            Label(quick ? "Accéder au chrono" : "Préparer", systemImage: "play.fill")
                                .font(.balance(.title3))
                                .foregroundStyle(Color.pine)
                                .padding(.top, 5)
                            Text(brew.duration)
                                .font(.balance(.subheadline).monospacedDigit())
                                .foregroundStyle(Color.clay)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(BrewButtonStyle())
                    .accessibilityLabel(quick ? "Accéder au chrono" : "Préparer ce café")
                    .accessibilityValue(brew.duration)
                    .disabled(!canBrew)
                    .opacity(canBrew ? 1 : 0.4)
                    .sensoryFeedback(.impact(weight: .light), trigger: store.guide) { _, active in
                        active && store.book.haptics
                    }
                    if !canBrew {
                        Text("Choisis une autre dose. Les poids de ce plan doivent augmenter à chaque versement et rester sous 1 001 g.")
                            .font(.balance(.footnote)).foregroundStyle(Color.clay)
                    }
                    HStack(spacing: 8) {
                        BagSelection()
                        NavigationLink { BagEditor(bag: Bag()) } label: {
                            Image(systemName: "plus.circle.fill").font(.balance(.title2)).frame(width: 44, height: 44)
                        }.accessibilityLabel("Ajouter un sachet")
                    }
                    .padding(.leading, 14)
                    .padding(.trailing, 4)
                    .background(Color.pine.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
                }
                VStack(alignment: .leading, spacing: 16) {
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
                    layout {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 24) { quantities(brew) }.fixedSize()
                            VStack(alignment: .leading, spacing: 10) { quantities(brew) }
                        }
                        Spacer(minLength: 0)
                        Stepper("Dose de café", value: $dose, in: 5...40)
                            .labelsHidden()
                            .accessibilityValue("\(dose) grammes")
                            .frame(minHeight: 44)
                    }
                    Divider()
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 270 : 124), spacing: 12)], alignment: .leading, spacing: 14) {
                        Metric("Température", "\(heat) °C")
                        Metric("Mouture", brew.grindLabel)
                    }
                }
                .foregroundStyle(Color.pine)
                .padding(18)
                .background(Color.panel, in: RoundedRectangle(cornerRadius: Layout.panelRadius))
                .overlay {
                    RoundedRectangle(cornerRadius: Layout.panelRadius).strokeBorder(Color.pine.opacity(0.10))
                }
                DisclosureGroup("Ajuster les réglages") {
                    VStack(alignment: .leading, spacing: 12) {
                        LabeledContent("Ratio café / eau", value: brew.ratio)
                        Stepper("Eau · \(heat) °C", value: $heat, in: 60...100)
                        if grinder.mode == .k6 {
                            Stepper("\(grind) clics", value: $grind, in: 1...240)
                            Text(grinder.name + " · " + brew.turns).font(.balance(.footnote))
                        } else if grinder.mode == .custom {
                            TextField("Mouture · \(grinder.name)", text: $setting).textFieldStyle(.roundedBorder)
                        }
                    }.padding(.top)
                }
                DisclosureGroup("Plan de versement") {
                    VStack(spacing: 14) { Plan(recipe: brew) }.padding(.top)
                }

                if let bag = store.book.bags.first(where: { $0.id == store.coffee }), bag.remaining < dose {
                    Text("Il reste seulement \(bag.remaining) g. Vérifie ton stock.").foregroundStyle(Color.clay)
                }
            }.padding(.horizontal, Layout.gutter).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .paper().navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .navigationBar)
        .onChange(of: store.selected, initial: true) { _, r in
            dose = r.dose
            heat = r.temperature
            grind = r.clicks
            setting = r.grinderName == grinder.name ? r.grindSetting ?? "" : ""
        }
        .onChange(of: grinder.name) { setting = "" }
        .onChange(of: grinder.mode) { setting = "" }
        .sheet(isPresented: $importingRecipe) { ExchangeView(kind: .recipe) }
        .sheet(item: $edit) { recipe in NavigationStack { RecipeEditor(recipe: recipe) } }
    }
}

private struct BagSelection: View {
    @Environment(Store.self) private var store

    var body: some View {
        let bags = store.book.bags.filter { $0.state == .open }
        let current = bags.first { $0.id == store.coffee }
        Menu {
            Button("Sans sachet") { store.coffee = nil }
            ForEach(bags) { bag in
                Button {
                    store.coffee = bag.id
                } label: {
                    let text = "\(bag.name) · \(bag.remaining) g"
                    if bag.id == current?.id { Label(text, systemImage: "checkmark") }
                    else { Text(text) }
                }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "bag").foregroundStyle(Color.clay)
                Text(current.map { "\($0.name) · \($0.remaining) g" } ?? "Sans sachet · facultatif")
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }.frame(minHeight: Layout.hitTarget).contentShape(Rectangle())
        }
        .accessibilityLabel("Sachet ouvert")
        .accessibilityValue(current.map { "\($0.name), \($0.remaining) grammes" } ?? "Aucun")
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
                let grinder = store.book.equipment[0]
                if grinder.mode == .k6 {
                    Stepper("\(recipe.clicks) clics", value: $recipe.clicks, in: 1...240)
                    Text(recipe.turns).foregroundStyle(.secondary)
                } else if grinder.mode == .custom {
                    TextField("Mouture · \(grinder.name)", text: Binding(
                        get: { recipe.grinderName == grinder.name ? recipe.grindSetting ?? "" : grinder.defaultSetting },
                        set: { recipe.grinderName = grinder.name; recipe.grindSetting = $0 }
                    ))
                }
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
                                                             set: { step.weight = $0 ? nil : 50; step.seconds = nil }))
                        if step.weight != nil {
                            if let index = recipe.steps.firstIndex(where: { $0.id == step.id }),
                               let pour = recipe.pour(at: index) {
                                Stepper("Durée · \(step.seconds ?? pour.seconds) s", value: Binding(
                                    get: { step.seconds ?? pour.seconds }, set: { step.seconds = $0 }
                                ), in: 1...1200)
                                Stepper("Bec · \(pour.height) cm", value: Binding(
                                    get: { pour.height }, set: { step.height = $0 }
                                ), in: 1...20)
                                Picker("Trajectoire", selection: Binding(
                                    get: { pour.route }, set: { step.route = $0 }
                                )) {
                                    ForEach(PourRoute.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                                }
                                Text("Cible · \(pour.flow)").foregroundStyle(Color.pine)
                                Button("Revenir aux repères automatiques") {
                                    step.seconds = nil
                                    step.height = nil
                                    step.route = nil
                                }.buttonStyle(.borderless)
                            }
                            LabeledContent("Cumul (g)") {
                                TextField("Grammes", value: Binding(
                                    get: { step.weight ?? 0 },
                                    set: { step.weight = $0 }
                                ), format: .number.grouping(.never))
                                    .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                            }
                        }
                    }
                }.onDelete { recipe.steps.remove(atOffsets: $0) }
                Button("Ajouter une étape") {
                    let start = min((recipe.steps.last?.time ?? -30) + 30, 1199)
                    let next = min(1000, max(0, min(1000, recipe.water)) + 50)
                    recipe.steps.append(Action(time: start, weight: next))
                    if start >= recipe.finish {
                        recipe.finish = min(1200, start + 30)
                        recipe.latest = max(recipe.latest, recipe.finish)
                    }
                }.disabled((recipe.steps.last?.time ?? -1) >= 1199)
                LabeledContent("Eau totale", value: "\(recipe.water) g")
            } header: { Text("Versements") } footer: {
                if !recipe.valid {
                    Text("Chaque versement doit finir avant ou au début du geste suivant. Indique un nom. Commence par un versement à 00:00. Augmente les temps et les poids cumulés à chaque versement, avant la fin (25 à 1 000 g au total).")
                }
            }
        }.scrollDismissesKeyboard(.immediately).paper().navigationTitle("Recette").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Enregistrer") {
                    recipe.adapt(to: store.book.equipment[0])
                    if let i = store.book.recipes.firstIndex(where: { $0.id == recipe.id }) { store.book.recipes[i] = recipe }
                    else { store.book.recipes.append(recipe) }
                    store.selected = recipe
                    dismiss()
                }.disabled(!recipe.valid)
            }
        }
    }
}


private struct BrewButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.76 : 1)
            .animation(reduced ? nil : .spring(duration: 0.25, bounce: 0.22), value: configuration.isPressed)
    }
}

#Preview("Accueil interactif") {
    NavigationStack { Home() }.environment(Store()).tint(.pine)
}
