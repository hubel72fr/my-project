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
    private(set) var loaded = false
    private let defaults: UserDefaults
    private var lastRevision = Date.distantPast
    var hasNotebook: Bool { row != nil }
    var demonstration: Bool { context == nil }
    var error: String?
    private var notebook: Library
    var book: Library {
        get { notebook }
        set { _ = commit(newValue) }
    }
    var selected: Recipe
    var coffee: UUID?
    var tab = 0
    var guide = false
    var tasting: Cup?
    var session: Session? {
        didSet {
            if context != nil {
                if let session {
                    do {
                        defaults.set(try JSONEncoder().encode(session), forKey: "extraction")
                    } catch {
                        self.error = "Le chrono fonctionne, mais sa reprise après fermeture n’a pas pu être enregistrée."
                    }
                } else { defaults.removeObject(forKey: "extraction") }
            }
        }
    }

    init(context: ModelContext? = nil, defaults: UserDefaults = .standard) {
        self.context = context
        self.defaults = defaults
        self.folder = context == nil ? nil : defaults.data(forKey: "backupFolder")
        self.lastBackup = context == nil ? nil : defaults.object(forKey: "backupDate") as? Date
        notebook = context == nil ? Library.sample : Library()
        selected = Recipe.originals[0]
        do {
            if let context {
                var query = FetchDescriptor<Notebook>(sortBy: [SortDescriptor(\.modified, order: .reverse)])
                query.fetchLimit = 1
                row = try context.fetch(query).first
                if let row {
                    notebook = try Library.decode(row.contents)
                    lastRevision = row.modified
                }
                if let data = defaults.data(forKey: "extraction") {
                    if let saved = try? JSONDecoder().decode(Session.self, from: data), saved.recipe.valid {
                        // A termination between the database commit and clearing the timer must
                        // never reopen an extraction or debit the same dose twice.
                        if notebook.cups.contains(where: { $0.id == saved.id }) {
                            defaults.removeObject(forKey: "extraction")
                        } else {
                            session = saved
                            guide = true
                        }
                    } else {
                        defaults.removeObject(forKey: "extraction")
                        error = "Le chrono interrompu est illisible. Ton carnet reste disponible."
                    }
                }
            }
            resetSelection()
            loaded = true
            if folder != nil, let row, row.modified > (lastBackup ?? .distantPast) {
                backUp(row.contents)
            }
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
            notebook = incoming
            lastRevision = newest.modified
            loaded = true
            resetSelection()
        } catch { self.error = "Lecture de la version iCloud impossible." }
        #endif
    }

    private var folder: Data?
    private var backupTask: Task<Void, Never>?
    var hasBackupFolder: Bool { folder != nil }
    var lastBackup: Date?
    var backupProblem: String?

    func chooseFolder(_ url: URL) throws {
        guard url.startAccessingSecurityScopedResource() else { throw CocoaError(.fileWriteNoPermission) }
        defer { url.stopAccessingSecurityScopedResource() }
        let bookmark = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        stopBackup()
        folder = bookmark
        defaults.set(bookmark, forKey: "backupFolder")
        backUp()
    }

    func stopBackup() {
        backupTask?.cancel()
        folder = nil
        lastBackup = nil
        backupProblem = nil
        defaults.removeObject(forKey: "backupFolder")
        defaults.removeObject(forKey: "backupDate")
    }

    func backUp(_ snapshot: Data? = nil) {
        guard loaded, !demonstration, let folder else { return }
        let defaults = self.defaults
        let device = defaults.string(forKey: "backupDevice") ?? String(UUID().uuidString.prefix(8))
        if defaults.string(forKey: "backupDevice") == nil { defaults.set(device, forKey: "backupDevice") }
        backupTask?.cancel()
        backupTask = Task {
            guard !Task.isCancelled else { return }
            do {
                let data: Data
                if let snapshot { data = snapshot }
                else if let row { data = row.contents }
                else { data = try await FolderBackup.shared.encode(book) }
                let date = try await FolderBackup.shared.write(data, bookmark: folder, device: device)
                guard !Task.isCancelled else { return }
                lastBackup = date
                defaults.set(date, forKey: "backupDate")
                backupProblem = nil
            } catch {
                guard !Task.isCancelled else { return }
                backupProblem = "Sauvegarde impossible. Vérifie le stockage et sélectionne à nouveau le dossier."
            }
        }
    }

    // Publish a replacement only after SwiftData has committed it. Failed writes leave
    // both the displayed notebook and the interrupted timer at their last good state.
    @discardableResult
    private func commit(_ candidate: Library) -> Bool {
        guard loaded else { return false }
        guard let context else {
            notebook = candidate
            return true
        }
        do {
            let data = try JSONEncoder().encode(candidate)
            let destination: Notebook
            if let row {
                destination = row
                row.contents = data
                row.modified = .now
            } else {
                destination = Notebook(contents: data)
                context.insert(destination)
            }
            try context.save()
            row = destination
            lastRevision = destination.modified
            notebook = candidate
            if let coffee, !candidate.bags.contains(where: { $0.id == coffee && $0.state == .open }) {
                self.coffee = nil
            }
            if folder != nil { backUp(data) }
            return true
        } catch {
            context.rollback()
            self.error = "La modification n’a pas été enregistrée. Libère de l’espace et réessaie."
            return false
        }
    }

    func restore(_ replacement: Library) {
        guard !guide, session == nil, commit(replacement) else { return }
        resetSelection()
    }

    // A corrupted or newer-format row is retained as-is. Recovery inserts a fresh
    // revision and never overwrites the user's most recent external backup.
    var unreadableContents: Data? { loaded ? nil : row?.contents }

    func recover(from validatedBook: Library) {
        guard !loaded, let previous = row, let context else { return }
        do {
            let restored = Notebook(contents: try JSONEncoder().encode(validatedBook))
            restored.modified = max(Date.now, previous.modified.addingTimeInterval(1))
            context.insert(restored)
            try context.save()
            stopBackup()
            defaults.removeObject(forKey: "extraction")
            row = restored
            lastRevision = restored.modified
            notebook = validatedBook
            resetSelection()
            error = nil
            loaded = true
        } catch {
            context.rollback()
            self.error = "La restauration a échoué. Vérifie l’espace libre avant de réessayer."
        }
    }

    func eraseLocalData() {
        guard loaded, !guide, session == nil, let context else { return }
        do {
            for entry in try context.fetch(FetchDescriptor<Notebook>()) { context.delete(entry) }
            try context.save()
        } catch {
            context.rollback()
            self.error = "La suppression a échoué. Ton carnet n’a pas été modifié."
            return
        }
        stopBackup()
        defaults.removeObject(forKey: "backupDevice")
        defaults.removeObject(forKey: "extraction")
        defaults.removeObject(forKey: "didFinishWelcome")
        row = nil
        lastRevision = .distantPast
        notebook = Library()
        tasting = nil
        resetSelection()
        tab = 0
    }

    func prepare(_ recipe: Recipe, with bag: UUID?) {
        guard loaded, !guide, session == nil else { return }
        guard recipe.valid else {
            error = "Vérifie les quantités et la durée des versements avant de commencer."
            return
        }
        coffee = book.bags.first { $0.state == .open && $0.id == bag }?.id
        selected = recipe
        selected.adapt(to: book.equipment[0])
        selected.configurePour(using: book, bagID: coffee)
        tab = 0
        guide = true
    }

    @discardableResult
    func finish() -> Bool {
        guard let session else { return false }
        var copy = book
        let cup = copy.record(session, at: .now)
        guard commit(copy) else { return false }
        self.session = nil
        resetSelection()
        tasting = cup
        guide = false
        return true
    }

    func update(_ cup: Cup) {
        guard let index = book.cups.firstIndex(where: { $0.id == cup.id }) else { return }
        var updated = book
        var item = cup
        if let raw = cup.waterSource {
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let choices = BrewingWater.choices((book.customWaters ?? []) + [name])
            item.waterSource = choices.first { $0.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
            updated.customWaters = Array(choices.dropFirst(BrewingWater.common.count))
        }
        updated.cups[index] = item
        book = updated
    }
}

@main
struct BalanceApp: App {
    @State private var store: Store?
    private let container: ModelContainer?

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demo") {
            container = nil
            _store = State(initialValue: Store())
            return
        }
        #endif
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
    var body: some Scene {
        WindowGroup {
            if let store, store.loaded { Root(store: store) }
            else if let store, let data = store.unreadableContents {
                NotebookRecovery(store: store, original: data)
            }
            else { ContentUnavailableView("Carnet indisponible", systemImage: "externaldrive.badge.exclamationmark",
                                          description: Text(store?.error ?? "Vérifie le stockage de ton iPhone et relance Balance.")) }
        }
    }
}

struct Root: View {
    @Bindable var store: Store
    @State private var pending: Cup?
    @AppStorage("didFinishWelcome") private var didFinishWelcome = false
    @State private var welcome = false
    @State private var opening = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    private var shouldAnimateOpening: Bool {
        !reduced && !store.guide && store.error == nil && (didFinishWelcome || store.hasNotebook || store.demonstration)
    }
    var body: some View {
        TabView(selection: $store.tab) {
            NavigationStack { Home() }.tabItem { Label("Préparer", systemImage: "drop") }.tag(0)
            NavigationStack { CollectionView() }.tabItem { Label("Cafés", systemImage: "bag") }.tag(1)
            NavigationStack { Journal() }.tabItem { Label("Journal", systemImage: "book.closed") }.tag(2)
            NavigationStack { SettingsView() }.tabItem { Label("Réglages", systemImage: "gearshape") }.tag(3)
        }
        .overlay {
            if opening && shouldAnimateOpening {
                OpeningMark()
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .task {
            guard opening else { return }
            if shouldAnimateOpening {
                do { try await Task.sleep(for: .milliseconds(560)) }
                catch { return }
            }
            withAnimation(reduced ? nil : .easeOut(duration: 0.16)) { opening = false }
            if !didFinishWelcome && !store.demonstration && !store.hasNotebook && !store.guide && store.error == nil {
                welcome = true
            }
        }
        .fullScreenCover(isPresented: $welcome) {
            Welcome(book: store.book) {
                didFinishWelcome = true
                welcome = false
            }
            .interactiveDismissDisabled()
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
        .font(.balance(.body))
        .environment(store)
        .environment(\.locale, Locale(identifier: "fr_FR"))
        .preferredColorScheme(store.book.theme == "Sombre" ? .dark : store.book.theme == "Clair" ? .light : nil)
        .tint(.pine)
    }
}

#Preview("Découverte") { Root(store: Store()) }


private struct OpeningMark: View {
    @State private var falling = false
    @State private var spread = false

    var body: some View {
        GeometryReader { proxy in
            let diameter = hypot(proxy.size.width, proxy.size.height)
            ZStack {
                Color.parchment
                Circle()
                    .fill(Color.pine)
                    .frame(width: diameter, height: diameter)
                    .scaleEffect(spread ? 1.02 : 0.012)
                    .opacity(falling ? 1 : 0)
                ForEach(0..<3) { ring in
                    Circle()
                        .stroke(Color.parchment.opacity(0.35), lineWidth: 1.2)
                        .frame(width: 240, height: 240)
                        .scaleEffect(spread ? 1.6 : 0.05)
                        .opacity(spread ? 0 : 1)
                        .animation(.easeOut(duration: 0.64).delay(Double(ring) * 0.08), value: spread)
                }
                Image(systemName: "drop.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(Color.pine)
                    .offset(y: falling ? 0 : -165)
                    .opacity(spread ? 0 : 1)
                Wordmark(size: 62)
                    .foregroundStyle(Color.parchment)
                    .offset(y: spread ? 0 : 14)
                    .opacity(spread ? 1 : 0)
                    .animation(.easeOut(duration: 0.2).delay(0.06), value: spread)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .task {
            withAnimation(.easeIn(duration: 0.18)) { falling = true }
            do { try await Task.sleep(for: .milliseconds(180)) }
            catch { return }
            withAnimation(.easeOut(duration: 0.28)) { spread = true }
        }
    }
}
