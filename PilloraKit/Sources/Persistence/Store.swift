import Foundation
import SwiftData

public enum Store {
    public static let appGroup = "group.com.azharcse14.pillora"

    struct MissingAppGroup: Error {}

    /// App-er jonno. Likhte pare shudhu app; widget shudhu pore.
    ///
    /// iOS-er default file protection "prothom unlock porjonto", tai lock thaka phone-eo
    /// notification theke "Taken" save hoy. Er cheye kora protection deya jabe na.
    public static func container() throws -> ModelContainer {
        let url = try groupURL()
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try move(from: .applicationSupportDirectory.appending(path: "default.store"), to: url)
        return try open(url, allowsSave: true)
    }

    /// Widget-er jonno. App ekbaro na khulle ba notun version-e app ekhono na khulle nil ba error:
    /// widget nije database banabe ba migrate korbe na.
    public static func readOnlyContainer() throws -> ModelContainer? {
        let url = try groupURL()
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try open(url, allowsSave: false)
    }

    public static func inMemoryContainer() throws -> ModelContainer {
        try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    static var schema: Schema { Schema(versionedSchema: SchemaV1.self) }

    static func open(_ url: URL, allowsSave: Bool) throws -> ModelContainer {
        try ModelContainer(
            for: schema,
            configurations: ModelConfiguration(
                schema: schema, url: url, allowsSave: allowsSave, cloudKitDatabase: .none))
    }

    private static func groupURL() throws -> URL {
        // Ekhane chup kore onno folder-e gele user-er data dui jaygay bhag hoye jabe, tai error.
        guard let root = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
        else { throw MissingAppGroup() }
        return root.appending(path: "Library/Application Support/Pillora.store")
    }

    /// Ager version database app-er nijer folder-e rakhto. Mul file shobar sheshe sore, tai majhpothe
    /// app bondho hole porer bar baki-tuku sorano jay, `-wal`-er data haray na.
    static func move(from old: URL, to new: URL) throws {
        let files = FileManager.default
        guard files.fileExists(atPath: old.path), !files.fileExists(atPath: new.path) else { return }
        for suffix in ["-wal", "-shm", ""] {
            let source = old.path + suffix
            if files.fileExists(atPath: source) { try files.moveItem(atPath: source, toPath: new.path + suffix) }
        }
    }
}
