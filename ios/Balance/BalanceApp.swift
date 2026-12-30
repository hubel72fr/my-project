import SwiftUI
import SwiftData
import CoreData
import Combine

@Model
final class Notebook {
    @Attribute(.externalStorage) var contents: Data = Data()
    var modified: Date = Date()
    init(contents: Data) { self.contents = contents }
}

@Observable @MainActor
final class Store {
    private let context: ModelContext?
    private var row: Notebook?
    private var loaded = false
    private var lastRevision = Date.distantPast
    var demonstration: Bool { context == nil }
    var error: String?
    var book: Library { didSet { save() } }
    var selected: Recipe
    var coffee: UUID?
    var tab = 0
    var guide = false
    var tasting: Cup?
    var session: Session? {
        didSet {
            if context != nil {
                if let session {
                    UserDefaults.standard.set(try? JSONEncoder().encode(session), forKey: "extraction")
                } else { UserDefaults.standard.removeObject(forKey: "extraction") }
            }
        }
    }

    init(context: ModelContext? = nil) {
        self.context = context
        book = context == nil ? Library.sample : Library()
        selected = Recipe.originals[0]
        do {
            if let context {
                var query = FetchDescriptor<Notebook>(sortBy: [SortDescriptor(\.modified, order: .reverse)])
                query.fetchLimit = 1
                row = try context.fetch(query).first
                if let row {
                    book = try Library.decode(row.contents)
                    lastRevision = row.modified
                }
                if let data = UserDefaults.standard.data(forKey: "extraction"),
                   let saved = try? JSONDecoder().decode(Session.self, from: data), saved.recipe.valid {
                    session = saved
                    guide = true
                }
            }
            resetSelection()
            loaded = true
        } catch { self.error = "Lecture du carnet impossible. Les écritures sont bloquées pour protéger tes données." }
    }

    func resetSelection() {
        selected = book.cups.first?.recipe ?? book.recipes[0]
        let active = book.bags.filter { $0.state == .open }
        coffee = active.first { $0.id == book.cups.first?.bagID }?.id ?? active.first?.id
    }

    // With CloudKit enabled the notebook is one revision. Never replace a running brew.
    func refreshFromCloud() {
        #if BALANCE_ICLOUD
        guard loaded, !guide, let context else { return }
        do {
            var query = FetchDescriptor<Notebook>(sortBy: [SortDescriptor(\.modified, order: .reverse)])
            query.fetchLimit = 1
            guard let newest = try context.fetch(query).first, newest.modified > lastRevision else { return }
            let incoming = try Library.decode(newest.contents)
            loaded = false
            row = newest
            book = incoming
            lastRevision = newest.modified
            loaded = true
            resetSelection()
        } catch { self.error = "Lecture de la version iCloud impossible." }
        #endif
    }

    private func save() {
        guard loaded, let context else { return }
        do {
            let data = try JSONEncoder().encode(book)
            if let row {
                row.contents = data
                row.modified = .now
            } else {
                let fresh = Notebook(contents: data)
                context.insert(fresh)
                row = fresh
            }
            try context.save()
            lastRevision = row?.modified ?? .now
        } catch { self.error = "Échec de l’enregistrement. Vérifie l’espace disponible avant de quitter." }
    }

    func prepare(_ recipe: Recipe, with bag: UUID?) {
        selected = recipe
        coffee = book.bags.first { $0.state == .open && $0.id == bag }?.id
        tab = 0
        guide = true
    }

    func finish() {
        guard let session else { return }
        var copy = book
        let cup = copy.record(session, at: .now)
        book = copy
        self.session = nil
        resetSelection()
        guide = false
        tasting = cup
    }

    func update(_ cup: Cup) {
        if let index = book.cups.firstIndex(where: { $0.id == cup.id }) { book.cups[index] = cup }
    }
}

@main
struct BalanceApp: App {
    @State private var store: Store?
    private let container: ModelContainer?

    init() {
        if ProcessInfo.processInfo.arguments.contains("-demo") {
            container = nil
            _store = State(initialValue: Store())
        } else {
            do {
                #if BALANCE_ICLOUD
                let config = ModelConfiguration(cloudKitDatabase: .automatic)
                #else
                let config = ModelConfiguration(cloudKitDatabase: .none)
                #endif
                let db = try ModelContainer(for: Notebook.self, configurations: config)
                container = db
                _store = State(initialValue: Store(context: db.mainContext))
            } catch { container = nil }
        }
    }
    var body: some Scene {
        WindowGroup {
            if let store { Root(store: store) }
            else { ContentUnavailableView("Carnet indisponible", systemImage: "externaldrive.badge.exclamationmark",
                                          description: Text("Vérifie le stockage de ton iPhone et relance Balance.")) }
        }
    }
}

struct Root: View {
    @Bindable var store: Store
    @State private var pending: Cup?
    var body: some View {
        TabView(selection: $store.tab) {
            NavigationStack { Home() }.tabItem { Label("Préparer", systemImage: "drop") }.tag(0)
            NavigationStack { CollectionView() }.tabItem { Label("Cafés", systemImage: "bag") }.tag(1)
            NavigationStack { Journal() }.tabItem { Label("Journal", systemImage: "book.closed") }.tag(2)
            NavigationStack { SettingsView() }.tabItem { Label("Réglages", systemImage: "gearshape") }.tag(3)
        }
        .fullScreenCover(isPresented: $store.guide, onDismiss: {
            pending = store.tasting
            store.tasting = nil
        }) { Guide().interactiveDismissDisabled() }
        .sheet(item: $pending) { Tasting(cup: $0) }
        .alert("Carnet", isPresented: Binding(get: { store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("Fermer") {}
        } message: { Text(store.error ?? "") }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            store.refreshFromCloud()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange).receive(on: RunLoop.main)) { _ in
            store.refreshFromCloud()
        }
        .environment(store)
        .environment(\.locale, Locale(identifier: "fr_FR"))
        .preferredColorScheme(store.book.theme == "Sombre" ? .dark : store.book.theme == "Clair" ? .light : nil)
        .tint(.pine)
    }
}

#Preview("Découverte") { Root(store: Store()) }
