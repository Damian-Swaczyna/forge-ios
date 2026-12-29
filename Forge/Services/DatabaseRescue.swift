import Foundation
import ForgeCore

/// Copies of the database file, made before an update changes it and used when it can't be opened.
/// Nothing here ever deletes the database: a file that is replaced is moved aside.
struct DatabaseRescue {
    /// The database itself. Next to it are its journal files and a folder with photos.
    let store: URL
    /// Where the copies live. Hidden from other apps, like the database.
    let folder: URL
    let defaults: UserDefaults
    private static let versionKey = "forge.schemaVersion"
    /// The version that the copy holds.
    private static let copyKey = "forge.rescueVersion"

    init(store: URL = .applicationSupportDirectory.appending(path: "default.store"), folder: URL = .applicationSupportDirectory.appending(path: "forge-rescue", directoryHint: .isDirectory),
         defaults: UserDefaults = .standard) {
        self.store = store
        self.folder = folder
        self.defaults = defaults
    }

    private var files: FileManager { .default }
    private var beforeUpdate: URL { folder.appending(path: "przed-aktualizacja", directoryHint: .isDirectory) }

    /// Everything that belongs to the database, as far as it exists.
    static func parts(of store: URL) -> [URL] {
        let name = store.lastPathComponent, home = store.deletingLastPathComponent()
        let photos = ".\(store.deletingPathExtension().lastPathComponent)_SUPPORT"
        return [name, "\(name)-wal", "\(name)-shm", photos].map { home.appending(path: $0) }.filter { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
    }

    /// Before the first start of a version with a new database schema. A copy on the same disk shares its blocks, so it hardly needs space.
    func copyBeforeMigration() throws {
        let version = defaults.integer(forKey: Self.versionKey)
        guard version < Database.version, files.fileExists(atPath: store.path(percentEncoded: false)) else { return }
        // A copy from the last try of the same update is just as good. The database may have been changed halfway since.
        guard !hasCopy || defaults.integer(forKey: Self.copyKey) != version else { return }
        let new = folder.appending(path: "nowa-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: new, withIntermediateDirectories: true)
        do {
            for part in Self.parts(of: store) { try files.copyItem(at: part, to: new.appending(path: part.lastPathComponent)) }
            // Only a complete copy gets the final name. One from an earlier update is too old to go back to.
            if files.fileExists(atPath: beforeUpdate.path(percentEncoded: false)) { try files.removeItem(at: beforeUpdate) }
            try files.moveItem(at: new, to: beforeUpdate)
            defaults.set(version, forKey: Self.copyKey)
        } catch {
            try? files.removeItem(at: new)
            throw error
        }
    }

    /// The database opened with this version. The copy stays for 30 days.
    func opened(now: Date = .now) {
        defaults.set(Database.version, forKey: Self.versionKey)
        guard let made = copyDate, now.timeIntervalSince(made) > 30 * 86_400 else { return }
        try? files.removeItem(at: beforeUpdate)
    }

    var hasCopy: Bool { files.fileExists(atPath: beforeUpdate.appending(path: store.lastPathComponent).path(percentEncoded: false)) }
    var copyDate: Date? { hasCopy ? (try? files.attributesOfItem(atPath: beforeUpdate.path(percentEncoded: false)))?[.creationDate] as? Date : nil }

    /// Puts the copy from before the update back. The current files are kept aside.
    func restoreCopy() throws {
        guard hasCopy else { throw CocoaError(.fileNoSuchFile) }
        try setAside()
        for part in Self.parts(of: beforeUpdate.appending(path: store.lastPathComponent)) {
            try files.copyItem(at: part, to: store.deletingLastPathComponent().appending(path: part.lastPathComponent))
        }
    }

    /// Moves the database out of the way, so that FORGE can start with an empty one and restore a backup.
    @discardableResult
    func setAside() throws -> URL {
        let target = folder.appending(path: "odlozona-\(UUID().uuidString)", directoryHint: .isDirectory)
        try files.createDirectory(at: target, withIntermediateDirectories: true)
        for part in Self.parts(of: store) { try files.moveItem(at: part, to: target.appending(path: part.lastPathComponent)) }
        return target
    }

    /// The raw files, for saving elsewhere. They are not encrypted.
    func exportable() -> [URL] { Self.parts(of: store).filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == false } }
}
