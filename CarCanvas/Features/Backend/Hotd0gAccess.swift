import Foundation

/// Reads CarPlay's pairing list through the vendored hotd0g primitive.
///
/// hotd0g reaches `/private/var/mobile/Library`, which the container-scoped
/// `worse_query` extension cannot: it forges a FileProvider item and resolves
/// it through `siriactionsd`, so the resulting extension covers a path outside
/// every app container. Only that one fixed preference file is ever touched;
/// cache reads and writes stay on the existing `worse_query` route, so losing
/// this primitive costs the vehicle list, never the editor.
///
/// Every call is synchronous XPC. The primitive is asked once per process and
/// the answer is cached, because a failed probe is slow and no user action
/// should pay for it twice.
enum Hotd0gAccess {
    /// The single preference file, under the `/private` spelling hotd0g resolves.
    static let carPlayPreferencesPath = "/private/var/mobile/Library/Preferences/com.apple.carplay.plist"

    /// A preference plist is small; refuse anything larger than this outright.
    private static let maximumBytes: UInt64 = 4 * 1024 * 1024

    private static let lock = NSLock()
    private static var cachedResult: Result<Data, CCError>?

    /// Routes the primitive's own trace into the in-app log, so a refused grant
    /// can be read from Settings → Log instead of only the device console.
    private static let loggerInstalled: Void = {
        hd_set_logger { line in
            CCLog.info("hotd0g: \(line ?? "")")
        }
    }()

    /// True once a read has succeeded in this process.
    static var isAvailable: Bool {
        lock.lock(); defer { lock.unlock() }
        if case .success = cachedResult { return true }
        return false
    }

    /// Reads the whole file, or throws. Results are cached for the process so a
    /// refused primitive is not retried on every view refresh.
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
        let grant = hd_fid_grant(carPlayPreferencesPath)
        let granted = (grant?["ok"] as? NSNumber)?.boolValue ?? false
        if !granted {
            let detail = (grant?["detail"] as? String) ?? (grant?["error"] as? String) ?? "no detail"
            CCLog.error("hotd0g could not reach the CarPlay preferences: \(detail)")
            return .failure(.templateUnreadable("com.apple.carplay.plist"))
        }
        CCLog.info("hotd0g granted the CarPlay preferences: \(describe(grant))")

        let read = hd_read(carPlayPreferencesPath, 0, maximumBytes)
        let ok = (read?["ok"] as? NSNumber)?.boolValue ?? false
        let size = (read?["size"] as? NSNumber)?.uint64Value ?? 0
        guard ok, let data = read?["data"] as? Data else {
            let errnoValue = (read?["errnoValue"] as? NSNumber)?.intValue ?? -1
            CCLog.error("hotd0g read failed for the CarPlay preferences (errno \(errnoValue), size \(size))")
            return .failure(.templateUnreadable("com.apple.carplay.plist"))
        }
        guard !data.isEmpty, UInt64(data.count) <= maximumBytes else {
            CCLog.error("hotd0g returned \(data.count) bytes for the CarPlay preferences")
            return .failure(.templateUnreadable("com.apple.carplay.plist"))
        }
        CCLog.info("hotd0g read \(data.count) bytes of the CarPlay preferences")
        return .success(data)
    }

    /// Only the fields that describe the grant, never a path we did not ask for.
    /// The shim returns a plain NSDictionary, which bridges as AnyHashable keys.
    private static func describe(_ grant: [AnyHashable: Any]?) -> String {
        let parts = ["state", "tokenClass", "writable", "entries"].compactMap { key -> String? in
            guard let value = grant?[key] else { return nil }
            return "\(key)=\(value)"
        }
        return parts.joined(separator: " ")
    }
}
