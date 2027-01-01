import Foundation

public enum LogStatus: String, Sendable, Codable {
    case taken, skipped
}

/// Kheyeche / (kheyeche + bad diyeche + miss). Bhobisshoter ar ekhono khawar shomoy ache emon dose bad.
public struct Adherence: Hashable, Sendable {
    public private(set) var taken = 0
    public private(set) var skipped = 0
    public private(set) var missed = 0

    public init(_ statuses: some Sequence<DoseStatus>) {
        for status in statuses {
            switch status {
            case .logged(.taken): taken += 1
            case .logged(.skipped): skipped += 1
            case .missed: missed += 1
            case .upcoming, .due: break
            }
        }
    }

    public var total: Int { taken + skipped + missed }
    /// Gonar moto dose na thakle nil, 0% na.
    public var rate: Double? { total == 0 ? nil : Double(taken) / Double(total) }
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
