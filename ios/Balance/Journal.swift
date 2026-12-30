import SwiftUI
import Charts

struct Journal: View {
    @Environment(Store.self) private var store
    @State private var query = ""
    @State private var filter = "Toutes"
    @State private var recipe = ""
    @State private var coffee = ""
    private var results: [Cup] {
        store.book.cups.filter { cup in
            let text = ([cup.coffee, cup.recipe.name, cup.notes] + cup.flavors.sorted()).joined(separator: " ")
            return (query.isEmpty || text.localizedStandardContains(query))
                && (filter == "Toutes" || (filter == "Favoris" && cup.favorite) || (filter == "À noter" && cup.rating == 0))
                && (coffee.isEmpty || coffee == cup.coffee) && (recipe.isEmpty || recipe == cup.recipe.name)
        }.sorted { $0.date > $1.date }
    }
    var body: some View {
        let cups = results
        List {
            Section {
                Picker("Extractions", selection: $filter) {
                    ForEach(["Toutes","Favoris","À noter"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented)
                HStack {
                    picker("Cafés", store.book.cups.map(\.coffee), $coffee)
                    Spacer()
                    picker("Recettes", store.book.cups.map(\.recipe.name), $recipe)
                }
            }.listRowBackground(Color.clear)
            if cups.isEmpty {
                ContentUnavailableView("Aucune tasse", systemImage: "book.closed",
                                       description: Text("Termine une extraction ou vérifie tes filtres."))
            }
            Trend(cups: cups)
            let groups = Dictionary(grouping: cups.filter { $0.rating > 0 }, by: { $0.recipe.name })
            if groups.count > 1 {
                Section("Par recette · moyenne sur 5") {
                    ForEach(groups.keys.sorted(), id: \.self) { name in
                        let group = groups[name] ?? []
                        let mean = Double(group.reduce(0) { $0 + $1.rating }) / Double(max(1,group.count))
                        LabeledContent("\(name) · \(group.count) tasse(s)") {
                            Text(mean, format: .number.precision(.fractionLength(1)))
                        }
                    }
                }
            }
            ForEach(cups) { cup in
                CupLink(cup: cup)
                    .swipeActions {
                        Button(cup.favorite ? "Retirer" : "Favori", systemImage: cup.favorite ? "heart.slash" : "heart") {
                            var copy = cup
                            copy.favorite.toggle()
                            store.update(copy)
                        }.tint(.clay)
                    }
            }
        }.paper().navigationTitle("Journal").searchable(text: $query, prompt: "Café, recette, arôme…")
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
                }.chartYScale(domain: 0...5).frame(height: 130).padding(.vertical, 8)
            }
        }
    }
}

struct CupLink: View {
    let cup: Cup
    var body: some View {
        NavigationLink { CupDetail(id: cup.id) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(cup.date, style: .date).font(.caption).foregroundStyle(.secondary)
                    Text(cup.coffee.isEmpty ? cup.recipe.name : cup.coffee).editorial(.title3)
                    Text("\(cup.recipe.name) · \(cup.recipe.clicks) clics").font(.footnote)
                }
                Spacer()
                if cup.favorite { Image(systemName: "heart.fill").foregroundStyle(Color.clay).accessibilityLabel("Favori") }
                Text(cup.rating == 0 ? "À noter" : "\(cup.rating)/5").font(.subheadline.bold())
            }.padding(.vertical, 6)
        }
    }
}

struct CupDetail: View {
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
                    Text("\(r.clicks) clics · " + r.turns)
                    LabeledContent("Durée réelle", value: clock(cup.elapsed))
                    DisclosureGroup("Versements") { Plan(recipe: r) }
                }
                Section("En tasse") {
                    ForEach(Cup.criteria.indices, id: \.self) { i in
                        if cup.scores[i] > 0 { LabeledContent(Cup.criteria[i], value: "\(cup.scores[i])/5") }
                    }
                    if !cup.flavors.isEmpty { Text(cup.flavors.sorted().joined(separator: " · ")) }
                    if !cup.notes.isEmpty { Text(cup.notes) }
                    Button("Modifier la dégustation") { draft = cup }
                }
                Section("Prochaine tasse") {
                    Text(cup.advice.text)
                    if cup.advice.change != 0 {
                        Button("Essayer à \(cup.suggestion.clicks) clics") { store.prepare(cup.suggestion, with: cup.bagID) }
                    }
                    Button("Refaire à l’identique") { store.prepare(r, with: cup.bagID) }
                }
            }.paper().navigationTitle(cup.coffee.isEmpty ? "Extraction" : cup.coffee)
            .toolbar {
                Button("Favori", systemImage: cup.favorite ? "heart.fill" : "heart") {
                    var copy = cup
                    copy.favorite.toggle()
                    store.update(copy)
                }
            }
            .sheet(item: $draft) { Tasting(cup: $0) }
        }
    }
}

struct Tasting: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var cup: Cup
    var body: some View {
        NavigationStack {
            Form {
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
                Section("Sensations et arômes") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 124))], alignment: .leading) {
                        ForEach(Cup.palette, id: \.self) { flavor in
                            let selected = cup.flavors.contains(flavor)
                            Button {
                                if selected { cup.flavors.remove(flavor) } else { cup.flavors.insert(flavor) }
                            } label: {
                                Label(flavor, systemImage: selected ? "checkmark.circle.fill" : "circle")
                                    .frame(minHeight: 40)
                            }.buttonStyle(.borderless).accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                    TextField("Tes impressions", text: $cup.notes, axis: .vertical).lineLimit(3...8)
                }
                Section("À essayer") { Text(cup.advice.text) }
            }.paper().navigationTitle("Dégustation")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Plus tard") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Enregistrer") { store.update(cup); dismiss() } }
            }
        }
    }
}
