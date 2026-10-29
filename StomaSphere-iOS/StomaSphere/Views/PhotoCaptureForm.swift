import SwiftUI
import PhotosUI
import SwiftData

struct PhotoCaptureForm: View {
    let profile: CareProfile
    let onSaved: (PhotoKind) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var kind: PhotoKind
    @State private var timestamp = Date()
    @State private var notes = ""
    @State private var selectedItem: PhotosPickerItem?
    @State private var prepared: PreparedPhoto?
    @State private var preparedIsIllustration = false
    @State private var camera = false
    @State private var processing = false
    @State private var saving = false
    @State private var error: String?
    @State private var loadTask: Task<Void, Never>?
    @State private var token = UUID()
    init(profile: CareProfile, kind: PhotoKind, onSaved: @escaping (PhotoKind) -> Void = { _ in }) { self.profile = profile; self.onSaved = onSaved; _kind = State(initialValue: kind) }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Photo type", selection: $kind) { ForEach(PhotoKind.allCases) { Text($0.shortTitle).tag($0) } }.pickerStyle(.segmented).accessibilityIdentifier("new-photo-kind")
                    if let prepared, let image = try? PhotoImageProcessor.image(data: prepared.data, edge: 600) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: 230).accessibilityLabel("Selected photo preview").accessibilityIdentifier("photo-preview")
                    } else { Label("Add a photo for your journal", systemImage: "camera").foregroundStyle(Theme.muted).frame(maxWidth: .infinity, minHeight: 90) }
                    if processing { HStack { ProgressView(); Text("Preparing your local photo…").font(.caption) }.accessibilityIdentifier("photo-processing") }
                    Button("Take photo", systemImage: "camera") { Task { await openCamera() } }.frame(minHeight: 44).disabled(processing || saving).accessibilityIdentifier("take-journal-photo")
                    PhotosPicker(selection: $selectedItem, matching: .images, preferredItemEncoding: .current) { Label("Choose from library", systemImage: "photo.on.rectangle").frame(minHeight: 44) }.disabled(processing || saving).accessibilityIdentifier("choose-journal-photo")
                    if AppRuntime.isolatedDemo || profile.isDemo { Button("Use demo illustration", systemImage: "leaf") { useDemo() }.frame(minHeight: 44).disabled(processing || saving).accessibilityIdentifier("use-demo-photo") }
                } footer: { Text("Photos stay local unless you explicitly export them. Source location metadata is removed; images are stored as JPEGs up to 2,048 pixels. Nothing is analyzed automatically.") }
                Section("Your observation") {
                    DatePicker("Photo date", selection: $timestamp, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                    TextField("Notes (optional)", text: $notes, axis: .vertical).lineLimit(3...6).accessibilityIdentifier("photo-notes")
                    Text("\(notes.count) / \(PhotoContent.maxNotes) characters").font(.caption).foregroundStyle(Theme.muted)
                }
                if let error { Section { Text(error).foregroundStyle(.red).accessibilityIdentifier("photo-form-error") } }
            }.navigationTitle("Photo check-in").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(saving) }
                    ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.disabled(prepared == nil || processing || saving).accessibilityIdentifier("save-journal-photo") }
                }
                .onChange(of: selectedItem) { _, item in
                    guard let item else { return }
                    load { guard let data = try await item.loadTransferable(type: Data.self) else { throw PhotoError.invalidImage }; return data }
                }
                .fullScreenCover(isPresented: $camera) { PhotoCameraView(onImage: { image in
                    camera = false; timestamp = Date()
                    guard let data = image.jpegData(compressionQuality: 0.95) else { error = PhotoError.invalidImage.localizedDescription; return }
                    load { data }
                }, onCancel: { camera = false }).ignoresSafeArea() }
                .onDisappear { loadTask?.cancel() }.interactiveDismissDisabled(saving)
        }
    }
    @MainActor private func openCamera() async {
        switch await PhotoCameraGate.resolve(SystemPhotoCameraAccess()) {
        case .allowed: camera = true
        case .unavailable: error = "Camera capture is unavailable here. Choose from your library or use a demo illustration."
        case .denied: error = "Camera access is off. Enable it in iOS Settings or choose from your library."
        }
    }
    @MainActor private func load(illustration: Bool = false, _ source: @escaping () async throws -> Data) {
        loadTask?.cancel(); let current = UUID(); token = current; processing = true; error = nil; prepared = nil; preparedIsIllustration = false
        loadTask = Task { @MainActor in
            defer { if token == current { processing = false } }
            do {
                let data = try await source()
                let result = try await Task.detached(priority: .userInitiated) { try PhotoImageProcessor.prepare(data: data) }.value
                guard !Task.isCancelled, token == current else { return }
                prepared = result; preparedIsIllustration = illustration
            } catch { if !Task.isCancelled, token == current { self.error = error.localizedDescription } }
        }
    }
    @MainActor private func useDemo() { do { let data = try DemoPhotoArtwork.data(kind: kind, index: 3); load(illustration: true) { data } } catch { self.error = error.localizedDescription } }
    @MainActor private func save() {
        guard let prepared else { return }; saving = true; defer { saving = false }
        do { try PhotoJournalService.shared.add(photo: prepared, kind: kind, at: timestamp, notes: notes, context: context, isSample: preparedIsIllustration); onSaved(kind); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}
struct PhotoMetadataForm: View {
    let entry: PhotoEntry
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var kind: PhotoKind
    @State private var timestamp: Date
    @State private var notes: String
    @State private var error: String?
    init(entry: PhotoEntry) { self.entry = entry; _kind = State(initialValue: entry.kind); _timestamp = State(initialValue: entry.timestamp); _notes = State(initialValue: entry.notes) }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Photo type", selection: $kind) { ForEach(PhotoKind.allCases) { Text($0.rawValue).tag($0) } }
                    DatePicker("Photo date", selection: $timestamp, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                    TextField("Notes (optional)", text: $notes, axis: .vertical).lineLimit(3...6).accessibilityIdentifier("edit-photo-notes")
                }
                if let error { Text(error).foregroundStyle(.red) }
            }.navigationTitle("Photo details").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.accessibilityIdentifier("save-photo-details") }
                }
        }
    }
    private func save() {
        do { try PhotoJournalService.shared.edit(entry, kind: kind, at: timestamp, notes: notes, context: context); dismiss() }
        catch { self.error = error.localizedDescription }
    }
}
