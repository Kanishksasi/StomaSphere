import PhotosUI
import SwiftData
import SwiftUI

struct MealPhotoForm: View {
    private enum Field: Hashable {
        case name(UUID), preparation(UUID), ingredients(UUID), amount(UUID)
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var rules: [MealPlanRule]
    @FocusState private var focusedField: Field?
    @State private var foods = [MealFoodDraft()]
    @State private var timestamp = Date()
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var photo: PreparedPhoto?
    @State private var preview: UIImage?
    @State private var suggestions: [String] = []
    @State private var showCamera = false
    @State private var loading = false
    @State private var recognizerFailed = false
    @State private var loadTask: Task<Void, Never>?
    @State private var error: String?

    init(profileID: UUID) {
        _rules = Query(filter: #Predicate { $0.profileID == profileID })
    }

    var body: some View {
        NavigationStack {
            Form {
                photoSection
                if photo != nil {
                    suggestionSection
                    Section {
                        DatePicker("When", selection: $timestamp, in: ...Date())
                    }
                    ForEach($foods) { $food in
                        foodSection($food)
                    }
                    Button("Add another food", systemImage: "plus") { foods.append(MealFoodDraft()) }
                        .disabled(foods.count >= 20)
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .scrollContentBackground(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.paper)
            .navigationTitle("Log a meal photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(photo == nil || loading || !foods.allSatisfy(\.canLog))
                        .accessibilityIdentifier("save-meal-photo")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    if focusedField != nil {
                        Spacer()
                        Button("Done") { focusedField = nil }
                            .accessibilityIdentifier("finish-meal-field")
                    }
                }
            }
            .onChange(of: selectedPhoto) { _, item in
                if let item {
                    load {
                        guard let data = try await item.loadTransferable(type: Data.self) else { throw PhotoError.invalidImage }
                        return data
                    }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                PhotoCameraView(onImage: { image in
                    showCamera = false
                    load {
                        guard let data = image.jpegData(compressionQuality: 0.9) else { throw PhotoError.invalidImage }
                        return data
                    }
                }, onCancel: { showCamera = false })
            }
            .onDisappear { loadTask?.cancel() }
        }
    }

    private var photoSection: some View {
        Section {
            if let preview {
                Image(uiImage: preview).resizable().scaledToFit().frame(maxHeight: 240)
                    .accessibilityLabel("Meal photo preview")
            }
            PhotosPicker(selection: $selectedPhoto, matching: .images, preferredItemEncoding: .current) {
                Label("Choose from Photos", systemImage: "photo")
            }.accessibilityIdentifier("import-meal-photo")
            Button("Take photo", systemImage: "camera") {
                Task {
                    switch await PhotoCameraGate.resolve(SystemPhotoCameraAccess()) {
                    case .allowed: showCamera = true
                    case .denied: error = "Allow camera access in Settings or choose a photo."
                    case .unavailable: error = "Camera unavailable. Choose a photo from your library."
                    }
                }
            }
            if loading { ProgressView("Checking the photo…") }
        } footer: {
            Text("Food recognition runs on this device. Saved photos stay in your notebook.")
        }
    }

    private var suggestionSection: some View {
        Section("Possible foods") {
            if recognizerFailed {
                Text("Photo suggestions are unavailable. Enter the foods below.")
            } else if suggestions.isEmpty {
                Text("No food suggestions. Choose or enter the foods below.")
            } else {
                ForEach(suggestions, id: \.self) { name in
                    Button("Use \(name)", systemImage: "plus.circle") { useSuggestion(name) }
                        .disabled(foods.count >= 20 && !foods.contains(where: { MealPlan.clean($0.name).isEmpty }))
                }
            }
        }
    }

    private func foodSection(_ binding: Binding<MealFoodDraft>) -> some View {
        let food = binding.wrappedValue
        return Section {
            TextField("Food name", text: binding.name)
                .focused($focusedField, equals: .name(food.id)).accessibilityIdentifier("meal-food-name")
            WholeFoodMenu { option in
                binding.name.wrappedValue = option.name
                binding.preparation.wrappedValue = ""
                binding.ingredients.wrappedValue = ""
                binding.amount.wrappedValue = nil
            }
            TextField("Actual preparation", text: binding.preparation)
                .focused($focusedField, equals: .preparation(food.id))
                .accessibilityIdentifier("meal-preparation")
            TextField("Ingredients, separated by commas", text: binding.ingredients, axis: .vertical)
                .focused($focusedField, equals: .ingredients(food.id))
                .accessibilityIdentifier("meal-ingredients")
            TextField("Amount eaten", value: binding.amount, format: .number)
                .keyboardType(.decimalPad)
                .focused($focusedField, equals: .amount(food.id))
                .accessibilityIdentifier("meal-amount")
            Picker("Unit", selection: binding.unit) {
                ForEach(MealFoodDraft.units, id: \.self) { Text($0) }
            }
            if MealPlan.validName(food.name) {
                let result = MealPlan.check(food, in: foods, against: rules)
                HStack {
                    Image(systemName: result == .matches ? "checkmark.circle" : "info.circle")
                        .accessibilityHidden(true)
                    Text(result.message).accessibilityIdentifier("meal-plan-result")
                }
                .font(.subheadline)
            }
            if foods.count > 1 {
                Button("Remove food", role: .destructive) { foods.removeAll { $0.id == food.id } }
            }
        } header: {
            Text("Confirm food details")
        } footer: {
            Text("Use the actual ingredients and preparation. The photo only suggests food names.")
        }
    }

    private func useSuggestion(_ name: String) {
        if let index = foods.firstIndex(where: { MealPlan.clean($0.name).isEmpty }) {
            foods[index].name = name
        } else if foods.count < 20 {
            var food = MealFoodDraft()
            food.name = name
            foods.append(food)
        }
    }

    private func load(_ source: @escaping @MainActor () async throws -> Data) {
        loadTask?.cancel()
        loading = true
        error = nil
        loadTask = Task {
            defer { if !Task.isCancelled { loading = false } }
            do {
                let data = try await source()
                try Task.checkCancellation()
                let image = try await Task.detached { try PhotoImageProcessor.prepare(data: data) }.value
                try Task.checkCancellation()
                let labels = await Task.detached { try? MealRecognition.suggestions(for: image.data) }.value
                try Task.checkCancellation()
                photo = image
                preview = try? PhotoImageProcessor.image(data: image.data, edge: 800)
                suggestions = labels ?? []
                recognizerFailed = labels == nil
            } catch {
                if !Task.isCancelled { self.error = "Couldn’t open the photo. Choose another image." }
            }
        }
    }

    private func save() {
        guard let photo else { return }
        do {
            try MealJournal.save(photo, foods: foods, timestamp: timestamp, context: context)
            dismiss()
        } catch {
            self.error = "Couldn’t save this meal. Check the food amounts and try again."
        }
    }
}
