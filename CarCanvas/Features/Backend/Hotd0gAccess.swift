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

    /// Directories tried in order, after the file itself. A bookmark can only
    /// be built for a path that `lstat` reaches, and the preference file is
    /// refused outright, so the grant has to come from a parent that the
    /// sandbox lets us see. The extension it issues is recursive, which is why
    /// granting `Library` makes the file underneath readable.
    private static let parentPaths = [
        "/private/var/mobile/Library",
        "/private/var/mobile/Library/Preferences"
    ]

    private static func read() -> Result<Data, CCError> {
        _ = loggerInstalled
        CCLog.info("hotd0g status before grant: \(dump(hd_status(carPlayPreferencesPath)))")

        // The file first (works when lstat already reaches it), then its
        // parents, then the inode route as a last resort.
        for path in [carPlayPreferencesPath] + parentPaths {
            let grant = hd_grant(path)
            let ok = bool(grant, "ok")
            CCLog.info("hotd0g grant \(path): ok=\(ok) stage=\(string(grant, "stage") ?? "?") "
                       + "\(string(grant, "error") ?? "")")
            guard ok else { continue }
            if let data = readGranted() { return .success(data) }
        }

        let fid = hd_fid_grant(carPlayPreferencesPath)
        CCLog.info("hotd0g fid grant: ok=\(bool(fid, "ok")) detail=\(string(fid, "detail") ?? "-")")
        if bool(fid, "ok"), let data = readGranted() { return .success(data) }

        CCLog.error("hotd0g could not read the CarPlay preferences by any route")
        return .failure(.templateUnreadable("com.apple.carplay.plist"))
    }

    /// Reads the file once a grant is in place, or nil if it is still refused.
    private static func readGranted() -> Data? {
        let read = hd_read(carPlayPreferencesPath, 0, maximumBytes)
        guard bool(read, "ok"), let data = dataValue(read, "data") else {
            CCLog.info("hotd0g read after grant failed: errno=\(int(read, "errnoValue"))")
            return nil
        }
        guard !data.isEmpty, UInt64(data.count) <= maximumBytes else {
            CCLog.error("hotd0g returned \(data.count) bytes for the CarPlay preferences")
            return nil
        }
        CCLog.info("hotd0g read \(data.count) bytes of the CarPlay preferences")
        return data
    }

    // MARK: - Bridging helpers
    //
    // The shim returns plain NSDictionary values. Depending on how the
    // dictionary is bridged, a number may arrive as NSNumber or as a native
    // Swift type, and blob data may arrive as NSData or Data. Accept both
    // rather than reporting a successful grant as a failure.

    private static func bool(_ dictionary: [AnyHashable: Any]?, _ key: String) -> Bool {
        guard let value = dictionary?[key] else { return false }
        if let number = value as? NSNumber { return number.boolValue }
        if let flag = value as? Bool { return flag }
        if let integer = value as? Int { return integer != 0 }
        return false
    }

    private static func int(_ dictionary: [AnyHashable: Any]?, _ key: String) -> Int {
        guard let value = dictionary?[key] else { return -1 }
        if let number = value as? NSNumber { return number.intValue }
        if let integer = value as? Int { return integer }
        return -1
    }

    private static func string(_ dictionary: [AnyHashable: Any]?, _ key: String) -> String? {
        dictionary?[key] as? String
    }

    private static func dataValue(_ dictionary: [AnyHashable: Any]?, _ key: String) -> Data? {
        guard let value = dictionary?[key] else { return nil }
        if let data = value as? Data { return data }
        if let data = value as? NSData { return data as Data }
        return nil
    }

    /// Compact, type-annotated rendering for the log. Long blobs are summarised,
    /// so a token or file payload never lands in the log verbatim.
    private static func dump(_ dictionary: [AnyHashable: Any]?) -> String {
        guard let dictionary else { return "nil" }
        let parts = dictionary.keys.map { String(describing: $0) }.sorted().compactMap { key -> String? in
            guard let value = dictionary[key] else { return nil }
            let rendered: String
            if let data = value as? Data {
                rendered = "<\(data.count) bytes>"
            } else if let data = value as? NSData {
                rendered = "<\(data.count) bytes>"
            } else if let text = value as? String {
                rendered = text.count > 160 ? String(text.prefix(160)) + "…" : text
            } else {
                rendered = String(describing: value)
            }
            return "\(key)=\(rendered)"
        }
        return "{" + parts.joined(separator: ", ") + "}"
    }
}
