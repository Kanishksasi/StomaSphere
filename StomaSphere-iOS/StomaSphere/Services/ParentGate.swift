import Foundation
import Observation
import Security
import CommonCrypto

struct ParentPINRecord: Codable, Equatable {
    let salt: Data
    let digest: Data
    let rounds: UInt32
    var failures = 0
    var blockedUntil: Date?
    func validate() throws {
        guard salt.count == 16, digest.count == 32, rounds == RewardContent.pinRounds, (0..<RewardContent.pinAttempts).contains(failures), blockedUntil?.timeIntervalSince1970.isFinite != false else { throw RewardError.secureStorage }
    }
}
enum ParentPINHasher {
    static func valid(_ pin: String) -> Bool { pin.utf8.count == RewardContent.pinLength && pin.utf8.allSatisfy { (48...57).contains($0) } }
    static func derive(_ pin: String, salt: Data, rounds: UInt32 = RewardContent.pinRounds) throws -> Data {
        guard valid(pin), salt.count == 16, rounds == RewardContent.pinRounds else { throw RewardError.invalidPIN }
        var result = [UInt8](repeating: 0, count: 32)
        let status = pin.withCString { password in salt.withUnsafeBytes { bytes in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, pin.utf8.count, bytes.bindMemory(to: UInt8.self).baseAddress!, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &result, result.count)
        } }
        guard status == kCCSuccess else { throw RewardError.secureStorage }; return Data(result)
    }
    static func create(_ pin: String) throws -> ParentPINRecord {
        var salt = [UInt8](repeating: 0, count: 16)
        guard SecRandomCopyBytes(kSecRandomDefault, salt.count, &salt) == errSecSuccess else { throw RewardError.secureStorage }
        return try .init(salt: Data(salt), digest: derive(pin, salt: Data(salt)), rounds: RewardContent.pinRounds)
    }
    static func matches(_ pin: String, record: ParentPINRecord) throws -> Bool {
        try record.validate(); guard valid(pin) else { return false }
        let actual = try derive(pin, salt: record.salt)
        var difference: UInt8 = 0
        for (a, b) in zip(actual, record.digest) { difference |= a ^ b }
        return difference == 0
    }
}
@MainActor protocol ParentPINVault { func read() throws -> ParentPINRecord?; func write(_ record: ParentPINRecord) throws }
@MainActor final class MemoryParentPINVault: ParentPINVault {
    var record: ParentPINRecord?
    func read() throws -> ParentPINRecord? { record }
    func write(_ record: ParentPINRecord) throws { self.record = record }
}
@MainActor final class KeychainParentPINVault: ParentPINVault {
    let service: String
    init(service: String = "edu.stomasphere.prototype.parent") { self.service = service }
    private var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: "pin-v1", kSecAttrSynchronizable as String: false] }
    func read() throws -> ParentPINRecord? {
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?; let status = SecItemCopyMatching(q as CFDictionary, &item)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let bytes = item as? Data, let value = try? JSONDecoder().decode(ParentPINRecord.self, from: bytes) else { throw RewardError.secureStorage }
        try value.validate(); return value
    }
    func write(_ record: ParentPINRecord) throws {
        try record.validate()
        let attributes: [String: Any] = [kSecValueData as String: try JSONEncoder().encode(record), kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound { var q = query; attributes.forEach { q[$0.key] = $0.value }; guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else { throw RewardError.secureStorage } }
        else if status != errSecSuccess { throw RewardError.secureStorage }
    }
}
@MainActor @Observable final class ParentGate {
    static let shared: ParentGate = {
        let value = ParentGate(vault: AppRuntime.isolatedDemo ? MemoryParentPINVault() : KeychainParentPINVault())
        if ProcessInfo.processInfo.arguments.contains("-demo") { try? value.setup("246810", confirmation: "246810"); value.lock() }
        return value
    }()
    @ObservationIgnored private let vault: any ParentPINVault
    @ObservationIgnored private let uptime: () -> TimeInterval
    private var until: TimeInterval?
    init(vault: any ParentPINVault, uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) { self.vault = vault; self.uptime = uptime }
    var unlocked: Bool { until.map { uptime() < $0 } ?? false }
    func configured() throws -> Bool { try vault.read() != nil }
    func require() throws { guard unlocked else { lock(); throw RewardError.unauthorized } }
    func lock() { until = nil }
    func setup(_ pin: String, confirmation: String) throws {
        lock(); guard try vault.read() == nil else { throw RewardError.configured }
        guard ParentPINHasher.valid(pin), pin == confirmation else { throw RewardError.invalidPIN }
        do { try vault.write(ParentPINHasher.create(pin)); until = uptime() + RewardContent.parentSession }
        catch { lock(); throw RewardError.secureStorage }
    }
    func unlock(_ pin: String, now: Date = Date()) throws {
        lock()
        guard var record = try vault.read() else { throw RewardError.unauthorized }; try record.validate()
        guard now.timeIntervalSince1970.isFinite else { throw RewardError.secureStorage }
        if let deadline = record.blockedUntil, deadline > now { throw RewardError.locked }
        if try ParentPINHasher.matches(pin, record: record) {
            record.failures = 0; record.blockedUntil = nil
            do { try vault.write(record) } catch { throw RewardError.secureStorage }
            until = uptime() + RewardContent.parentSession
        } else {
            record.failures += 1
            if record.failures >= RewardContent.pinAttempts { record.failures = 0; record.blockedUntil = now.addingTimeInterval(RewardContent.cooldown) }
            do { try vault.write(record) } catch { throw RewardError.secureStorage }
            throw record.blockedUntil.map { $0 > now } == true ? RewardError.locked : RewardError.mismatch
        }
    }
    func change(_ pin: String, confirmation: String) throws {
        try require(); guard ParentPINHasher.valid(pin), pin == confirmation else { throw RewardError.invalidPIN }
        do { try vault.write(ParentPINHasher.create(pin)); lock() } catch { lock(); throw RewardError.secureStorage }
    }
}
