import Foundation
import Darwin

/// Narrow bridge to the vendored sandbox escapes: hotd0g (`Hotd0gShim`) and
/// worse_query (`worse_query.h`). The escape is chosen in Settings (default:
/// worse_query) and stored in UserDefaults.
///
/// Final cache access requires a verified CarPlay container. Discovery may
/// briefly grant a trusted Application UUID candidate, but exposes only its
/// identifier. hotd0g grants stay consumed for the process lifetime;
/// worse_query handles are released when the scope ends. All scopes are
/// synchronous and serialized. No lock is held across an await.
final class CacheAccess {
    static let shared = CacheAccess()
    private init() {}

    // MARK: - Backend selection

    static let backendDefaultsKey = "CarCanvas.exploitBackend"

    /// Selected sandbox escape. Defaults to worse_query; on a system where
    /// that escape cannot run, falls back to the one that can (hotd0g).
    static var backend: ExploitBackend {
        get {
            let raw = UserDefaults.standard.string(forKey: backendDefaultsKey) ?? ""
            let version = ProcessInfo.processInfo.operatingSystemVersion
            if let stored = ExploitBackend(rawValue: raw), stored.isSupported(on: version) {
                return stored
            }
            return ExploitBackend.allCases.first(where: { $0.isSupported(on: version) }) ?? .worseQuery
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: backendDefaultsKey)
        }
    }

    private let accessLock = NSRecursiveLock()
    private static let extensionScopeKey = "CarCanvas.CacheAccess.extensionScope"

    /// Synchronous scopes never cross await, so this marker can prevent a
    /// callback from waiting on a resolver flight that needs its own lock.
    static var hasActiveExtensionOnCurrentThread: Bool {
        Thread.current.threadDictionary[extensionScopeKey] != nil
    }

    private struct ContainerIdentity: Equatable {
        let device: dev_t
        let inode: ino_t
    }
    private var verifiedContainers: [String: ContainerIdentity] = [:]
    /// Directories whose extension was consumed in this process (hotd0g only).
    private var grantedDirectories: Set<String> = []
    private var preferredAltFlags: Bool?

    struct IdentifierProbe {
        var identifier: String?
        var grantAttempted = false
        var grantSucceeded = false
        var error: String?
    }

    /// Fails closed on unsupported OS versions before touching any symbol.
    func preflight() throws {
        try WQCompatibility.requireSupported()
    }

    /// Drops the per-process grant cache, for a user-driven retry after a
    /// backend switch.
    static func resetGrantCache() {
        shared.accessLock.lock()
        shared.grantedDirectories.removeAll()
        shared.preferredAltFlags = nil
        shared.accessLock.unlock()
    }

    // MARK: - worse_query

    /// Worse_query needs an App Group because it swaps that group's Caches
    /// directory. It is required only when an extension is actually requested.
    func requireAppGroup() throws -> String {
        try preflight()
        guard let group = CCAppGroupIdentifier(),
              FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil else {
            let groups = CCAppGroupEntitledIdentifiers()
            throw CCError.appGroupUnavailable(groups.isEmpty
                                              ? "no com.apple.security.application-groups entitlement"
                                              : groups.joined(separator: ", "))
        }
        return group
    }

    /// Tries both flag sets. A nonnegative handle is not success until open
    /// really succeeds; ENOENT, EACCES and EPERM all remain failures.
    private func acquire(path: String, group: String, directory: Bool = false) throws -> Int64 {
        guard !CacheAccess.hasActiveExtensionOnCurrentThread else {
            throw NSError(domain: "CarCanvas.CacheAccess", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Nested CarPlay extension access."])
        }
        let order = preferredAltFlags.map { [$0, !$0] } ?? [true, false]
        var lastHandle: Int64 = -6
        var lastOpenError: Int32?
        for useAlt in order {
            CCLog.info("query: altFlags=\(useAlt) path=\(path)")
            let handle = worse_query(path, group, useAlt, true)
            CCLog.info("query handle=\(handle) (altFlags=\(useAlt))")
            if handle < 0 {
                lastHandle = handle
                continue
            }
            if let code = tokenOpenError(path, directory: directory) {
                lastOpenError = code
                CCLog.error("token issued but open failed (errno \(code)); trying the other flags")
                worse_query_release(handle)
                continue
            }
            preferredAltFlags = useAlt
            return handle
        }

        if let code = lastOpenError {
            CCLog.error("token access verification failed (open errno \(code))")
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(code),
                          userInfo: [NSLocalizedDescriptionKey: "Token issued, but target open failed (errno \(code)): \(String(cString: strerror(code)))"])
        }
        CCLog.error("both flag sets returned no usable handle for \(path): \(lastHandle)"
                    + " | \(describePathFailure(path, directory: directory))")
        throw CCError.accessFailed(lastHandle)
    }

    private func tokenOpenError(_ path: String, directory: Bool) -> Int32? {
        let flags = O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC | (directory ? O_DIRECTORY : 0)
        let fd = open(path, flags)
        guard fd >= 0 else { return errno }
        close(fd)
        return nil
    }

    /// A negative handle alone cannot say why the query failed: worse_query
    /// collapses a rejected query, a refused extension and a refused consume
    /// into the same code. Report what the path itself looks like, so the log
    /// separates "no such file" from "exists but denied" from "fine without a
    /// token". Runs only on the failure path; success pays nothing.
    private func describePathFailure(_ path: String, directory: Bool) -> String {
        var info = stat()
        guard lstat(path, &info) == 0 else {
            let code = errno
            return "lstat errno \(code) (\(String(cString: strerror(code))))"
        }
        let kind: String
        switch info.st_mode & UInt16(S_IFMT) {
        case UInt16(S_IFDIR): kind = "directory"
        case UInt16(S_IFREG): kind = "file (\(info.st_size) bytes)"
        case UInt16(S_IFLNK): kind = "symlink"
        default:             kind = "mode \(info.st_mode & UInt16(S_IFMT))"
        }
        if let code = tokenOpenError(path, directory: directory) {
            return "\(kind), open errno \(code) (\(String(cString: strerror(code))))"
        }
        return "\(kind), opens without a token"
    }

    private func consume(containerPath: String) throws -> Int64 {
        let group = try requireAppGroup()
        guard WQWhitelist.isAllowedContainer(containerPath,
                                             identifier: WQWhitelist.carPlayWallpaperBundleID) else {
            throw CCError.outsideWhitelist(containerPath)
        }
        return try acquire(path: containerPath, group: group, directory: true)
    }

    // MARK: - hotd0g

    /// Grants a container directory through hotd0g. Containers live outside
    /// Library, so the shim resolves them through the PhotosFileProvider
    /// traversal; a token that does not open the target is refused there.
    private func grant(containerPath: String) throws {
        guard !CacheAccess.hasActiveExtensionOnCurrentThread else {
            throw NSError(domain: "CarCanvas.CacheAccess", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Nested CarPlay extension access."])
        }
        guard grantedDirectories.insert(containerPath).inserted else { return }

        // An external blobswap token covering this container lets every open
        // below it succeed without the hotd0g XPC chain.
        if SandboxTokenStore.hasTokenCoverage(for: containerPath) {
            if opensPath(containerPath) {
                CCLog.info("sandbox token covers container: \(containerPath)")
                return
            }
            grantedDirectories.remove(containerPath)
        }

        let result = hd_grant_path(containerPath)
        guard bool(result, "ok") else {
            grantedDirectories.remove(containerPath)
            let stage = string(result, "grantStage") ?? string(result, "stage") ?? "?"
            let detail = string(result, "detail") ?? "access was not granted"
            CCLog.error("hotd0g grant failed for \(containerPath) (stage \(stage)): \(detail)")
            throw CCError.accessFailed(-1)
        }
        CCLog.info("hotd0g granted container: \(containerPath)")
    }

    /// True when the target directory actually opens read-only under the
    /// current process extensions. A token whose scope does not reach the
    /// path leaves the caller to fall back to hotd0g.
    private func opensPath(_ path: String) -> Bool {
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd >= 0 else { return false }
        close(fd)
        return true
    }

    /// Runs `body` inside a granted scope for `candidate`, using the selected
    /// backend. hotd0g grants are process-wide; worse_query handles are
    /// released when the scope ends.
    private func withGrantedScope<T>(_ candidate: String, _ body: () throws -> T) throws -> T {
        let release: () -> Void
        switch CacheAccess.backend {
        case .hotd0g:
            try grant(containerPath: candidate)
            release = {}
        case .worseQuery:
            let handle = try consume(containerPath: candidate)
            release = { worse_query_release(handle) }
        }
        Thread.current.threadDictionary[CacheAccess.extensionScopeKey] = true
        defer {
            release()
            Thread.current.threadDictionary.removeObject(forKey: CacheAccess.extensionScopeKey)
        }
        return try body()
    }

    // MARK: - Discovery

    /// Identifier-only discovery. Callers supply paths from ContainerManager,
    /// LaunchServices or fsgetpath, never an editable UI path. A denied pre-stat
    /// may need a grant, but no identity file is read after it until lstat
    /// confirms a non-symlink directory and its captured inode still matches.
    func probeContainerIdentifier(_ path: String, mappedIdentifier: String? = nil) -> IdentifierProbe {
        accessLock.lock(); defer { accessLock.unlock() }
        var result = IdentifierProbe()
        do {
            try preflight()
            guard let candidate = WQWhitelist.canonicalContainerPath(path) else {
                throw CCError.outsideWhitelist(path)
            }
            let before = try containerIdentity(at: candidate, allowDenied: true)
            let observed = before == nil ? nil : CCContainerIdentifier(candidate)
            if let mappedIdentifier, let observed, mappedIdentifier != observed {
                throw CCError.outsideWhitelist(candidate)
            }
            if let before, let identifier = observed ?? mappedIdentifier {
                guard let after = try containerIdentity(at: candidate), before == after else {
                    throw CCError.outsideWhitelist(candidate)
                }
                result.identifier = identifier
                if identifier == WQWhitelist.carPlayWallpaperBundleID {
                    verifiedContainers[candidate] = after
                }
                return result
            }

            result.grantAttempted = true
            try withGrantedScope(candidate) {
                result.grantSucceeded = true
                guard let after = try containerIdentity(at: candidate),
                      before == nil || before == after else {
                    throw CCError.outsideWhitelist(candidate)
                }
                var identifierDiagnostic: NSString?
                let grantedIdentifier = CCContainerIdentifierWithDiagnostic(candidate, &identifierDiagnostic)
                if grantedIdentifier == nil && mappedIdentifier == nil { result.error = identifierDiagnostic as String? }
                if let mappedIdentifier, let grantedIdentifier, mappedIdentifier != grantedIdentifier {
                    throw CCError.outsideWhitelist(candidate)
                }
                result.identifier = grantedIdentifier ?? mappedIdentifier
                // Bind only the exact target to this directory identity. Other
                // candidates never become eligible for normal cache access.
                if result.identifier == WQWhitelist.carPlayWallpaperBundleID {
                    guard try containerIdentity(at: candidate) == after else {
                        throw CCError.outsideWhitelist(candidate)
                    }
                    verifiedContainers[candidate] = after
                }
            }
        } catch {
            result.identifier = nil
            result.error = error.localizedDescription
        }
        return result
    }

    private func containerIdentity(at path: String, allowDenied: Bool = false) throws -> ContainerIdentity? {
        var info = stat()
        guard lstat(path, &info) == 0 else {
            let code = errno
            if allowDenied && (code == EPERM || code == EACCES) { return nil }
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(code),
                          userInfo: [NSLocalizedDescriptionKey: "Container lstat failed (errno \(code)): \(String(cString: strerror(code)))"])
        }
        guard (info.st_mode & UInt16(S_IFMT)) == UInt16(S_IFDIR) else {
            throw CCError.outsideWhitelist(path)
        }
        return ContainerIdentity(device: info.st_dev, inode: info.st_ino)
    }

    /// Final access is available only after an exact CarPlay identity probe.
    /// Revalidate the directory inode before reading or writing; a stale
    /// cached path must never authorize a replacement container.
    func withAccess<T>(containerPath: String, _ body: () throws -> T) throws -> T {
        accessLock.lock(); defer { accessLock.unlock() }
        try preflight()
        guard WQWhitelist.isAllowedContainer(containerPath,
                                             identifier: WQWhitelist.carPlayWallpaperBundleID),
              let candidate = WQWhitelist.canonicalContainerPath(containerPath),
              let expected = verifiedContainers[candidate] else {
            throw CCError.outsideWhitelist(containerPath)
        }

        switch CacheAccess.backend {
        case .hotd0g:
            // hotd0g already holds a process-wide grant (or a token covers
            // the path), so the identity can be checked before the grant.
            guard try containerIdentity(at: candidate) == expected else {
                throw CCError.outsideWhitelist(candidate)
            }
            if let identifier = CCContainerIdentifier(candidate),
               identifier != WQWhitelist.carPlayWallpaperBundleID {
                throw CCError.outsideWhitelist(candidate)
            }
            return try withGrantedScope(candidate) { try body() }

        case .worseQuery:
            // The sandbox blocks lstat until the extension is held, so the
            // handle is acquired before the identity is re-checked.
            return try withGrantedScope(candidate) {
                guard try containerIdentity(at: candidate) == expected else {
                    throw CCError.outsideWhitelist(candidate)
                }
                if let identifier = CCContainerIdentifier(candidate),
                   identifier != WQWhitelist.carPlayWallpaperBundleID {
                    throw CCError.outsideWhitelist(candidate)
                }
                return try body()
            }
        }
    }

    // MARK: - Bridging helpers

    private func bool(_ dictionary: [String: Any], _ key: String) -> Bool {
        guard let value = dictionary[key] else { return false }
        if let number = value as? NSNumber { return number.boolValue }
        if let flag = value as? Bool { return flag }
        if let integer = value as? Int { return integer != 0 }
        return false
    }

    private func string(_ dictionary: [String: Any], _ key: String) -> String? {
        dictionary[key] as? String
    }
}
