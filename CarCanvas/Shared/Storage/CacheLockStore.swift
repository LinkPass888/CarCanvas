import Foundation

/// Per-file "user-immutable" lock on the CarPlay wallpaper cache.
///
/// A locked file carries the BSD `UF_IMMUTABLE` flag. While set, the system
/// will not overwrite that cache entry, so a wallpaper replaced through
/// CarCanvas stays replaced until the user unlocks it again. The flag is
/// read and written through the hotd0g shim, inside the same container scope
/// as every other cache operation.
@MainActor
final class CacheLockStore: ObservableObject {
    static let shared = CacheLockStore()

    /// Locked filenames observed at the last refresh.
    @Published private(set) var lockedFileNames: Set<String> = []

    private init() {}

    func isLocked(_ fileName: String) -> Bool {
        lockedFileNames.contains(fileName)
    }

    func setLocked(_ fileName: String, locked: Bool) {
        if locked { lockedFileNames.insert(fileName) }
        else { lockedFileNames.remove(fileName) }
    }

    // MARK: - Bridging

    /// Reads the immutable flag of one cache file. Called inside a scope.
    static func readLocked(_ path: String) -> Bool? {
        let result = hd_file_flags(path)
        guard bool(result, "ok") else { return nil }
        return bool(result, "locked")
    }

    /// Sets the immutable flag of one cache file. Called inside a scope.
    /// Throws when the flag could not be applied or did not stick.
    static func apply(_ path: String, locked: Bool) throws {
        let result = hd_set_file_locked(path, locked)
        guard bool(result, "ok") else {
            let detail = string(result, "detail") ?? string(result, "detail") ?? "unknown"
            CCLog.error("lock change failed for \(path): \(detail)")
            throw CCError.fileLockFailed((path as NSString).lastPathComponent, detail)
        }
    }

    private static func bool(_ dictionary: [String: Any], _ key: String) -> Bool {
        guard let value = dictionary[key] else { return false }
        if let number = value as? NSNumber { return number.boolValue }
        if let flag = value as? Bool { return flag }
        if let integer = value as? Int { return integer != 0 }
        return false
    }

    private static func string(_ dictionary: [String: Any], _ key: String) -> String? {
        dictionary[key] as? String
    }
}
