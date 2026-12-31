import SwiftUI
import UniformTypeIdentifiers

struct Backup: FileDocument {
    static let readableContentTypes = [UTType.json]
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// The folder grant belongs to this installation, never to the exported notebook.
actor FolderBackup {
    static let shared = FolderBackup()

    func encode(_ book: Library) throws -> Data {
        try JSONEncoder().encode(book)
    }

    func read(from url: URL) throws -> Library {
        let granted = url.startAccessingSecurityScopedResource()
        defer { if granted { url.stopAccessingSecurityScopedResource() } }
        var result: Result<Library, Error>?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { file in
            result = Result {
                let values = try file.resourceValues(forKeys: [.isRegularFileKey])
                guard values.isRegularFile == true else { throw CocoaError(.fileReadCorruptFile) }
                let data = try Data(contentsOf: file, options: .mappedIfSafe)
                return try Library.decode(data)
            }
        }
        if let coordinationError { throw coordinationError }
        guard let result else { throw CocoaError(.fileReadUnknown) }
        return try result.get()
    }

    func write(_ data: Data, bookmark: Data, device: String) throws -> Date {
        try Task.checkCancellation()
        var stale = false
        let folder = try URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
        guard !stale, folder.startAccessingSecurityScopedResource() else { throw CocoaError(.fileWriteNoPermission) }
        defer { folder.stopAccessingSecurityScopedResource() }
        let now = Date()
        let day = Calendar(identifier: .gregorian).component(.weekday, from: now)
        let file = folder.appendingPathComponent("Balance-\(device)-\(day).json")
        var coordinationError: NSError?
        var writeError: Error?
        NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: &coordinationError) { url in
            do {
                try Task.checkCancellation()
                try data.write(to: url, options: .atomic)
            }
            catch { writeError = error }
        }
        if let coordinationError { throw coordinationError }
        if let writeError { throw writeError }
        return now
    }
}

struct NotebookRecovery: View {
    let store: Store
    let original: Data
    @State private var export = false
    @State private var importing = false
    @State private var reading = false
    @State private var replacement: Library?
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(store.error ?? "Carnet illisible")
                    Text("Si le carnet vient d’une version plus récente, mets Balance à jour. Tu peux conserver le fichier actuel puis restaurer une sauvegarde dans Fichiers.")
                    Button("Exporter le fichier d’origine") { export = true }
                    Button("Choisir une sauvegarde") { importing = true }
                    if reading { ProgressView("Vérification du carnet…") }
                    if let problem { Text(problem).foregroundStyle(Color.clay) }
                }.disabled(reading)
            }
            .paper()
            .navigationTitle("Récupération")
            .fileExporter(isPresented: $export, document: Backup(data: original), contentType: .json, defaultFilename: "Balance-original") { result in
                if case .failure = result { problem = "Échec de l’export." }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                reading = true
                problem = nil
                Task {
                    defer { reading = false }
                    do { replacement = try await FolderBackup.shared.read(from: url) }
                    catch { problem = "Ce fichier est illisible ou incompatible. Essaie une autre sauvegarde." }
                }
            }
            .alert("Restaurer ce carnet ?", isPresented: Binding(
                get: { replacement != nil },
                set: { if !$0 { replacement = nil } }
            ), presenting: replacement) { book in
                Button("Annuler", role: .cancel) {}
                Button("Restaurer") { store.recover(from: book) }
            } message: { book in
                Text("Le fichier contient \(book.cups.count) tasses. Le carnet d’origine sera conservé. Le chrono sera réinitialisé et les sauvegardes automatiques désactivées.")
            }
        }
        .tint(.pine)
    }
}

struct SettingsView: View {
    @Environment(Store.self) private var store
    @State private var welcome = false
    @State private var choosingFolder = false
    @State private var document: Backup?
    @State private var exporting = false
    @State private var importing = false
    @State private var replacement: Library?
    @State private var confirm = false
    @State private var problem: String?
    @State private var transferring = false
    @State private var erasing = false
    @State private var transferTask: Task<Void, Never>?
    var body: some View {
        @Bindable var model = store
        Form {
            if store.demonstration {
                Text("Démonstration · Les modifications disparaissent à la fermeture de l’application.")
            }
            Button { welcome = true } label: {
                Label("Découvrir Balance et choisir mon matériel", systemImage: "book.pages")
            }
            .fullScreenCover(isPresented: $welcome) {
                Welcome(book: store.book) { welcome = false }
            }
            Section("Apparence") {
                Picker("Thème", selection: $model.book.theme) {
                    ForEach(["Système","Clair","Sombre"], id: \.self) { Text($0) }
                }
            }
            Section {
                Toggle("Sons", isOn: $model.book.sound)
                Toggle("Vibrations", isOn: $model.book.haptics)
                Toggle("Pré-alerte à trois secondes", isOn: $model.book.warning)
                Toggle("Activité en direct", isOn: $model.book.live)
            } header: { Text("Extraction") } footer: {
                Text("Les signaux fonctionnent au premier plan. Autorise les activités en direct sur ton iPhone pour voir le chrono sur l’écran verrouillé.")
            }
            Section {
                ForEach(store.book.equipment) { gear in
                    NavigationLink { EquipmentEditor(gear: gear) } label: {
                        VStack(alignment: .leading) {
                            Text(gear.name)
                            Text(gear.kind).font(.balance(.footnote)).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: { Text("Matériel") } footer: { Text("Personnalise chaque élément pour le café filtre manuel. Choisis ton type de moulin dans la première fiche.") }
            if !store.demonstration {
                Section {
                    Button {
                        choosingFolder = true
                    } label: {
                        Label(store.hasBackupFolder ? "Changer de dossier" : "Choisir un dossier", systemImage: "icloud.and.arrow.up")
                    }
                    .fileImporter(isPresented: $choosingFolder, allowedContentTypes: [.folder]) { result in
                        do { try store.chooseFolder(result.get()) }
                        catch { store.backupProblem = "Dossier inaccessible. Sélectionne à nouveau le dossier." }
                    }
                    if store.hasBackupFolder {
                        if let date = store.lastBackup {
                            Text("Dernière écriture le \(date.formatted(date: .abbreviated, time: .shortened))").font(.balance(.footnote))
                        }
                        Button("Sauvegarder maintenant") { store.backUp() }
                        Button("Désactiver les sauvegardes", role: .destructive) { store.stopBackup() }
                    }
                    if let message = store.backupProblem { Text(message).foregroundStyle(Color.clay) }
                } header: { Text("Sauvegarde automatique") } footer: {
                    Text("Choisis un dossier privé dans iCloud Drive. Chaque modification remplace la copie du jour de la semaine, jusqu’à sept fichiers par appareil. Pour restaurer le carnet, importe le fichier le plus récent. Le transfert dépend d’iCloud Drive.")
                }
            }
            Section {
                Button("Exporter le carnet") {
                    transferring = true
                    problem = nil
                    let snapshot = store.book
                    transferTask = Task {
                        defer { transferring = false }
                        do {
                            let data = try await FolderBackup.shared.encode(snapshot)
                            guard !Task.isCancelled else { return }
                            document = Backup(data: data)
                            exporting = true
                        } catch { problem = "Impossible de préparer la sauvegarde." }
                    }
                }.disabled(transferring)
                Button("Importer une sauvegarde") { importing = true }.disabled(transferring)
                if transferring { ProgressView("Préparation du carnet…") }
                if let problem { Text(problem).foregroundStyle(Color.clay) }
            } header: { Text("Données") } footer: {
                Text("Sauvegarde JSON de Balance pour iPhone, photos comprises. Conserve une copie dans Fichiers ou iCloud Drive. L’import remplace le carnet actuel.")
            }
            Section {
                NavigationLink("Confidentialité et données") { PrivacyDetails() }
                #if !BALANCE_ICLOUD
                if !store.demonstration {
                    Button("Effacer les données locales", role: .destructive) { erasing = true }
                        .disabled(transferring)
                        .alert("Effacer les données de cet iPhone ?", isPresented: $erasing) {
                            Button("Annuler", role: .cancel) {}
                            Button("Tout effacer", role: .destructive) {
                                replacement = nil
                                document = nil
                                store.eraseLocalData()
                            }
                        } message: {
                            Text("Les cafés, photos, recettes personnelles, dégustations et réglages seront effacés. Les sauvegardes automatiques seront désactivées. Les copies dans Fichiers et iCloud Drive resteront disponibles.")
                        }
                }
                #endif
            }
        }.paper().navigationTitle("Réglages")
        .onDisappear { transferTask?.cancel() }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "Balance") { result in
            document = nil
            if case .failure = result { problem = "Échec de l’export." }
            else { problem = nil }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else {
                problem = "Impossible d’ouvrir le fichier sélectionné."
                return
            }
            transferring = true
            problem = nil
            replacement = nil
            transferTask = Task {
                defer { transferring = false }
                do {
                    let book = try await FolderBackup.shared.read(from: url)
                    guard !Task.isCancelled else { return }
                    replacement = book
                    confirm = true
                } catch {
                    if !Task.isCancelled { problem = "Sauvegarde illisible ou incompatible. Ton carnet n’a pas changé." }
                }
            }
        }
        .confirmationDialog("Remplacer tout le carnet ?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Remplacer", role: .destructive) {
                if let replacement {
                    store.restore(replacement)
                }
                replacement = nil
            }
            Button("Annuler", role: .cancel) { replacement = nil }
        } message: {
            if let replacement {
                Text("Ce fichier contient \(replacement.bags.count) sachets et \(replacement.cups.count) tasses. Le remplacement ne peut pas être annulé.")
            }
        }
    }
}

private struct PrivacyDetails: View {
    var body: some View {
        List {
            Section("Sur cet iPhone") {
                Text("Balance garde ton carnet, tes photos et tes réglages sur cet appareil. Tu peux choisir une photo sans donner accès à toute ta photothèque.")
                Text("Le chrono mémorise la préparation en cours pour la reprendre après une interruption. L’activité en direct peut afficher le nom de la recette et les consignes sur l’écran verrouillé.")
            }
            Section("Conseils") {
                Text("Les conseils de base sont calculés dans Balance. Si tu choisis l’analyse Apple Intelligence, le modèle de l’iPhone utilise tes trois dernières dégustations notées, y compris les commentaires.")
            }
            Section("Copies et suppression") {
                Text("Les exports JSON contiennent aussi tes photos et tes notes. Toute personne ayant accès au fichier peut les lire. Choisis un dossier privé.")
                Text("Pour supprimer les copies exportées, ouvre Fichiers et efface-les dans le dossier que tu as choisi, y compris dans iCloud Drive.")
            }
        }
        .paper()
        .navigationTitle("Confidentialité")
    }
}

struct EquipmentEditor: View {
    @State var gear: Equipment
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Form {
            Section("Mon matériel") {
                if gear.id == store.book.equipment.first?.id {
                    Picker("Mouture", selection: Binding(get: { gear.mode }, set: { mode in
                        gear.grinderMode = mode
                        gear.name = mode == .custom ? "" : mode.rawValue
                        gear.kind = "Mouture"
                        gear.detail = ""
                        gear.how = ""
                    })) {
                        ForEach(GrinderMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    if gear.mode == .custom {
                        TextField("Mon moulin", text: $gear.name)
                        TextField("Réglage par défaut (ex. 3,5)", text: Binding(
                            get: { gear.setting ?? "" }, set: { gear.setting = $0 }
                        ))
                    }
                } else {
                    TextField("Nom", text: $gear.name)
                    TextField("Type", text: $gear.kind)
                }
                TextField("Mon mémo", text: $gear.memo, axis: .vertical)
            }
            Section("Repères") {
                TextField("Description", text: $gear.detail, axis: .vertical)
                TextField("Utilisation", text: $gear.how, axis: .vertical)
            }
        }.paper().navigationTitle(gear.kind).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Enregistrer") {
                if let i = store.book.equipment.firstIndex(where: { $0.id == gear.id }) { store.book.equipment[i] = gear }
                dismiss()
            }.disabled(gear.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}


struct Welcome: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var page = 0
    @State private var mode: GrinderMode
    @State private var mill: String
    @State private var setting: String
    @State private var dripper: String
    let finish: () -> Void

    init(book: Library, finish: @escaping () -> Void) {
        let grinder = book.equipment[0]
        _mode = State(initialValue: grinder.mode)
        _mill = State(initialValue: grinder.mode == .custom ? grinder.name : "")
        _setting = State(initialValue: grinder.setting ?? "")
        _dripper = State(initialValue: book.equipment[2].name == Equipment.defaults[2].name ? "" : book.equipment[2].name)
        self.finish = finish
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                if page > 0 {
                    Button("Retour", systemImage: "chevron.left") { page -= 1 }
                } else {
                    Wordmark(size: 22)
                }
                Spacer()
                Text("\(page + 1) / 3").font(.balance(.subheadline).monospacedDigit())
                Spacer()
                Button("Passer", action: finish)
            }.frame(minHeight: 44)
            ProgressView(value: Double(page + 1), total: 3)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch page {
                    case 0:
                        Illustration(scene: .hero).frame(height: 200)
                            .background { Circle().fill(Color.clay.opacity(0.10)) }
                        Text("Première tasse").captionStyle()
                        Text("Le café filtre, pas à pas").editorial(.largeTitle)
                        Text("Le V60 est un porte-filtre en forme de cône. Tu verses l’eau sur le café moulu et elle s’écoule dans ta tasse ou ta carafe.")
                        VStack(alignment: .leading, spacing: 16) {
                            Label("Un porte-filtre et son filtre papier", systemImage: "line.3.horizontal.decrease")
                            Label("Du café et de l’eau chaude", systemImage: "drop")
                            Label("Une bouilloire et une carafe ou une tasse", systemImage: "cup.and.saucer")
                            Label("Une balance de cuisine en grammes", systemImage: "scalemass")
                        }.welcomePanel()
                    case 1:
                        Text("Ton matériel").captionStyle()
                        Text("Comment prépares-tu ton café ?").editorial()
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Porte-filtre").font(.balance(.headline))
                            TextField("V60 par défaut, ou ton modèle", text: $dripper)
                                .textFieldStyle(.roundedBorder)
                            Text("Le guide suit une préparation manuelle sur filtre papier. Les dessins montrent un V60.").font(.balance(.footnote))
                        }.welcomePanel()
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Mouture").font(.balance(.headline))
                            ForEach(GrinderMode.allCases, id: \.self) { choice in
                                Button {
                                    mode = choice
                                } label: {
                                    HStack {
                                        Text(choice.rawValue)
                                        Spacer()
                                        Image(systemName: mode == choice ? "checkmark.circle.fill" : "circle")
                                    }.frame(minHeight: 44).contentShape(Rectangle())
                                }
                                .accessibilityAddTraits(mode == choice ? .isSelected : [])
                            }
                            if mode == .custom {
                                TextField("Nom du moulin", text: $mill).textFieldStyle(.roundedBorder)
                                TextField("Réglage, ex. 3,5 ou moyenne", text: $setting).textFieldStyle(.roundedBorder)
                                Text("En cas de doute, commence par une mouture moyenne. Les clics varient selon le moulin.").font(.balance(.footnote))
                            } else if mode == .ground {
                                Text("Choisis un café moulu pour filtre. Les étapes du moulin seront masquées.").font(.balance(.footnote))
                            } else {
                                Text("Les réglages en clics des recettes sont prévus pour ce modèle.").font(.balance(.footnote))
                            }
                        }.welcomePanel()
                    default:
                        Illustration(scene: .tare).frame(height: 142)
                        Text("Avant de verser").captionStyle()
                        Text("Un chrono, une balance").editorial(.largeTitle)
                        Text("Balance indique quand verser. Ta balance de cuisine indique combien tu as versé. L’app ne mesure pas le poids.")
                        VStack(alignment: .leading, spacing: 14) {
                            Text("1. Avec le café en place, appuie sur la tare pour afficher 0 g.")
                            Text("2. Lance le chrono au premier filet d’eau. Ne refais plus la tare.")
                            Text("3. Si tu es à 50 g et que la cible est 100 g, ajoute seulement 50 g. Arrête-toi à 100 g, même si le chrono continue.")
                        }.welcomePanel()
                        Text("Sur l’accueil, touche le V60 ou « Préparer ». Tu peux commencer sans enregistrer de sachet.").font(.balance(.callout))
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
            }.id(page).scrollDismissesKeyboard(.interactively)
            Button(page == 2 ? "Enregistrer et ouvrir Balance" : "Continuer") {
                if page < 2 { page += 1 }
                else { saveEquipment(); finish() }
            }.buttonStyle(Primary())
        }
        .foregroundStyle(Color.pine)
        .padding(.horizontal, 22).padding(.bottom, 12)
        .background(Color.parchment.ignoresSafeArea())
        .animation(reduced ? nil : .easeInOut(duration: 0.2), value: page)
    }

    private func saveEquipment() {
        var gear = store.book.equipment
        let name = mill.trimmingCharacters(in: .whitespacesAndNewlines)
        let filter = dripper.trimmingCharacters(in: .whitespacesAndNewlines)
        let grinder = mode == .custom ? (name.isEmpty ? "Mon moulin" : name) : mode.rawValue
        if mode != gear[0].mode || grinder != gear[0].name {
            if gear[0].how == Equipment.defaults[0].how { gear[0].how = "" }
            if gear[0].detail == Equipment.defaults[0].detail { gear[0].detail = "" }
            gear[0].name = grinder
            gear[0].kind = "Mouture"
            gear[0].grinderMode = mode
            gear[0].setting = nil
        }
        if mode == .custom { gear[0].setting = setting.trimmingCharacters(in: .whitespacesAndNewlines) }
        if !filter.isEmpty && filter != gear[2].name {
            if gear[2].how == Equipment.defaults[2].how { gear[2].how = "" }
            if gear[2].detail == Equipment.defaults[2].detail { gear[2].detail = "" }
            gear[2].name = filter
            gear[2].kind = "Porte-filtre"
        }
        store.book.equipment = gear
    }
}

private extension View {
    func welcomePanel() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Color.panel, in: RoundedRectangle(cornerRadius: 22))
    }
}

#Preview("Bienvenue") {
    Welcome(book: .sample) {}.environment(Store()).tint(.pine)
}
