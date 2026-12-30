import SwiftUI
import UniformTypeIdentifiers

struct Backup: FileDocument {
    static let readableContentTypes = [UTType.json]
    var data: Data
    init(book: Library) throws { data = try JSONEncoder().encode(book) }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct SettingsView: View {
    @Environment(Store.self) private var store
    @State private var document: Backup?
    @State private var exporting = false
    @State private var importing = false
    @State private var replacement: Library?
    @State private var confirm = false
    @State private var problem: String?
    var body: some View {
        @Bindable var model = store
        Form {
            if store.demonstration {
                Text("Démonstration · Les modifications disparaissent à la fermeture de l’application.")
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
                            Text(gear.kind).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: { Text("Matériel") } footer: { Text("Les équivalences en tours sont propres au KINGrinder K6.") }
            Section {
                Button("Exporter le carnet") {
                    do { document = try Backup(book: store.book); exporting = true }
                    catch { problem = "Impossible de préparer la sauvegarde." }
                }
                Button("Importer une sauvegarde") { importing = true }
                if let problem { Text(problem).foregroundStyle(Color.clay) }
            } header: { Text("Données") } footer: {
                Text("Sauvegarde JSON de Balance pour iPhone, photos comprises. Conserve une copie dans Fichiers ou iCloud Drive. L’import remplace le carnet actuel.")
            }
        }.paper().navigationTitle("Réglages")
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "Balance") { result in
            if case .failure = result { problem = "Échec de l’export." }
            else { problem = nil }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let opened = url.startAccessingSecurityScopedResource()
                defer { if opened { url.stopAccessingSecurityScopedResource() } }
                replacement = try Library.decode(Data(contentsOf: url))
                problem = nil
                confirm = true
            } catch { problem = "Sauvegarde illisible ou incompatible. Ton carnet n’a pas changé." }
        }
        .confirmationDialog("Remplacer tout le carnet ?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Remplacer", role: .destructive) {
                if let replacement {
                    store.book = replacement
                    store.resetSelection()
                }
                replacement = nil
            }
            Button("Annuler", role: .cancel) { replacement = nil }
        }
    }
}

struct EquipmentEditor: View {
    @State var gear: Equipment
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        Form {
            Section("Mon matériel") {
                TextField("Nom", text: $gear.name)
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
            }.disabled(gear.name.isEmpty)
        }
    }
}
