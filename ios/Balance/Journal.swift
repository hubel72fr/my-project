import SwiftUI
import Charts

struct Journal: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(Store.self) private var store
    @State private var deletion: Cup?
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var query = ""
    @State private var filter = "Toutes"
    @State private var recipe = ""
    @State private var coffee = ""
    private var results: [Cup] {
        store.book.cups.filter { cup in
            guard (filter == "Toutes" || (filter == "Favoris" && cup.favorite) || (filter == "À noter" && cup.rating == 0)),
                  coffee.isEmpty || coffee == cup.coffee,
                  recipe.isEmpty || recipe == cup.recipe.name else { return false }
            guard !query.isEmpty else { return true }
            let text = ([cup.coffee, cup.recipe.name, cup.notes] + cup.flavors.sorted()).joined(separator: " ")
            return text.localizedStandardContains(query)
        }.sorted { $0.date > $1.date }
    }
    var body: some View {
        let cups = results
        List {
            Section {
                Picker("Extractions", selection: $filter) {
                    ForEach(["Toutes","Favoris","À noter"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented)
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
                layout {
                    picker("Cafés", store.book.cups.map(\.coffee), $coffee)
                    if !typeSize.isAccessibilitySize { Spacer() }
                    picker("Recettes", store.book.cups.map(\.recipe.name), $recipe)
                }
            }.listRowBackground(Color.clear)
            if cups.isEmpty {
                ContentUnavailableView("Aucune tasse", systemImage: "book.closed",
                                       description: Text(store.book.cups.isEmpty ? "Termine une extraction pour retrouver ta première tasse ici." : "Aucune tasse ne correspond à ces critères."))
                if !query.isEmpty || filter != "Toutes" || !coffee.isEmpty || !recipe.isEmpty {
                    Button("Effacer la recherche et les filtres") {
                        query = ""
                        filter = "Toutes"
                        coffee = ""
                        recipe = ""
                    }
                }
            }
            Trend(cups: cups)
            let groups = Dictionary(grouping: cups.filter { $0.rating > 0 }, by: { $0.recipe.name })
            if groups.count > 1 {
                Section("Par recette · moyenne sur 5") {
                    ForEach(groups.keys.sorted(), id: \.self) { name in
                        let group = groups[name] ?? []
                        let mean = Double(group.reduce(0) { $0 + $1.rating }) / Double(max(1,group.count))
                        LabeledContent("\(name) · \(group.count) \(group.count == 1 ? "tasse" : "tasses")") {
                            Text(mean, format: .number.precision(.fractionLength(1)))
                        }
                    }
                }
            }
            ForEach(cups) { cup in
                CupLink(cup: cup)
                    .accessibilityIdentifier("journalCup")
                    .listRowBackground(Color.panel)
                    .swipeActions(allowsFullSwipe: false) {
                        Button("Supprimer", systemImage: "trash") {
                            deletion = cup
                        }.tint(.red)
                        Button(cup.favorite ? "Retirer" : "Favori", systemImage: cup.favorite ? "heart.slash" : "heart") {
                            var copy = cup
                            copy.favorite.toggle()
                            store.update(copy)
                        }.tint(.clay)
                    }
            }
        }.paper().animation(reduced ? nil : .easeInOut(duration: 0.2), value: filter)
        .modifier(DeleteCupDialog(selection: $deletion))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    IntelligenceView()
                } label: {
                    Label("Apple Intelligence", systemImage: "sparkles")
                        .labelStyle(.titleAndIcon)
                }
            }
        }
        .navigationTitle("Journal").searchable(text: $query, prompt: "Café, recette, arôme…")
    }

    private func picker(_ label: String, _ values: [String], _ selection: Binding<String>) -> some View {
        Picker(label, selection: selection) {
            Text(label).tag("")
            ForEach(Set(values).sorted().filter { !$0.isEmpty }, id: \.self) { Text($0).tag($0) }
        }.labelsHidden().accessibilityLabel(label)
    }
}

struct Trend: View {
    let cups: [Cup]
    var body: some View {
        let points = cups.filter { $0.rating > 0 }.sorted { $0.date < $1.date }
        if points.count > 1 {
            Section("Dégustations · note sur 5") {
                Chart(points) { cup in
                    LineMark(x: .value("Date", cup.date), y: .value("Note", cup.rating))
                        .foregroundStyle(Color.pine)
                    PointMark(x: .value("Date", cup.date), y: .value("Note", cup.rating))
                        .foregroundStyle(Color.clay)
                }.chartYScale(domain: 0...5).frame(height: 130).padding(.vertical, 12).listRowBackground(Color.panel)
            }
        }
    }
}

struct CupLink: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let cup: Cup
    var body: some View {
        NavigationLink { CupDetail(id: cup.id) } label: {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout())
            layout {
                VStack(alignment: .leading, spacing: 5) {
                    Text(cup.date, style: .date).captionStyle()
                    Text(cup.coffee.isEmpty ? cup.recipe.name : cup.coffee).editorial(.title3).foregroundStyle(Color.pine)
                    Text(cup.coffee.isEmpty ? cup.recipe.grindLabel : "\(cup.recipe.name) · \(cup.recipe.grindLabel)").font(.balance(.footnote))
                }
                if !typeSize.isAccessibilitySize { Spacer() }
                if cup.favorite { Image(systemName: "heart.fill").foregroundStyle(Color.clay).accessibilityLabel("Favori") }
                Text(cup.rating == 0 ? "À noter" : "\(cup.rating)/5").font(.balance(.subheadline))
                    .foregroundStyle(Color.pine).padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Color.pine.opacity(0.09), in: Capsule())
                    .accessibilityLabel(cup.rating == 0 ? "À noter" : "Note de \(cup.rating) sur 5")
            }.padding(.vertical, 6)
        }
    }
}

private struct DeleteCupDialog: ViewModifier {
    @Environment(Store.self) private var store
    @Binding var selection: Cup?
    var onDelete: () -> Void = {}

    func body(content: Content) -> some View {
        content.alert("Supprimer cette tasse du journal ?", isPresented: Binding(
            get: { selection != nil },
            set: { if !$0 { selection = nil } }
        ), presenting: selection) { cup in
            Button("Supprimer la tasse", role: .destructive) {
                store.book.cups.removeAll { $0.id == cup.id }
                onDelete()
            }
            Button("Annuler", role: .cancel) {}
        } message: { cup in
            Text("\(cup.coffee.isEmpty ? cup.recipe.name : cup.coffee) · \(cup.date.formatted())\nLes notes seront supprimées. La recette et le stock restent inchangés.")
        }
    }
}

struct CupDetail: View {
    @Environment(\.dismiss) private var dismiss
    @State private var deletion: Cup?
    let id: UUID
    @Environment(Store.self) private var store
    @State private var draft: Cup?

    var body: some View {
        if let cup = store.book.cups.first(where: { $0.id == id }) {
            let r = cup.recipe
            List {
                Section(r.name) {
                    Text(cup.date, style: .date)
                    Text("\(r.dose) g de café · \(r.water) g d’eau · \(r.temperature) °C")
                    Text([r.grinderName, r.grindLabel, r.grindSetting == nil ? r.turns : nil].compactMap { $0 }.joined(separator: " · "))
                    LabeledContent("Durée réelle", value: clock(cup.elapsed))
                    LabeledContent("Eau utilisée", value: cup.waterSource ?? "Non renseignée")
                    DisclosureGroup("Versements") { Plan(recipe: r) }
                }
                if let bed = cup.bed {
                    Section("Lit de café") {
                        HStack { BedDrawing(bed: bed).frame(width: 70, height: 54); Text(bed.rawValue) }
                    }
                }
                if let observed = cup.observed, !observed.isEmpty {
                    Section("Versements renseignés") {
                        ForEach(r.steps) { step in
                            if let entry = observed[step.id] {
                                Text("\(clock(step.time)) · \(entry.summary)")
                            }
                        }
                    }
                }
                if store.book.cups.count > 1 {
                    NavigationLink("Comparer deux tasses") { CupComparison(cup: cup) }
                }
                NavigationLink("Tester une variante") { TrialView(cup: cup) }
                Section("En tasse") {
                    ForEach(Cup.criteria.indices, id: \.self) { i in
                        if cup.scores[i] > 0 { LabeledContent(Cup.criteria[i], value: "\(cup.scores[i])/5") }
                    }
                    if !cup.flavors.isEmpty { Text(cup.flavors.sorted().joined(separator: " · ")) }
                    if !cup.notes.isEmpty { Text(cup.notes) }
                    Button("Modifier la dégustation") { draft = cup }
                }
                if let review = BagReview(history: store.book.cups, bagID: cup.bagID) {
                    BagCoach(review: review)
                }
                Section("Prochaine tasse") {
                    Text(cup.advice.text)
                    if cup.advice.change != 0 && store.book.equipment[0].mode == .k6 {
                        Button("Essayer à \(cup.suggestion.clicks) clics") { store.prepare(cup.suggestion, with: cup.bagID) }
                    }
                    Button("Refaire cette recette") { store.prepare(r, with: cup.bagID) }
                }
                Section {
                    Button("Supprimer cette tasse", systemImage: "trash", role: .destructive) {
                        deletion = cup
                    }
                }
            }.paper().navigationTitle(cup.coffee.isEmpty ? "Extraction" : cup.coffee)
            .toolbar {
                Button(cup.favorite ? "Retirer des favoris" : "Ajouter aux favoris", systemImage: cup.favorite ? "heart.fill" : "heart") {
                    var copy = cup
                    copy.favorite.toggle()
                    store.update(copy)
                }
            }
            .modifier(DeleteCupDialog(selection: $deletion) { dismiss() })
            .sheet(item: $draft) { Tasting(cup: $0) }
        }
    }
}

struct Tasting: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var cup: Cup
    var body: some View {
        NavigationStack {
            Form {
                WaterSelection(water: $cup.waterSource, saved: store.book.customWaters ?? [])
                Section {
                    Toggle("Favori", isOn: $cup.favorite)
                    ForEach(Cup.criteria.indices, id: \.self) { i in
                        Picker(Cup.criteria[i], selection: $cup.scores[i]) {
                            Text("Sans note").tag(0)
                            ForEach(1...5, id: \.self) { n in Text("\(n) / 5").tag(n) }
                        }
                    }
                } header: { Text(cup.recipe.name) } footer: {
                    Text("Notes facultatives. Pour les sensations, 1 signifie discrète et 5 très marquée.")
                }
                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 250 : 126))], spacing: 12) {
                        ForEach(Bed.allCases, id: \.self) { bed in
                            Button {
                                cup.bed = cup.bed == bed ? nil : bed
                            } label: {
                                VStack {
                                    BedDrawing(bed: bed).frame(height: 64)
                                    Text(bed.rawValue).font(.balance(.footnote))
                                }
                                .frame(maxWidth: .infinity, minHeight: 100)
                                .background(Color.pine.opacity(cup.bed == bed ? 0.13 : 0.03), in: RoundedRectangle(cornerRadius: 16))
                                .overlay(alignment: .topTrailing) {
                                    if cup.bed == bed { Image(systemName: "checkmark.circle.fill").padding(5) }
                                }
                            }.buttonStyle(.borderless).accessibilityAddTraits(cup.bed == bed ? .isSelected : [])
                        }
                    }
                } header: { Text("Lit de café · facultatif") } footer: {
                    Text("Observe la mouture après égouttage. L’aspect seul ne suffit pas pour juger l’extraction.")
                }
                Section("Sensations et arômes") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 250 : 124))], alignment: .leading) {
                        ForEach(Cup.palette, id: \.self) { flavor in
                            let selected = cup.flavors.contains(flavor)
                            Button {
                                if selected { cup.flavors.remove(flavor) } else { cup.flavors.insert(flavor) }
                            } label: {
                                Label(["Acide": "Trop acide", "Amer": "Trop amer", "Faible": "Trop léger"][flavor] ?? flavor, systemImage: selected ? "checkmark.circle.fill" : "circle")
                                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }.buttonStyle(.borderless).accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                    TextField("Tes impressions", text: $cup.notes, axis: .vertical).lineLimit(3...8)
                }
                if let review = BagReview(history: store.book.cups, bagID: cup.bagID, draft: cup) {
                    BagCoach(review: review)
                } else {
                    Section("À essayer") { Text(cup.advice.text) }
                }
                Section {
                    DisclosureGroup("Mes versements réels") {
                        ForEach(cup.recipe.steps.filter { $0.weight != nil }) { step in
                            RecordedPourEditor(step: step, cup: $cup)
                        }
                    }
                } footer: {
                    if cup.observed?.values.contains(where: { !$0.valid }) == true {
                        Text("Corrige les mesures hors limites dans « Mes versements réels » avant d’enregistrer.").foregroundStyle(Color.clay)
                    }
                    Text("Facultatif. Indique les quantités ajoutées et les durées observées sur ta balance. Le débit moyen est calculé à partir de tes saisies.")
                }
            }.paper().scrollDismissesKeyboard(.interactively).navigationTitle("Dégustation")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Plus tard") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") { store.update(cup); dismiss() }
                        .disabled(cup.observed?.values.contains { !$0.valid } == true)
                }
            }
        }
    }
}


private struct BedDrawing: View {
    let bed: Bed
    var body: some View {
        Canvas { g, size in
            let scale = min(size.width / 100, size.height / 74)
            g.translateBy(x: size.width / 2, y: size.height / 2)
            g.scaleBy(x: scale, y: scale * 0.76)
            func disk(_ radius: Double) -> Path {
                Path(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2))
            }
            g.fill(disk(46), with: .color(.parchment))
            g.stroke(disk(46), with: .color(.pine), lineWidth: 1.6)
            let coffee = Color(red: 0.43, green: 0.24, blue: 0.15)
            g.fill(disk(35), with: .color(coffee))
            if bed == .crater {
                g.fill(disk(17), with: .radialGradient(Gradient(colors: [.black.opacity(0.8), coffee]), center: .zero, startRadius: 2, endRadius: 17))
            }
            if bed == .muddy {
                for y in [-12, 0, 12] {
                    g.stroke(Path(ellipseIn: CGRect(x: -22, y: y, width: 42, height: 6)), with: .color(.white.opacity(0.28)), lineWidth: 1.4)
                }
                return
            }
            for i in 1...220 {
                let angle = Double(i) * 2.4
                let radius = sqrt(Double(i) / 220) * (bed == .walls ? 43 : 33)
                if bed == .crater && radius < 13 { continue }
                let x = cos(angle) * radius
                let y = sin(angle) * radius
                let dot: Double = bed == .walls && radius > 34 ? 4 : 2
                let dark = bed == .uneven ? sin(x / 8) + cos(y / 6) > 0 : i.isMultiple(of: 3)
                let color = radius > 34 ? coffee : (dark ? Color.black.opacity(0.38) : .white.opacity(0.25))
                g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: dot, height: dot)), with: .color(color))
            }
        }.accessibilityHidden(true)
    }
}

private struct RecordedPourEditor: View {
    let step: Action
    @Binding var cup: Cup
    private func field<T>(_ key: WritableKeyPath<ObservedPour, T>) -> Binding<T> {
        Binding {
            (cup.observed?[step.id] ?? ObservedPour())[keyPath: key]
        } set: { value in
            var entries = cup.observed ?? [:]
            var item = entries[step.id] ?? ObservedPour()
            item[keyPath: key] = value
            entries[step.id] = item == ObservedPour() ? nil : item
            cup.observed = entries
        }
    }
    var body: some View {
        DisclosureGroup("Départ prévu · " + clock(step.time)) {
            number("Eau ajoutée (g)", \.grams)
            number("Durée (s)", \.seconds)
            number("Hauteur (cm)", \.height)
            Picker("Trajet", selection: field(\.route)) {
                Text("Non renseigné").tag(nil as PourRoute?)
                ForEach(PourRoute.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
            }
            if let entry = cup.observed?[step.id] {
                if entry.valid {
                    Text(entry.summary).font(.balance(.footnote))
                } else {
                    Text("Entre une valeur de 1 à 5 000 ou laisse le champ vide.").foregroundStyle(Color.clay)
                }
            }
        }
    }

    private func number(_ title: String, _ key: WritableKeyPath<ObservedPour, Int?>) -> some View {
        let binding = field(key)
        return LabeledContent(title) {
            TextField("—", value: binding, format: .number)
                .keyboardType(.numberPad)
                .accessibilityLabel(title)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct CupComparison: View {
    @Environment(Store.self) private var store
    let cup: Cup
    @State private var otherID: UUID?
    var body: some View {
        let others = store.book.cups.filter { $0.id != cup.id }
        let other = others.first { $0.id == otherID } ?? others.first
        List {
            Picker("Comparer avec", selection: Binding(get: { other?.id }, set: { otherID = $0 })) {
                ForEach(others) { item in
                    Text("\(item.coffee.isEmpty ? item.recipe.name : item.coffee) · \(item.date.formatted())").tag(Optional(item.id))
                }
            }
            if let other {
                ComparisonSummary(first: cup, second: other)
                ForEach([cup, other]) { item in
                    Section((item.id == cup.id ? "A · " : "B · ") + item.date.formatted()) {
                        Text([item.coffee, item.recipe.name, item.recipe.brewer, item.recipe.kettle].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        Text("\(item.recipe.dose) g / \(item.recipe.water) g · \(item.recipe.temperature) °C · \(item.recipe.grindLabel)")
                        LabeledContent("Eau utilisée", value: item.waterSource ?? "Non renseignée")
                        Text("Durée réelle · \(clock(item.elapsed))")
                        ForEach(item.recipe.steps) { step in
                            if let index = item.recipe.steps.firstIndex(where: { $0.id == step.id }),
                               let plan = item.recipe.pour(at: index) {
                                Text("\(clock(step.time)) · cible \(plan.flow) · \(plan.height) cm · \(plan.route.rawValue)")
                                if let entry = item.observed?[step.id] { Text("Observé · " + entry.summary).foregroundStyle(Color.clay) }
                            }
                        }
                        if let bed = item.bed { Text(bed.rawValue) }
                        if !item.flavors.isEmpty { Text(item.flavors.sorted().joined(separator: " · ")) }
                        if !item.notes.isEmpty { Text(item.notes) }
                        if item.rating > 0 { Text("Note · \(item.rating)/5") }
                    }
                }
            }
        }.paper().navigationTitle("Comparer")
    }
}

private struct ComparisonSummary: View {
    let first: Cup
    let second: Cup

    var body: some View {
        Section("Comparaison rapide") {
            Text("A · \(first.coffee.isEmpty ? first.recipe.name : first.coffee) · \(first.date.formatted())")
            Text("B · \(second.coffee.isEmpty ? second.recipe.name : second.coffee) · \(second.date.formatted())")
            pair("Note", score(first), score(second))
            pair("Durée réelle", clock(first.elapsed), clock(second.elapsed))
            pair("Température", "\(first.recipe.temperature) °C", "\(second.recipe.temperature) °C")
            pair("Mouture", first.recipe.grindLabel, second.recipe.grindLabel)
            pair("Café et eau", "\(first.recipe.dose) g / \(first.recipe.water) g", "\(second.recipe.dose) g / \(second.recipe.water) g")
        }.listRowBackground(Color.panel)
    }

    private func score(_ cup: Cup) -> String {
        cup.rating == 0 ? "Sans note" : "\(cup.rating)/5"
    }

    private func pair(_ name: LocalizedStringKey, _ a: String, _ b: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(name).font(.balance(.footnote)).foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) {
                    Text("A · \(a)")
                    Text("B · \(b)")
                }.fixedSize()
                VStack(alignment: .leading) {
                    Text("A · \(a)")
                    Text("B · \(b)")
                }
            }.foregroundStyle(Color.pine).monospacedDigit()
        }.accessibilityElement(children: .combine)
    }
}

private struct TrialView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let cup: Cup
    @State private var parameter = 0
    @State private var change = 1
    @State private var index = 0
    var body: some View {
        let base = cup.recipe
        let plan = base.pour(at: index)
        Form {
            Picker("Paramètre", selection: $parameter) {
                Text("Température").tag(0)
                Text("Hauteur du bec").tag(1)
                Text("Durée du versement").tag(2)
            }
            if parameter != 0 {
                Picker("Versement", selection: $index) {
                    ForEach(base.steps.indices, id: \.self) { i in
                        if base.steps[i].weight != nil { Text(clock(base.steps[i].time)).tag(i) }
                    }
                }
            }
            let initial = parameter == 0 ? base.temperature : (parameter == 1 ? plan?.height ?? 0 : plan?.seconds ?? 0)
            let unit = ["°C", "cm", "s"][parameter]
            Stepper("\(initial) → \(initial + change) \(unit)", value: $change, in: -10...10)
            if let plan, parameter == 2, initial + change > 0 {
                Text("Nouveau débit cible · \((Double(plan.amount) / Double(initial + change)).formatted(.number.precision(.fractionLength(1)))) g/s")
            }
            Text("Pars des cibles de cette tasse. Utilise le même café et le même matériel. Modifier la durée change aussi le débit à quantité égale.")
            if !variant.valid {
                Text("Ce réglage dépasse les limites de la recette. Réduis l’écart.").foregroundStyle(Color.clay)
            } else if change == 0 {
                Text("Choisis une valeur différente pour tester une variante.")
            }
            Button("Préparer cette variante") {
                store.prepare(variant, with: cup.bagID)
                dismiss()
            }.disabled(!variant.valid || change == 0)
        }.paper().navigationTitle("Un seul changement")
    }
    private var variant: Recipe {
        var result = cup.recipe
        // Freeze the original targets even if the current equipment or roast has changed.
        for i in result.steps.indices {
            guard let plan = cup.recipe.pour(at: i) else { continue }
            result.steps[i].seconds = plan.seconds
            result.steps[i].height = plan.height
            result.steps[i].route = plan.route
        }
        if parameter == 0 { result.temperature += change }
        else if let plan = result.pour(at: index) {
            if parameter == 1 { result.steps[index].height = plan.height + change }
            else { result.steps[index].seconds = plan.seconds + change }
        }
        return result
    }
}


private struct WaterSelection: View {
    @Binding var water: String?
    let saved: [String]
    @State private var adding = false
    @State private var name = ""

    var body: some View {
        Section {
            Picker("Eau utilisée", selection: $water) {
                Text("Non renseignée").tag(nil as String?)
                ForEach(BrewingWater.choices(saved + [water ?? ""]), id: \.self) { source in
                    Text(source).tag(Optional(source))
                }
            }
            Button("Ajouter mon eau", systemImage: "plus") {
                name = ""
                adding = true
            }
            .alert("Ajouter une eau", isPresented: $adding) {
                TextField("Nom ou source", text: $name)
                Button("Annuler", role: .cancel) {}
                Button("Choisir") {
                    let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    water = BrewingWater.choices(saved + [clean]).first {
                        $0.compare(clean, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                    }
                }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } message: {
                Text("Cette eau sera disponible pour les prochaines tasses après enregistrement.")
            }
        }
    }
}


private struct IntelligenceView: View {
    @Environment(Store.self) private var store
    @State private var selectedID: UUID?

    var body: some View {
        let book = store.book
        let bags = book.bags
        let latest = book.cups.first { $0.rating > 0 && $0.bagID != nil }?.bagID
        let bag = bags.first { $0.id == (selectedID ?? latest) } ?? bags.first
        List {
            if let bag {
                let rated = book.cups.filter { $0.bagID == bag.id && $0.rating > 0 }.sorted { $0.date > $1.date }
                Section {
                    Picker("Sachet", selection: Binding(get: { bag.id }, set: { selectedID = $0 })) {
                        ForEach(bags) { item in Text(item.name).tag(item.id) }
                    }
                }
                if let review = BagReview(history: rated, bagID: bag.id) {
                    BagCoach(review: review).id(bag.id)
                    if let trial = review.trial, bag.state == .open, bag.remaining >= trial.dose {
                        Button("Essayer à \(trial.temperature) °C") { store.prepare(trial, with: bag.id) }
                    }
                } else {
                    Section("Tes notes · \(rated.count)/3") {
                        ProgressView(value: Double(rated.count), total: 3)
                        Text("Ouvre une tasse ci-dessous et touche « Modifier la dégustation ». Donne une note d’ensemble sur 5 et indique ce qui te plaît ou te gêne.")
                    }
                }
                Section("Dégustations · plus récente en premier") {
                    ForEach(rated.prefix(3)) { cup in CupLink(cup: cup) }
                    if rated.count < 3 {
                        ForEach(book.cups.filter { $0.bagID == bag.id && $0.rating == 0 }) { cup in CupLink(cup: cup) }
                    }
                    if !book.cups.contains(where: { $0.bagID == bag.id }) {
                        Text("Choisis ce sachet dans Préparer avant de lancer ton café.")
                    }
                }
            } else {
                ContentUnavailableView("Ajoute ton premier sachet", systemImage: "bag",
                    description: Text("Dans Cafés, ajoute un sachet puis sélectionne-le pour tes trois prochaines dégustations."))
            }
        }.paper().navigationTitle("Apple Intelligence").navigationBarTitleDisplayMode(.inline)
    }
}
