import SwiftUI
import SwiftData
import PhotosUI

private enum EntryField: Hashable { case name, amount, notes }

enum EntryRoute: Identifiable {
    case intake(kind: IntakeKind, entry: IntakeEntry?, name: String)
    case output(OutputEntry?)
    case mealPhoto
    var id: String {
        switch self {
        case .intake(let kind, let entry, let name): return "intake-\(kind.rawValue)-\(entry?.id.uuidString ?? name)"
        case .output(let entry): return "output-\(entry?.id.uuidString ?? "new")"
        case .mealPhoto: return "meal-photo"
        }
    }
}
struct EntrySheet: View {
    let route: EntryRoute
    let profile: CareProfile
    var body: some View {
        switch route {
        case .intake(let kind, let entry, let name): IntakeForm(kind: kind, entry: entry, prefill: name, demo: profile.isDemo || AppRuntime.isolatedDemo)
        case .output(let entry): OutputForm(entry: entry, ostomy: profile.ostomy)
        case .mealPhoto: MealPhotoForm(profileID: profile.id)
        }
    }
}
struct IntakeForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: EntryField?
    let kind: IntakeKind
    let entry: IntakeEntry?
    let demo: Bool
    @State private var name: String
    @State private var amount: Double?
    @State private var unit: String
    @State private var timestamp: Date
    @State private var barcode: String?
    @State private var mealImage: UIImage?
    @State private var mealPreparation: String
    @State private var mealIngredients: String
    @State private var scanner = false
    @State private var error: String?
    init(kind: IntakeKind, entry: IntakeEntry?, prefill: String, demo: Bool) {
        self.kind = kind; self.entry = entry; self.demo = demo
        _name = State(initialValue: entry?.name ?? prefill)
        _amount = State(initialValue: entry?.amount ?? (kind == .fluid ? 150 : nil))
        _unit = State(initialValue: entry?.unit ?? (kind == .fluid ? "mL" : "serving"))
        _timestamp = State(initialValue: entry?.timestamp ?? Date())
        _barcode = State(initialValue: entry?.barcode)
        _mealPreparation = State(initialValue: entry?.mealPreparation ?? "")
        _mealIngredients = State(initialValue: entry?.mealIngredients ?? "")
    }
    var body: some View {
        NavigationStack {
            Form {
                Section(kind == .food ? "What did you eat?" : "What did you drink?") {
                    TextField(kind == .food ? "Food name" : "Drink name", text: $name).focused($focusedField, equals: .name).accessibilityIdentifier("intake-name")
                    HStack { Text("Amount"); Spacer(); TextField("Amount", value: $amount, format: .number).focused($focusedField, equals: .amount).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityIdentifier("intake-amount") }
                    Picker("Unit", selection: $unit) { ForEach(kind == .fluid ? ["mL", "US fl oz"] : MealFoodDraft.units, id: \.self) { Text($0) } }
                    DatePicker("When", selection: $timestamp, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                }
                if entry?.mealPhotoID != nil {
                    Section("Meal photo") {
                        if let mealImage {
                            Image(uiImage: mealImage).resizable().scaledToFit().frame(maxHeight: 240)
                                .accessibilityLabel("Saved meal photo")
                        } else {
                            Text("Photo unavailable").foregroundStyle(Theme.muted)
                        }
                        TextField("Preparation", text: $mealPreparation)
                        TextField("Ingredients", text: $mealIngredients, axis: .vertical)
                    }
                }
                Section {
                    Button { scanner = true } label: { Label("Scan a food barcode", systemImage: "barcode.viewfinder").frame(minHeight: 32) }
                    if let barcode { Text("Product code: \(barcode)").font(.caption).foregroundStyle(Theme.muted) }
                } footer: { Text(demo ? "Demo mode uses an offline sample lookup. No data is sent." : "Only the product barcode is sent to Open Food Facts after you choose lookup. Your care details stay on this device.") }
                if let error { Section { Text(error).foregroundStyle(.red).accessibilityIdentifier("entry-error") } }
                Section { Button(entry == nil ? "Save entry" : "Save changes", action: save).frame(maxWidth: .infinity, minHeight: 44).fontWeight(.semibold).accessibilityIdentifier("save-intake") }
            }.navigationTitle(entry == nil ? "Log \(kind.rawValue.lowercased())" : "Edit entry").navigationBarTitleDisplayMode(.inline)
                .scrollDismissesKeyboard(.interactively)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { focusedField = nil }.accessibilityIdentifier("dismiss-intake-keyboard") }
                }
                .sheet(isPresented: $scanner) { BarcodeLookupView(demo: demo) { product in name = product.name; barcode = product.barcode } }
                .task {
                    if let id = entry?.mealPhotoID, let photo = try? MealJournal.photo(for: id, context: context) {
                        mealImage = try? PhotoImageProcessor.image(data: photo.jpeg, edge: 800)
                    }
                }
        }
    }
    private func save() {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 150 else { error = "Add an item name (up to 150 characters)."; return }
        guard let amount, CareRules.validAmount(amount, output: false), CareRules.validAmount(CareRules.milliliters(amount: amount, unit: unit), output: false) else { error = "Enter an amount greater than zero and no more than 100,000 mL or units."; return }
        guard timestamp <= Date() else { error = "Choose a time that has already happened."; return }
        let target = entry ?? IntakeEntry(kind: kind, name: clean, amount: amount, unit: unit, timestamp: timestamp, barcode: barcode)
        if entry == nil { context.insert(target) }
        target.name = clean; target.amount = amount; target.unit = unit; target.timestamp = timestamp; target.barcode = barcode
        if target.mealPhotoID != nil {
            target.mealPreparation = MealPlan.clean(mealPreparation)
            target.mealIngredients = MealPlan.clean(mealIngredients)
        }
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = "Your entry couldn’t be saved. Try again." }
    }
}
struct OutputForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focusedField: EntryField?
    let entry: OutputEntry?
    @State private var amount: Double?
    @State private var timestamp: Date
    @State private var consistency: OutputConsistency
    @State private var observation: OutputObservation
    @State private var notes: String
    @State private var error: String?
    @State private var frequency: Int
    @State private var tracksFrequency: Bool
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var photo: PreparedPhoto?
    @State private var existingPhoto: OutputPhoto?
    @State private var removePhoto = false
    @State private var processingPhoto = false
    @State private var camera = false
    @State private var photoToken = UUID()
    @State private var savedWithFlags = false
    init(entry: OutputEntry?, ostomy: OstomyType) {
        _frequency = State(initialValue: entry?.emptyingCount ?? 1)
        _tracksFrequency = State(initialValue: entry == nil || entry?.emptyingCount != nil)
        self.entry = entry; _amount = State(initialValue: entry?.amountML)
        _timestamp = State(initialValue: entry?.timestamp ?? Date())
        _consistency = State(initialValue: entry?.consistency ?? (ostomy == .ileostomy ? .liquid : .semiFormed))
        _observation = State(initialValue: entry?.observation ?? .init(color: ostomy == .ileostomy ? .yellow : .lightBrown))
        _notes = State(initialValue: entry?.notes ?? "")
    }
    var body: some View {
        NavigationStack {
            Form {
                if savedWithFlags {
                    Section("Entry saved — please read") { ForEach(CareRules.flags(for: observation)) { ConcernBanner(flag: $0) } }
                    Section { Text(ClinicalContent.disclaimer).font(.caption); Button("Done") { dismiss() }.frame(maxWidth: .infinity, minHeight: 44) }
                } else {
                    Section("The basics") {
                        HStack { Text("Amount (mL)"); Spacer(); TextField("mL", value: $amount, format: .number).focused($focusedField, equals: .amount).keyboardType(.decimalPad).multilineTextAlignment(.trailing).accessibilityIdentifier("output-amount") }
                        DatePicker("When", selection: $timestamp, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                        Picker("Consistency", selection: $consistency) { ForEach(OutputConsistency.allCases) { Text($0.rawValue).tag($0) } }
                        Picker("Output color", selection: $observation.color) { ForEach(OutputColor.allCases) { Text($0.rawValue).tag($0) } }
                        if observation.color == .red { Toggle(ClinicalContent.redQuestion, isOn: $observation.newBloodAppearance) }
                        if observation.color == .yellow || observation.color == .pale {
                            Toggle(ClinicalContent.persistenceQuestion, isOn: $observation.persistent)
                            Text(ClinicalContent.persistenceNote).font(.caption).foregroundStyle(Theme.muted)
                        }
                        if observation.color == .pale { Toggle("Other stoma concerns with this change", isOn: $observation.otherStomaConcern) }
                        Picker("Flow / speed", selection: $observation.flow) { ForEach(OutputFlow.allCases) { Text($0.rawValue).tag($0) } }
                    }
                    Section { Text("Output color is different from stoma tissue color. This log does not assess tissue or photos.").font(.caption).foregroundStyle(Theme.muted) }
                    frequencySection
                    outputPhotoSection
                    Section("Anything else you notice?") {
                        Toggle("Cramps or pain", isOn: $observation.crampsOrPain)
                        Toggle("Nausea", isOn: $observation.nausea)
                        Toggle("Output has stopped", isOn: $observation.stoppedOutput).accessibilityIdentifier("output-stopped")
                        Toggle("Severe pain or vomiting", isOn: $observation.severePainOrVomiting)
                        Toggle("Heavy bleeding", isOn: $observation.heavyBleeding)
                    }
                    if !CareRules.flags(for: observation).isEmpty { Section("Please read") { ForEach(CareRules.flags(for: observation)) { ConcernBanner(flag: $0) } } }
                    Section("Notes (optional)") { TextField("Anything to remember?", text: $notes, axis: .vertical).focused($focusedField, equals: .notes).lineLimit(3...6) }
                    if let error { Section { Text(error).foregroundStyle(.red) } }
                    Section { Button(entry == nil ? "Save output" : "Save changes", action: save).frame(maxWidth: .infinity, minHeight: 44).fontWeight(.semibold).disabled(processingPhoto).accessibilityIdentifier("save-output") }
                    Section { Text(ClinicalContent.disclaimer).font(.caption).foregroundStyle(Theme.muted) }
                }
            }.navigationTitle(savedWithFlags ? "Your observations" : entry == nil ? "Log output" : "Edit output").navigationBarTitleDisplayMode(.inline)
                .scrollDismissesKeyboard(.interactively)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(savedWithFlags ? "Done" : "Cancel") { dismiss() } }
                    ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { focusedField = nil }.accessibilityIdentifier("dismiss-output-keyboard") }
                }
                .interactiveDismissDisabled(savedWithFlags)
                .onAppear { if let entry { existingPhoto = try? PhotoJournalService.shared.outputPhoto(for: entry.id, context: context) } }
                .onChange(of: selectedPhoto) { _, item in
                    guard let item else { return }
                    preparePhoto { guard let data = try await item.loadTransferable(type: Data.self) else { throw PhotoError.invalidImage }; return data }
                }
                .fullScreenCover(isPresented: $camera) { PhotoCameraView(onImage: { image in
                    camera = false
                    preparePhoto { guard let data = image.jpegData(compressionQuality: 0.95) else { throw PhotoError.invalidImage }; return data }
                }, onCancel: { camera = false }).ignoresSafeArea() }
                .onDisappear { photoToken = UUID() }
        }
    }
    private var frequencySection: some View {
Section("Frequency") {
                        Toggle("Record pouch emptyings", isOn: $tracksFrequency)
                        if tracksFrequency { Stepper("\(frequency) emptyings", value: $frequency, in: 0...100).accessibilityIdentifier("output-frequency") }
                        Text("Count emptyings covered by this entry only. Use 0 for an observation without an emptying. Older entries have unknown frequency; entry count is not frequency.").font(.caption)
                    }
    }
    private var outputPhotoSection: some View {
Section("Output photo (optional)") {
                        if let photo, let image = try? PhotoImageProcessor.image(data: photo.data, edge: 600) {
                            Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220).accessibilityLabel("Output photo preview")
                        } else if !removePhoto, let existingPhoto, let image = try? PhotoJournalService.shared.image(existingPhoto) {
                            Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220).accessibilityLabel("Attached output photo")
                        }
                        if processingPhoto { ProgressView("Preparing photo…") }
                        PhotosPicker(selection: $selectedPhoto, matching: .images, preferredItemEncoding: .current) { Label("Attach output photo", systemImage: "photo").frame(minHeight: 44) }.disabled(processingPhoto).accessibilityIdentifier("attach-output-photo")
                        Button("Take output photo", systemImage: "camera") { Task {
                            switch await PhotoCameraGate.resolve(SystemPhotoCameraAccess()) {
                            case .allowed: camera = true
                            case .denied: error = "Enable camera access in iOS Settings or choose from your library."
                            case .unavailable: error = "Camera is unavailable. Choose from your library."
                            }
                        } }.frame(minHeight: 44).disabled(processingPhoto)
                        if photo != nil || (existingPhoto != nil && !removePhoto) {
                            Button("Remove attachment", role: .destructive) { photoToken = UUID(); photo = nil; removePhoto = true; selectedPhoto = nil }
                        }
                        Text("Stored locally with location metadata removed. Output photos are excluded from tissue guidance and PDF reports.").font(.caption)
                    }
    }
    @MainActor private func preparePhoto(_ source: @escaping () async throws -> Data) {
        let token = UUID(); photoToken = token; processingPhoto = true; error = nil
        Task { @MainActor in
            defer { if photoToken == token { processingPhoto = false } }
            do {
                let data = try await source()
                let prepared = try await Task.detached(priority: .userInitiated) { try PhotoImageProcessor.prepare(data: data) }.value
                guard token == photoToken else { return }; photo = prepared; removePhoto = false
            } catch { if token == photoToken { self.error = error.localizedDescription } }
        }
    }
    private func save() {
        guard let amount, CareRules.validAmount(amount, output: true) else { error = "Enter output from 0 to 100,000 mL. Use 0 only to record an observation with no output."; return }
        guard timestamp <= Date() else { error = "Choose a time that has already happened."; return }
        let target = entry ?? OutputEntry(amountML: amount)
        if entry == nil { context.insert(target) }
        var draft = OutputDraft(entry: target)
        draft.emptyings = tracksFrequency ? frequency : nil
        draft.amount = amount; draft.at = timestamp; draft.consistency = consistency; draft.observation = observation; draft.notes = String(notes.prefix(1000))
        do { try PhotoJournalService.shared.saveOutput(target, draft: draft, photo: photo, removePhoto: removePhoto, context: context); if target.flags.isEmpty { dismiss() } else { savedWithFlags = true } }
        catch { context.rollback(); self.error = "Your output couldn’t be saved. Try again." }
    }
}
