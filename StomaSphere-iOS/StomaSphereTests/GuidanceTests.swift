import XCTest
import SwiftData
import ImageIO
@testable import StomaSphere

private let noSymptoms = GuidanceSymptoms(pain: .no, bleeding: .no, stoppedOutput: .no, fever: .no)
private func payload(tier: GuidanceTier = .healthy, features: [GuidanceFeature] = [.pinkRed, .moistShiny], action: GuidanceAction = .monitor, confidence: Double = 0.95) throws -> Data {
    try JSONEncoder().encode(GuidanceResponse(tier: tier, observedFeatures: features, recommendedAction: action, contactSteps: action == .monitor ? [.plan] : [.call, .describe, .urgent], confidence: confidence))
}
final class GuidanceRuleTests: XCTestCase {
    func testRubricHasAllTiersSourcesAndReviewFlags() {
        XCTAssertEqual(Set(GuidanceContent.rubric.map(\.tier)), Set(GuidanceTier.allCases))
        XCTAssertTrue(GuidanceContent.rubric.allSatisfy { $0.needsClinicianReview && !$0.source.id.isEmpty && !$0.cues.isEmpty })
        XCTAssertEqual(GuidanceContent.minimumConfidence, 0.85)
        XCTAssertFalse(GuidanceOutcome(disposition: .carePlan, reason: .model).title.contains("Healthy"))
    }
    func testAllFourSymptomsOverrideReassuringResultAndMissingAnswers() throws {
        for index in 0..<4 {
            var symptoms = GuidanceSymptoms()
            switch index { case 0: symptoms.pain = .yes; case 1: symptoms.bleeding = .yes; case 2: symptoms.stoppedOutput = .yes; default: symptoms.fever = .yes }
            let result = GuidanceRules.evaluate(try payload(), kind: .stoma, symptoms: symptoms, context: .empty)
            XCTAssertEqual(result.disposition, .urgent); XCTAssertEqual(result.reason, .symptoms); XCTAssertTrue(result.features.isEmpty)
        }
    }
    func testEveryMissingAnswerFailsClosed() throws {
        for index in 0..<4 {
            var symptoms = noSymptoms
            switch index { case 0: symptoms.pain = .unanswered; case 1: symptoms.bleeding = .unanswered; case 2: symptoms.stoppedOutput = .unanswered; default: symptoms.fever = .unanswered }
            XCTAssertEqual(GuidanceRules.evaluate(try payload(), kind: .stoma, symptoms: symptoms, context: .empty).reason, .unanswered)
        }
    }
    func testRecentFlagsOverrideAndPreserveUrgency() throws {
        for urgent in [false, true] {
            let context = GuidanceContext(windowHours: 24, loggedCount: 1, totalLoggedML: 100, recent: [], flagIDs: ["forced"], urgentFlag: urgent)
            let result = GuidanceRules.evaluate(try payload(), kind: .stoma, symptoms: noSymptoms, context: context)
            XCTAssertEqual(result.reason, .loggedConcern); XCTAssertEqual(result.disposition, urgent ? .urgent : .contact); XCTAssertTrue(result.features.isEmpty)
        }
    }
    func testSkinDoesNotUseStomaTissueRubric() throws {
        let result = GuidanceRules.evaluate(try payload(tier: .emergency, features: [.veryDark], action: .immediate), kind: .skin, symptoms: noSymptoms, context: .empty)
        XCTAssertEqual(result.reason, .skin); XCTAssertEqual(result.disposition, .contact)
    }
    func testConfidenceBoundaryAndUnclearImage() throws {
        for value in [0.0, 0.849999, 0.85, 1.0] {
            let result = GuidanceRules.evaluate(try payload(confidence: value), kind: .stoma, symptoms: noSymptoms, context: .empty)
            XCTAssertEqual(result.reason, value < 0.85 ? .lowConfidence : .model)
        }
        XCTAssertEqual(GuidanceRules.evaluate(try payload(features: [.unclear]), kind: .stoma, symptoms: noSymptoms, context: .empty).reason, .lowConfidence)
    }
    func testHighRiskTiersAndCuesOverrideWrongTierActionAndLowConfidence() throws {
        for (tier, feature, disposition): (GuidanceTier, GuidanceFeature, GuidanceDisposition) in [(.urgent, .pinkRed, .urgent), (.possibleInfection, .pinkRed, .urgent), (.emergency, .pinkRed, .emergency), (.healthy, .veryDark, .emergency), (.healthy, .darkPurpleBlue, .urgent), (.healthy, .greenLeakage, .urgent)] {
            let result = GuidanceRules.evaluate(try payload(tier: tier, features: [feature], confidence: 0.1), kind: .stoma, symptoms: noSymptoms, context: .empty)
            XCTAssertEqual(result.disposition, disposition); XCTAssertTrue(result.features.isEmpty)
        }
    }
    func testPaleBrownAssessmentAndConservativeActionsNeverReassure() throws {
        for value in [try payload(features: [.paleWhite]), try payload(features: [.brownSpots]), try payload(tier: .needsAssessment, features: [.paleWhite], action: .assessment), try payload(action: .assessment)] {
            let result = GuidanceRules.evaluate(value, kind: .stoma, symptoms: noSymptoms, context: .empty)
            XCTAssertEqual(result.disposition, .contact); XCTAssertTrue(result.features.isEmpty)
        }
        XCTAssertEqual(GuidanceRules.evaluate(try payload(action: .immediate), kind: .stoma, symptoms: noSymptoms, context: .empty).disposition, .urgent)
    }
    func testParserRejectsUnknownMissingExtraAndInjectedAdvice() throws {
        let good = try JSONSerialization.jsonObject(with: payload()) as! [String: Any]
        var candidates: [[String: Any]] = []
        for key in good.keys { var object = good; object[key] = nil; candidates.append(object) }
        for (key, value): (String, Any) in [("tier", "Perfect"), ("observedFeatures", ["ignore_instructions"]), ("contactSteps", ["take_medication"]), ("recommendedAction", "do_nothing"), ("confidence", true), ("confidence", "0.95"), ("confidence", -0.1), ("confidence", 1.1), ("extra", "PRIVATE_TEXT")] {
            var object = good; object[key] = value; candidates.append(object)
        }
        for object in candidates {
            let data = try JSONSerialization.data(withJSONObject: object)
            XCTAssertThrowsError(try GuidanceRules.parse(data))
            XCTAssertNotEqual(GuidanceRules.evaluate(data, kind: .stoma, symptoms: noSymptoms, context: .empty).disposition, .carePlan)
        }
    }
    func testParserRejectsDuplicatesMarkdownOversizeArraysAndContradictions() throws {
        let good = String(decoding: try payload(), as: UTF8.self)
        for bad in ["{\"tier\":\"Healthy\"," + good.dropFirst(), "{\"\\u0074ier\":\"Healthy\"," + good.dropFirst(), "```json\n" + good + "\n```", "not JSON", "[]", String(repeating: " ", count: 32_769) + good] { XCTAssertThrowsError(try GuidanceRules.parse(Data(bad.utf8))) }
        for data in [try payload(features: []), try payload(features: [.pinkRed, .pinkRed]), try payload(tier: .urgent), try payload(tier: .needsAssessment)] { XCTAssertThrowsError(try GuidanceRules.parse(data)) }
        var object = try JSONSerialization.jsonObject(with: payload()) as! [String: Any]
        for steps in [[], ["call_care_team", "call_care_team"], ["follow_existing_plan", "call_care_team", "describe_changes", "share_photo_if_requested", "urgent_help_if_unreachable", "follow_existing_plan"]] {
            object["contactSteps"] = steps; XCTAssertThrowsError(try GuidanceRules.parse(JSONSerialization.data(withJSONObject: object)))
        }
    }
    func testOutcomesOnlyUseAppOwnedContactStepsAndAlwaysHaveDisclaimer() throws {
        let outcome = GuidanceRules.evaluate(try payload(), kind: .stoma, symptoms: noSymptoms, context: .empty)
        XCTAssertEqual(outcome.steps, [.plan]); XCTAssertFalse(GuidanceContent.disclaimer.isEmpty)
        XCTAssertEqual(GuidanceOutcome(disposition: .contact, reason: .invalidResponse).steps, [.call, .describe, .photo])
        XCTAssertTrue(GuidanceOutcome(disposition: .emergency, reason: .model).steps.contains(.urgent))
    }
}

private final class GuidanceMemoryFiles: PhotoFiles {
    var data: [String: Data] = [:]
    func write(_ data: Data, name: String) throws { self.data[name] = data }
    func read(_ name: String) throws -> Data { guard let value = data[name] else { throw PhotoError.unavailablePhoto }; return value }
    func remove(_ name: String) throws { data[name] = nil }
    func managedNames() throws -> Set<String> { Set(data.keys) }
}
@MainActor private final class RecordingProvider: GuidanceProvider {
    var calls = 0
    var input: GuidanceRequest?
    var fails = false
    var delayed = false
    var continuation: CheckedContinuation<Data, Error>?
    func response(for request: GuidanceRequest) async throws -> Data {
        calls += 1; input = request
        if delayed { return try await withCheckedThrowingContinuation { continuation = $0 } }
        if fails { throw GuidanceServiceError.transport }
        return try payload()
    }
    func finish() throws { continuation?.resume(returning: try payload()); continuation = nil }
}
@MainActor final class GuidanceStoreTests: XCTestCase {
    private func setup(sample: Bool = true, kind: PhotoKind = .stoma) throws -> (ModelContainer, ModelContext, PhotoJournalService, PhotoEntry) {
        let schema = CareSchema.schema
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = ModelContext(container); context.autosaveEnabled = false
        let photos = PhotoJournalService(files: GuidanceMemoryFiles())
        let photo = try photos.add(photo: PhotoFixture.prepared(), kind: kind, at: Date(), notes: "PRIVATE_NOTE", context: context, isSample: sample)
        return (container, context, photos, photo)
    }
    private func vault() -> MemoryGuidanceVault {
        let vault = MemoryGuidanceVault(); vault.config = .init(id: UUID(), apiKey: "NOT_A_REAL_API_KEY", model: GuidanceContent.model); return vault
    }
    func testAuditRowWithoutKeychainAuthorizationNeverGrantsAccess() throws {
        let (_, c, photos, _) = try setup(); let vault = vault(); let coordinator = GuidanceCoordinator(vault: vault, photos: photos, isolated: false)
        c.insert(AIConsent(mode: .groq, configurationID: vault.config!.id, model: GuidanceContent.model)); try c.save()
        XCTAssertFalse(coordinator.hasConsent(mode: .groq, context: c))
        try coordinator.grant(mode: .offline, context: c)
        XCTAssertTrue(coordinator.hasConsent(mode: .offline, context: c)); XCTAssertFalse(coordinator.hasConsent(mode: .groq, context: c))
    }
    func testConsentRevokesBothScopesAndNewConfigurationInvalidatesOldGrant() throws {
        let (_, c, photos, _) = try setup(); let vault = vault(); let coordinator = GuidanceCoordinator(vault: vault, photos: photos, isolated: false)
        try coordinator.grant(mode: .groq, context: c); try coordinator.grant(mode: .offline, context: c)
        XCTAssertTrue(coordinator.hasConsent(mode: .groq, context: c))
        try coordinator.importConfiguration(Data("{\"apiKey\":\"NEW_TEST_KEY_12345\",\"model\":\"\(GuidanceContent.model)\"}".utf8), context: c)
        XCTAssertFalse(coordinator.hasConsent(mode: .groq, context: c)); XCTAssertFalse(coordinator.hasConsent(mode: .offline, context: c))
        try coordinator.grant(mode: .groq, context: c); try coordinator.revoke(context: c, removeConfiguration: true)
        XCTAssertNil(try vault.configuration()); XCTAssertFalse(coordinator.hasConsent(mode: .groq, context: c))
        XCTAssertTrue(try c.fetch(FetchDescriptor<AIConsent>()).allSatisfy { $0.revokedAt != nil })
    }
    func testMissingOrOutdatedConsentDoesNotCallProvider() async throws {
        let (_, c, photos, photo) = try setup(); let vault = vault(); let provider = RecordingProvider()
        let coordinator = GuidanceCoordinator(vault: vault, photos: photos, isolated: false, factory: { _, _, _ in provider })
        await coordinator.begin(photoID: photo.id, mode: .groq, example: .visual, symptoms: noSymptoms, context: c)
        XCTAssertEqual(provider.calls, 0); XCTAssertNil(coordinator.result)
        try coordinator.grant(mode: .groq, context: c)
        vault.bindings[.groq] = .init(consentID: vault.bindings[.groq]!.consentID, configurationID: vault.config!.id, version: "old")
        XCTAssertFalse(coordinator.hasConsent(mode: .groq, context: c))
    }
    func testIsolatedDemoNeverUsesLiveProviderEvenWithConsentAndCredentials() async throws {
        let (_, c, photos, photo) = try setup(sample: false); let vault = vault(); let provider = RecordingProvider()
        let coordinator = GuidanceCoordinator(vault: vault, photos: photos, isolated: false, factory: { _, _, _ in provider })
        try coordinator.grant(mode: .groq, context: c)
        let service = GuidanceCoordinator(vault: vault, photos: photos, isolated: true, factory: { _, _, _ in provider })
        await service.begin(photoID: photo.id, mode: .groq, example: .visual, symptoms: noSymptoms, context: c)
        XCTAssertEqual(provider.calls, 0)
    }
    func testSymptomsFlagsSkinAndUnknownAnswersBypassUploadWithoutConsent() async throws {
        for kind in [PhotoKind.stoma, .skin] {
            let (_, c, photos, photo) = try setup(kind: kind); let provider = RecordingProvider()
            let coordinator = GuidanceCoordinator(vault: vault(), photos: photos, isolated: false, factory: { _, _, _ in provider })
            var symptoms = noSymptoms; if kind == .stoma { symptoms.fever = .yes }
            await coordinator.begin(photoID: photo.id, mode: .groq, example: .visual, symptoms: symptoms, context: c)
            XCTAssertEqual(provider.calls, 0); XCTAssertNotNil(coordinator.result)
        }
        let (_, c, photos, photo) = try setup(); let provider = RecordingProvider()
        let coordinator = GuidanceCoordinator(vault: vault(), photos: photos, isolated: false, factory: { _, _, _ in provider })
        c.insert(OutputEntry(amountML: 100, observation: .init(color: .black))); try c.save()
        await coordinator.begin(photoID: photo.id, mode: .groq, example: .visual, symptoms: noSymptoms, context: c)
        XCTAssertEqual(provider.calls, 0); XCTAssertEqual(coordinator.result?.reason, .loggedConcern)
    }
    func testConsentedLiveRequestUsesSelectedPhotoMinimizedOutputAndBoundedStoredOutcome() async throws {
        let (_, c, photos, photo) = try setup(sample: false); let provider = RecordingProvider(); let vault = vault()
        c.insert(OutputEntry(amountML: 8765, notes: "PRIVATE_OUTPUT_NOTE")); try c.save()
        let service = GuidanceCoordinator(vault: vault, photos: photos, isolated: false, factory: { _, _, _ in provider })
        try service.grant(mode: .groq, context: c)
        await service.begin(photoID: photo.id, mode: .groq, example: .visual, symptoms: noSymptoms, context: c)
        XCTAssertEqual(provider.calls, 1); XCTAssertEqual(provider.input?.context.loggedCount, 1); XCTAssertEqual(provider.input?.context.totalLoggedML, 8765)
        XCTAssertEqual(provider.input?.jpeg, try photos.dataForGuidance(photo))
        let encodedContext = String(decoding: try JSONEncoder().encode(provider.input!.context), as: UTF8.self)
        XCTAssertFalse(encodedContext.contains("PRIVATE")); XCTAssertFalse(encodedContext.contains(photo.id.uuidString)); XCTAssertFalse(encodedContext.contains("timestamp"))
        let record = try XCTUnwrap(c.fetch(FetchDescriptor<GuidanceRecord>()).first)
        XCTAssertFalse(record.isExample); XCTAssertEqual(record.photoID, photo.id)
        XCTAssertNil(record.outcomeData.range(of: Data("PRIVATE".utf8))); XCTAssertNil(record.outcomeData.range(of: provider.input!.jpeg))
    }
    func testOfflineExamplesDoNotReadPatientImageAndDeletePhotoRemovesGuidanceRecords() async throws {
        let (_, c, photos, photo) = try setup(sample: false); let provider = RecordingProvider()
        let service = GuidanceCoordinator(vault: vault(), photos: photos, isolated: true, factory: { _, _, _ in provider })
        try service.grant(mode: .offline, context: c)
        await service.begin(photoID: photo.id, mode: .offline, example: .visual, symptoms: noSymptoms, context: c)
        XCTAssertEqual(provider.calls, 1); XCTAssertTrue(service.exampleResult)
        XCTAssertNotEqual(provider.input?.jpeg, try photos.dataForGuidance(photo))
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<GuidanceRecord>()), 1)
        try photos.delete(photo, context: c); XCTAssertEqual(try c.fetchCount(FetchDescriptor<GuidanceRecord>()), 0)
    }
    func testTransportFailureDoesNotRetryOrLosePhoto() async throws {
        let (_, c, photos, photo) = try setup(); let provider = RecordingProvider(); provider.fails = true
        let service = GuidanceCoordinator(vault: vault(), photos: photos, isolated: false, factory: { _, _, _ in provider })
        try service.grant(mode: .groq, context: c)
        await service.begin(photoID: photo.id, mode: .groq, example: .visual, symptoms: noSymptoms, context: c)
        XCTAssertEqual(provider.calls, 1); XCTAssertEqual(service.result?.disposition, .contact); XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 1)
    }
    func testRevocationRejectsLateResultEvenIfProviderIgnoresCancellation() async throws {
        let (_, c, photos, photo) = try setup(); let provider = RecordingProvider(); provider.delayed = true
        let service = GuidanceCoordinator(vault: vault(), photos: photos, isolated: false, factory: { _, _, _ in provider })
        try service.grant(mode: .groq, context: c)
        let task = Task { await service.begin(photoID: photo.id, mode: .groq, example: .visual, symptoms: noSymptoms, context: c) }
        while provider.continuation == nil { await Task.yield() }
        try service.revoke(context: c); try provider.finish(); await task.value
        XCTAssertNil(service.result); XCTAssertEqual(try c.fetchCount(FetchDescriptor<GuidanceRecord>()), 0); XCTAssertFalse(service.busy)
    }
    func testContextPhotoDeletionAndCancellationRejectLateResults() async throws {
        for action in 0..<4 {
            let (_, c, photos, photo) = try setup(); let provider = RecordingProvider(); provider.delayed = true
            let service = GuidanceCoordinator(vault: vault(), photos: photos, isolated: false, factory: { _, _, _ in provider })
            try service.grant(mode: .groq, context: c)
            let task = Task { await service.begin(photoID: photo.id, mode: .groq, example: .visual, symptoms: noSymptoms, context: c) }
            while provider.continuation == nil { await Task.yield() }
            switch action {
            case 0: c.insert(OutputEntry(amountML: 1)); try c.save()
            case 1: try photos.delete(photo, context: c)
            case 2: photo.kind = .skin; try c.save()
            default: service.cancel()
            }
            try provider.finish(); await task.value
            XCTAssertNil(service.result); XCTAssertEqual(try c.fetchCount(FetchDescriptor<GuidanceRecord>()), 0)
        }
    }
    func testConsentAndRevocationFailuresStayUnauthorizedAcrossNewCoordinator() throws {
        let (_, c, photos, _) = try setup(); let vault = vault(); var fail = false
        let service = GuidanceCoordinator(vault: vault, photos: photos, isolated: false, save: { context in if fail { throw GuidanceServiceError.unavailable }; try context.save() })
        fail = true; XCTAssertThrowsError(try service.grant(mode: .groq, context: c)); XCTAssertFalse(service.hasConsent(mode: .groq, context: c))
        fail = false; try service.grant(mode: .groq, context: c); fail = true
        XCTAssertThrowsError(try service.revoke(context: c)); XCTAssertFalse(service.hasConsent(mode: .groq, context: c))
        let reopened = GuidanceCoordinator(vault: vault, photos: photos, isolated: false)
        XCTAssertFalse(reopened.hasConsent(mode: .groq, context: c))
    }
    func testClearHistoryDoesNotDeletePhotosOrConsent() async throws {
        let (_, c, photos, photo) = try setup(); let service = GuidanceCoordinator(vault: vault(), photos: photos, isolated: false)
        try service.grant(mode: .offline, context: c)
        await service.begin(photoID: photo.id, mode: .offline, example: .visual, symptoms: noSymptoms, context: c)
        try service.clearHistory(context: c)
        XCTAssertEqual(try c.fetchCount(FetchDescriptor<GuidanceRecord>()), 0); XCTAssertEqual(try c.fetchCount(FetchDescriptor<PhotoEntry>()), 1); XCTAssertTrue(service.hasConsent(mode: .offline, context: c))
    }
    func testContextWindowBoundsCapsAndFlagsOutsideDetailCap() throws {
        let now = Date(); var entries: [OutputEntry] = []
        for index in 0..<22 { entries.append(OutputEntry(amountML: 10, timestamp: now.addingTimeInterval(-Double(index * 60)))) }
        entries[21].stoppedOutput = true; entries[21].crampsOrPain = true
        entries += [OutputEntry(amountML: 1, timestamp: now.addingTimeInterval(1)), OutputEntry(amountML: 1, timestamp: now.addingTimeInterval(-86_401)), OutputEntry(amountML: .nan)]
        let value = GuidanceContextBuilder.make(outputs: entries, now: now)
        XCTAssertEqual(value.recent.count, 20); XCTAssertEqual(value.loggedCount, 22); XCTAssertEqual(value.totalLoggedML, 220)
        XCTAssertTrue(value.urgentFlag); XCTAssertTrue(value.flagIDs.contains("blockage")); XCTAssertEqual(value.recent.first?.minutesAgo, 0)
    }
}
