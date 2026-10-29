import SwiftUI
import SwiftData

struct GuidanceView: View {
    let photoID: UUID
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var photos: [PhotoEntry]
    @Query private var outputs: [OutputEntry]
    @Query private var consents: [AIConsent]
    @State private var mode = GuidanceMode.offline
    @State private var example = GuidanceExample.visual
    @State private var symptoms = GuidanceSymptoms()
    @State private var consentSheet = false
    @State private var task: Task<Void, Never>?
    @State private var anchor = Date()
    private var service: GuidanceCoordinator { .shared }
    private var photo: PhotoEntry? { photos.first { $0.id == photoID && !$0.pendingDeletion } }
    private var recent: GuidanceContext { GuidanceContextBuilder.make(outputs: outputs, now: anchor) }
    private var guardrail: GuidanceOutcome? {
        guard let photo, symptoms.concerning || symptoms.complete || !recent.flagIDs.isEmpty else { return nil }
        return GuidanceRules.preflight(kind: photo.kind, symptoms: symptoms, context: recent)
    }
    var body: some View {
        Form {
            if photo != nil {
                Section {
                    Text("One photo, with limits").font(.headline)
                    Text(GuidanceContent.disclaimer).font(.subheadline)
                    Text("Check current symptoms first. A photo cannot clear a concern.").font(.caption).foregroundStyle(Theme.muted)
                }
                Section {
                    answer("Pain?", value: $symptoms.pain, id: "guidance-pain")
                    answer("Bleeding?", value: $symptoms.bleeding, id: "guidance-bleeding")
                    answer("Output stopped?", value: $symptoms.stoppedOutput, id: "guidance-stopped")
                    answer("Fever?", value: $symptoms.fever, id: "guidance-fever")
                } header: { Text("Right now") } footer: { Text(GuidanceContent.symptomNote) }
                if let guardrail { Section { GuidanceOutcomeView(outcome: guardrail, example: false, localOnly: true) } }
                Section {
                    Text(recent.loggedCount == 0 ? "No output logged in the last 24 hours." : "\(recent.loggedCount) output \(recent.loggedCount == 1 ? "entry" : "entries") · \(recent.totalLoggedML.formatted()) mL logged in the last 24 hours.").font(.caption)
                    Text("Logged totals may be incomplete. Recent flags are always checked locally; no volume-based health conclusion is made.").font(.caption).foregroundStyle(Theme.muted)
                } header: { Text("Recent context") }
                if guardrail == nil {
                    Section("Guidance method") {
                        if AppRuntime.isolatedDemo { Label("Demo stays offline", systemImage: "wifi.slash") }
                        else { Picker("Method", selection: $mode) { ForEach(GuidanceMode.allCases) { Text($0.rawValue).tag($0) } }.accessibilityIdentifier("guidance-mode") }
                        if mode == .offline {
                            Text(GuidanceContent.offlineNote).font(.caption)
                            DisclosureGroup("Example scenario") {
                                Picker("Scenario", selection: $example) { ForEach(GuidanceExample.allCases) { Text($0.rawValue).tag($0) } }.accessibilityIdentifier("guidance-example")
                            }
                        } else {
                            Text("For your approved setup: sends this photo and limited recent output/symptom context after consent. No names, notes, exact dates, foods or supplies.").font(.caption)
                            NavigationLink("AI settings & local configuration") { GuidanceSettingsView() }
                        }
                        if !service.hasConsent(mode: mode, context: context) {
                            Button("Review permission") { consentSheet = true }.frame(minHeight: 44).disabled(mode == .groq && !service.configured).accessibilityIdentifier("review-guidance-consent")
                        } else { Label(mode == .offline ? "Offline example permission saved" : "Groq test consent saved", systemImage: "checkmark.shield").font(.caption) }
                    }
                    Section {
                        Button {
                            anchor = Date(); task?.cancel()
                            task = Task { await service.begin(photoID: photoID, mode: mode, example: example, symptoms: symptoms, context: context) }
                        } label: {
                            HStack { Spacer(); if service.busy { ProgressView() } else { Text(mode == .offline ? "Show offline example" : "Send photo to Groq").fontWeight(.semibold) }; Spacer() }.frame(minHeight: 44)
                        }.disabled(service.busy || !symptoms.complete || !service.hasConsent(mode: mode, context: context) || (mode == .groq && !service.configured)).accessibilityIdentifier("run-guidance")
                        if service.busy { Button("Cancel request", role: .cancel) { cancel() }.accessibilityIdentifier("cancel-guidance") }
                        if let result = service.result { GuidanceOutcomeView(outcome: result, example: service.exampleResult, localOnly: false) }
                    }
                }
                if let status = service.status { Section { Text(status).font(.caption).accessibilityIdentifier("guidance-status") } }
                Section { SourceLabel(source: GuidanceContent.source); SourceLabel(source: GuidanceContent.pediatric) }
            } else { ContentUnavailableView("Photo no longer in this journal", systemImage: "photo", description: Text("No request will be made.")) }
        }.scrollContentBackground(.hidden).background(Theme.paper).navigationTitle("Photo guidance").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $consentSheet) { GuidanceConsentView(mode: mode) }
            .onAppear { cancel(); anchor = Date() }
            .onDisappear { cancel() }
            .onChange(of: symptoms) { _, _ in cancel() }
            .onChange(of: mode) { _, _ in cancel() }
            .onChange(of: example) { _, _ in cancel() }
            .onChange(of: GuidanceContextBuilder.revision(outputs: outputs)) { _, _ in cancel() }
            .onChange(of: photo?.snapshot) { _, _ in cancel() }
            .onChange(of: consents.map { "\($0.id)-\($0.revokedAt?.description ?? "active")" }) { _, _ in if !service.hasConsent(mode: mode, context: context) { cancel() } }
            .onChange(of: scenePhase) { _, phase in if phase != .active { cancel() } else { anchor = Date() } }
    }
    private func answer(_ label: String, value: Binding<SymptomAnswer>, id: String) -> some View {
        VStack(alignment: .leading, spacing: 8) { Text(label); Picker(label, selection: value) { ForEach(SymptomAnswer.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).accessibilityIdentifier(id) }.padding(.vertical, 4)
    }
    private func cancel() { task?.cancel(); task = nil; service.cancel() }
}
struct GuidanceOutcomeView: View {
    let outcome: GuidanceOutcome
    let example: Bool
    let localOnly: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Image(systemName: outcome.disposition == .carePlan ? "text.bubble" : "exclamationmark.triangle.fill").accessibilityHidden(true)
                Text(outcome.title).accessibilityIdentifier("guidance-result-title")
            }.font(.headline).foregroundStyle(outcome.disposition == .carePlan ? Theme.forest : Theme.ink)
            Text(localOnly ? "Local safety prompt. No AI request was sent." : example ? GuidanceContent.offlineNote : GuidanceContent.liveNote).font(.caption).fontWeight(.semibold)
            Text(outcome.detail).font(.subheadline).accessibilityIdentifier("guidance-result-detail")
            if !outcome.features.isEmpty {
                Text(example ? "Example visual notes" : "Unverified visual notes").font(.caption.weight(.semibold))
                ForEach(outcome.features, id: \.rawValue) { Text($0.text).font(.subheadline) }
            }
            ForEach(outcome.steps, id: \.rawValue) { Text($0.text).font(.subheadline) }
            Text(GuidanceContent.disclaimer).font(.caption).foregroundStyle(Theme.muted).accessibilityIdentifier("guidance-disclaimer")
        }.padding(12).background(outcome.disposition == .carePlan ? Theme.sage : Theme.apricot.opacity(0.18), in: RoundedRectangle(cornerRadius: 12))
    }
}
struct GuidanceConsentView: View {
    let mode: GuidanceMode
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var understood = false
    @State private var adult = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(mode == .offline ? "A fixed educational example" : "Before sending to Groq").font(.headline)
                    Text(mode == .offline ? GuidanceContent.offlineNote : GuidanceContent.consent)
                    if mode == .groq {
                        Text("Provider: Groq · Model: \(GuidanceContent.model). Use only data you are authorized to send under your approved setup. This is not a validated clinical assessment.").font(.caption)
                        Link("Groq data policy", destination: URL(string: "https://console.groq.com/docs/your-data")!)
                        Toggle("I am an adult authorized for this approved setup", isOn: $adult).accessibilityIdentifier("guidance-adult")
                    }
                    Text(GuidanceContent.disclaimer).font(.caption)
                    Toggle(mode == .offline ? "I understand this does not assess my photo" : "I understand what will be sent and agree", isOn: $understood).accessibilityIdentifier("guidance-consent-toggle")
                }
                if let error { Text(error).font(.caption).foregroundStyle(.red) }
            }.navigationTitle("Your choice").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Not now") { dismiss() }.accessibilityIdentifier("decline-guidance-consent") }
                    ToolbarItem(placement: .confirmationAction) { Button("Allow") { grant() }.disabled(!understood || (mode == .groq && !adult)).accessibilityIdentifier("allow-guidance-consent") }
                }
        }
    }
    private func grant() { do { try GuidanceCoordinator.shared.grant(mode: mode, context: context); dismiss() } catch { self.error = error.localizedDescription } }
}
