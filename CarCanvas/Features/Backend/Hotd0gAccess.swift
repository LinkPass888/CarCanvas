import Foundation

/// Reads CarPlay's pairing list through the vendored hotd0g primitive.
///
/// The file lives in `/private/var/mobile/Library/Preferences`, which the
/// container-scoped `worse_query` extension cannot reach. hotd0g resolves a
/// forged FileProvider item through `siriactionsd`, and for anything under
/// `Library` it grants the *parent directory* by inode rather than trying to
/// bookmark the file itself — a bookmark of that path is refused with EPERM.
///
/// Only this one fixed preference file is ever read. Cache reads and writes
/// stay on `worse_query`, so losing this primitive costs the vehicle list and
/// never the editor.
enum Hotd0gAccess {
    /// The single preference file, under the `/private` spelling hotd0g uses.
    static let carPlayPreferencesPath = "/private/var/mobile/Library/Preferences/com.apple.carplay.plist"

    /// A preference plist is small; refuse anything larger than this outright.
    private static let maximumBytes = 4 * 1024 * 1024

    private static let lock = NSLock()
    private static var cachedResult: Result<Data, CCError>?

    /// Non-capturing C callback: the shim takes a plain function pointer, not a
    /// block, and calls it with a NUL-terminated message.
    private static let logBridge: @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?) -> Void = { _, message in
        guard let message else { return }
        CCLog.info("hotd0g: \(String(cString: message))")
    }

    private static let loggerInstalled: Void = {
        hd_set_logger(logBridge)
    }()

    /// True once a read has succeeded in this process.
    static var isAvailable: Bool {
        lock.lock(); defer { lock.unlock() }
        if case .success = cachedResult { return true }
        return false
    }

    /// Reads the whole file, or throws. Results are cached for the process: the
    /// first call may build an inode map, and no view refresh should pay twice.
    static func carPlayPreferences() throws -> Data {
        lock.lock(); defer { lock.unlock() }
        if let cachedResult { return try cachedResult.get() }
        let result = read()
        cachedResult = result
        return try result.get()
    }

    /// Drops the cached answer, for an explicit user-driven retry.
    static func invalidate() {
        lock.lock(); defer { lock.unlock() }
        cachedResult = nil
    }

    private static func read() -> Result<Data, CCError> {
        _ = loggerInstalled

        let result = hd_read_file(carPlayPreferencesPath)
        guard bool(result, "ok") else {
            let stage = string(result, "stage") ?? "?"
            let detail = string(result, "detail") ?? "no detail"
            CCLog.error("hotd0g could not read the CarPlay preferences (stage \(stage)): \(detail)")
            return .failure(.templateUnreadable("com.apple.carplay.plist"))
        }
        guard let data = dataValue(result, "data"), !data.isEmpty, data.count <= maximumBytes else {
            CCLog.error("hotd0g returned no usable payload for the CarPlay preferences")
            return .failure(.templateUnreadable("com.apple.carplay.plist"))
        }
        CCLog.info("hotd0g read \(data.count) bytes of the CarPlay preferences")
        return .success(data)
    }

    // MARK: - Bridging helpers
    //
    // The shim returns plain NSDictionary values. A number may arrive as
    // NSNumber or as a native Swift type depending on how it bridges, and a
    // blob may arrive as NSData or Data; accept both rather than reporting a
    // successful read as a failure.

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

    private static func dataValue(_ dictionary: [String: Any], _ key: String) -> Data? {
        guard let value = dictionary[key] else { return nil }
        if let data = value as? Data { return data }
        if let data = value as? NSData { return data as Data }
        return nil
    }
}
