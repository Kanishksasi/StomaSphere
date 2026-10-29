import Foundation
import Security

struct GuidanceConfiguration: Codable, Equatable {
    let id: UUID
    let apiKey: String
    let model: String
    // Credentials remain outside the bundle. Live use is scoped by explicit provider/configuration consent.
    static func imported(_ data: Data) throws -> GuidanceConfiguration {
        struct Import: Decodable { let apiKey: String; let model: String }
        guard data.count <= 8192 else { throw GuidanceServiceError.configuration }
        guard let fields = try JSONSerialization.jsonObject(with: data) as? [String: Any], Set(fields.keys) == Set(["apiKey", "model"]) else { throw GuidanceServiceError.configuration }
        let value = try JSONDecoder().decode(Import.self, from: data)
        guard (10...512).contains(value.apiKey.count), value.apiKey.unicodeScalars.allSatisfy({ (33...126).contains($0.value) }), value.model == GuidanceContent.model else { throw GuidanceServiceError.configuration }
        return .init(id: UUID(), apiKey: value.apiKey, model: value.model)
    }
}
struct GuidanceAuthorization: Codable, Equatable {
    let consentID: UUID
    let configurationID: UUID
    let version: String
}
@MainActor protocol GuidanceVault {
    func configuration() throws -> GuidanceConfiguration?
    func setConfiguration(_ config: GuidanceConfiguration?) throws
    func authorization(_ mode: GuidanceMode) throws -> GuidanceAuthorization?
    func authorize(_ mode: GuidanceMode, binding: GuidanceAuthorization?) throws
}
@MainActor final class MemoryGuidanceVault: GuidanceVault {
    var config: GuidanceConfiguration?
    var bindings: [GuidanceMode: GuidanceAuthorization] = [:]
    func configuration() throws -> GuidanceConfiguration? { config }
    func setConfiguration(_ config: GuidanceConfiguration?) throws { self.config = config }
    func authorization(_ mode: GuidanceMode) throws -> GuidanceAuthorization? { bindings[mode] }
    func authorize(_ mode: GuidanceMode, binding: GuidanceAuthorization?) throws { bindings[mode] = binding }
}
@MainActor final class KeychainGuidanceVault: GuidanceVault {
    private let service: String
    init(service: String = "edu.stomasphere.prototype.guidance") { self.service = service }
    private func query(_ key: String) -> [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: key, kSecAttrSynchronizable as String: false] }
    private func read<T: Decodable>(_ key: String, type: T.Type) throws -> T? {
        var q = query(key); q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw GuidanceServiceError.secureStorage }
        return try JSONDecoder().decode(type, from: data)
    }
    private func write<T: Encodable>(_ key: String, value: T?) throws {
        let q = query(key)
        guard let value else {
            let status = SecItemDelete(q as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw GuidanceServiceError.secureStorage }; return
        }
        let data = try JSONEncoder().encode(value)
        let attrs: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let status = SecItemUpdate(q as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            var insert = q; attrs.forEach { insert[$0.key] = $0.value }
            guard SecItemAdd(insert as CFDictionary, nil) == errSecSuccess else { throw GuidanceServiceError.secureStorage }; return
        }
        guard status == errSecSuccess else { throw GuidanceServiceError.secureStorage }
    }
    func configuration() throws -> GuidanceConfiguration? { try read("configuration", type: GuidanceConfiguration.self) }
    func setConfiguration(_ config: GuidanceConfiguration?) throws { try write("configuration", value: config) }
    func authorization(_ mode: GuidanceMode) throws -> GuidanceAuthorization? { try read("authorization-" + mode.rawValue, type: GuidanceAuthorization.self) }
    func authorize(_ mode: GuidanceMode, binding: GuidanceAuthorization?) throws { try write("authorization-" + mode.rawValue, value: binding) }
}
enum GuidanceServiceError: LocalizedError {
    case configuration, secureStorage, consent, unavailable, cancelled, transport
    var errorDescription: String? {
        switch self {
        case .configuration: return "Import a valid local JSON configuration for the documented Groq vision model. No key was displayed or logged."
        case .secureStorage: return "Secure settings could not be updated. Unlock the device and try again. Requests are blocked for this session."
        case .consent: return "Nothing was sent. Review and accept the current provider consent first."
        case .unavailable: return "Guidance is unavailable. Your local photo is kept; contact your provider if you need advice."
        case .cancelled: return "Request cancelled. Data already transmitted cannot be recalled."
        case .transport: return "The provider request failed or was rate-limited. Nothing was retried automatically. Contact your care team if you need advice."
        }
    }
}
