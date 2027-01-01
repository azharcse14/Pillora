import Foundation
import SwiftData

public enum Store {
    /// iOS-er default file protection "prothom unlock porjonto", tai lock thaka phone-eo
    /// notification theke "Taken" save hoy. Er cheye kora protection deya jabe na.
    public static func container(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        return try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(
                schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none))
    }
}
