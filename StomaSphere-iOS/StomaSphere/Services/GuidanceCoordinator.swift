import Foundation
import SwiftData
import Observation

typealias GuidanceFactory = @MainActor (GuidanceMode, GuidanceExample, GuidanceConfiguration?) throws -> any GuidanceProvider
@MainActor @Observable final class GuidanceCoordinator {
    static let shared = GuidanceCoordinator(vault: AppRuntime.isolatedDemo ? MemoryGuidanceVault() : KeychainGuidanceVault())
    static let offlineID = UUID(uuidString: "00000000-0000-0000-0000-000000000004")!
    private(set) var result: GuidanceOutcome?
    private(set) var busy = false
    private(set) var status: String?
    private(set) var exampleResult = true
    private(set) var revision = 0
    @ObservationIgnored private let vault: any GuidanceVault
    @ObservationIgnored private let photos: PhotoJournalService
    @ObservationIgnored private let save: (ModelContext) throws -> Void
    @ObservationIgnored private let factory: GuidanceFactory
    @ObservationIgnored private var pending: Task<Data, Error>?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var blocked = false
    @ObservationIgnored private let isolated: Bool
    init(vault: any GuidanceVault, photos: PhotoJournalService? = nil, isolated: Bool = AppRuntime.isolatedDemo,
         save: @escaping (ModelContext) throws -> Void = { try $0.save() },
         factory: @escaping GuidanceFactory = { mode, example, configuration in
             if mode == .offline { return MockGuidanceProvider(example: example) }
             guard let configuration else { throw GuidanceServiceError.configuration }
             return GroqVisionProvider(config: configuration)
         }) {
        self.vault = vault; self.photos = photos ?? .shared; self.isolated = isolated; self.save = save; self.factory = factory
    }
    var configured: Bool { _ = revision; return !isolated && (try? vault.configuration()) != nil }
    func cancel(clear: Bool = true) {
        generation = UUID(); pending?.cancel(); pending = nil; busy = false
        if clear { result = nil; status = nil }
    }
    private func binding(mode: GuidanceMode) throws -> (UUID, String) {
        if mode == .offline { return (Self.offlineID, "fixed-example") }
        guard !isolated, let config = try vault.configuration() else { throw GuidanceServiceError.configuration }
        return (config.id, config.model)
    }
    func hasConsent(mode: GuidanceMode, context: ModelContext) -> Bool {
        _ = revision
        guard !blocked, let (configID, model) = try? binding(mode: mode), let token = try? vault.authorization(mode), token.version == GuidanceContent.consentVersion, token.configurationID == configID,
              let rows = try? context.fetch(FetchDescriptor<AIConsent>()) else { return false }
        return rows.contains { $0.id == token.consentID && $0.scopeRaw == mode.rawValue && $0.configurationID == configID && $0.model == model && $0.version == token.version && $0.revokedAt == nil }
    }
    func grant(mode: GuidanceMode, context: ModelContext) throws {
        guard !blocked else { throw GuidanceServiceError.secureStorage }
        let (configID, model) = try binding(mode: mode)
        // Remove any previous authorization before writing a new audit row.
        try vault.authorize(mode, binding: nil)
        let rows = try context.fetch(FetchDescriptor<AIConsent>())
        rows.filter { $0.scopeRaw == mode.rawValue && $0.revokedAt == nil }.forEach { $0.revokedAt = Date() }
        let consent = AIConsent(mode: mode, configurationID: configID, model: model); context.insert(consent)
        do {
            try save(context)
            try vault.authorize(mode, binding: .init(consentID: consent.id, configurationID: configID, version: GuidanceContent.consentVersion))
            revision += 1; status = mode == .offline ? "Offline examples enabled. Nothing is uploaded." : "Consent saved. Each upload still requires your tap."
        } catch { context.rollback(); throw GuidanceServiceError.secureStorage }
    }
    func revoke(context: ModelContext, removeConfiguration: Bool = false) throws {
        cancel(); blocked = true; revision += 1
        var failed = false
        // Attempt both stores independently. Either a missing token or a revoked audit blocks later requests.
        for mode in GuidanceMode.allCases { do { try vault.authorize(mode, binding: nil) } catch { failed = true } }
        if removeConfiguration { do { try vault.setConfiguration(nil) } catch { failed = true } }
        do {
            let rows = try context.fetch(FetchDescriptor<AIConsent>())
            rows.filter { $0.revokedAt == nil }.forEach { $0.revokedAt = Date() }
            try save(context)
        } catch { context.rollback(); failed = true }
        if failed { status = "Requests are blocked for this session. Revocation could not be fully saved; unlock and retry."; throw GuidanceServiceError.secureStorage }
        blocked = false; status = "Consent revoked. Future requests are blocked until you consent again."
    }
    func importConfiguration(_ data: Data, context: ModelContext) throws {
        guard ReleaseScope.experimentalFeatures, !isolated else { throw GuidanceServiceError.configuration }
        let config = try GuidanceConfiguration.imported(data)
        try revoke(context: context)
        try vault.setConfiguration(config); revision += 1; status = "Configuration saved in device-only Keychain. Live testing needs new consent."
    }
    func clearHistory(context: ModelContext) throws {
        cancel()
        do { try context.fetch(FetchDescriptor<GuidanceRecord>()).forEach(context.delete); try save(context); status = "Local guidance history removed." }
        catch { context.rollback(); throw GuidanceServiceError.unavailable }
    }
    func begin(photoID: UUID, mode: GuidanceMode, example: GuidanceExample, symptoms: GuidanceSymptoms, context: ModelContext, now: Date = Date()) async {
        guard ReleaseScope.experimentalFeatures else { status = ReleaseScope.aiDisclosure; return }
        cancel(); let run = generation; busy = true; exampleResult = mode == .offline
        defer { if generation == run { busy = false; pending = nil } }
        do {
            guard let photo = try context.fetch(FetchDescriptor<PhotoEntry>()).first(where: { $0.id == photoID && !$0.pendingDeletion }) else { throw GuidanceServiceError.unavailable }
            let snapshot = photo.snapshot, filename = photo.fileName
            let outputEntries = try context.fetch(FetchDescriptor<OutputEntry>())
            let inputRevision = GuidanceContextBuilder.revision(outputs: outputEntries)
            let localContext = GuidanceContextBuilder.make(outputs: outputEntries, now: now)
            if let guardrail = GuidanceRules.preflight(kind: photo.kind, symptoms: symptoms, context: localContext) {
                try publish(guardrail, photoID: photoID, mode: mode, model: "local-guardrail", example: false, context: context); return
            }
            guard hasConsent(mode: mode, context: context) else { status = GuidanceServiceError.consent.localizedDescription; return }
            let authorization = try vault.authorization(mode)
            let config = mode == .groq ? try vault.configuration() : nil
            if mode == .groq {
                guard !isolated else {
                    status = "Demo/test mode cannot upload photos. Use the offline example."; return
                }
            }
            // Offline mocks do not consume patient images. Live requests use only the consented, minimized context.
            let jpeg = mode == .offline ? try DemoPhotoArtwork.data(kind: .stoma, index: 4) : try photos.dataForGuidance(photo)
            let input = GuidanceRequest(jpeg: jpeg, symptoms: symptoms, context: localContext)
            let provider = try factory(mode, example, config)
            let work = Task { try await provider.response(for: input) }; pending = work
            let data = try await work.value
            guard generation == run, !Task.isCancelled, hasConsent(mode: mode, context: context), try vault.authorization(mode) == authorization,
                  let current = try context.fetch(FetchDescriptor<PhotoEntry>()).first(where: { $0.id == photoID && !$0.pendingDeletion }), current.snapshot == snapshot, current.fileName == filename,
                  GuidanceContextBuilder.revision(outputs: try context.fetch(FetchDescriptor<OutputEntry>())) == inputRevision else {
                if generation == run { status = "Context or permission changed. Nothing was saved; start again if needed." }; return
            }
            let outcome = GuidanceRules.evaluate(data, kind: photo.kind, symptoms: symptoms, context: localContext)
            try publish(outcome, photoID: photoID, mode: mode, model: config?.model ?? "fixed-example", example: mode == .offline, context: context)
        } catch is CancellationError { if generation == run { status = GuidanceServiceError.cancelled.localizedDescription } }
        catch {
            guard generation == run, !Task.isCancelled else { return }
            result = .init(disposition: .contact, reason: .unavailable); status = GuidanceServiceError.unavailable.localizedDescription
        }
    }
    private func publish(_ outcome: GuidanceOutcome, photoID: UUID, mode: GuidanceMode, model: String, example: Bool, context: ModelContext) throws {
        result = outcome; exampleResult = example
        let record = try GuidanceRecord(photoID: photoID, mode: mode, model: model, example: example, outcome: outcome)
        context.insert(record)
        do { try save(context); status = "Saved locally." }
        catch { context.rollback(); status = "This result could not be saved. Your photo is kept." }
    }
}
