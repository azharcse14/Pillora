import CryptoKit
import Domain
import Foundation

public enum AlarmAuthorization: Sendable {
    case notDetermined, denied, allowed
}

public struct AlarmRequest: Hashable, Sendable {
    public let id: UUID
    public let date: Date
    public let keys: [DoseKey]
    public let title: String

    /// Id bishoy theke toiri: AlarmKit id chara kichu ferot dey na, tai id mille alarm-o ek.
    init(date: Date, keys: [DoseKey], title: String) {
        self.date = date
        self.keys = keys
        self.title = title
        let text = "\(Int(date.timeIntervalSince1970))|\(keys.map(\.description).joined(separator: ","))|\(title)"
        let hash = Array(SHA256.hash(data: Data(text.utf8)))
        id = hash.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    }
}

/// AlarmKit app target-e, karon alarm-er button-er intent shekhane. Test-e fake.
@MainActor
public protocol AlarmClient {
    func authorization() -> AlarmAuthorization
    func requestAuthorization() async throws
    func scheduled() throws -> [UUID]
    func schedule(_ request: AlarmRequest) async throws
    /// Bajte thakle thame, na bajle batil.
    func cancel(_ id: UUID) throws
}
