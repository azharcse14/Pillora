import Foundation

public enum LogStatus: String, Sendable, Codable {
    case taken, skipped
}

public enum DoseStatus: Hashable, Sendable {
    case upcoming, due, missed
    case logged(LogStatus)

    /// Shomoy par howar por eto khon "ekhon khao", tarpor "missed".
    public static let dueWindow: TimeInterval = 2 * 60 * 60

    public init(date: Date, log: LogStatus?, now: Date) {
        if let log {
            self = .logged(log)
        } else if now < date {
            self = .upcoming
        } else if now < date.addingTimeInterval(Self.dueWindow) {
            self = .due
        } else {
            self = .missed
        }
    }
}
