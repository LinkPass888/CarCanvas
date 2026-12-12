import Foundation

/// Reads saved CarPlay devices and their explicit wallpaper references.
///
/// The pairing list lives in `/var/mobile/Library/Preferences/com.apple.carplay.plist`,
/// which is outside every app container. The container-scoped `worse_query`
/// extension is refused there (EPERM) and `cfprefsd` will not serve the domain,
/// so the read goes through hotd0g, which is not container-limited. A refused
/// read is never reported as "no devices": the caller keeps the unfiltered list.
enum CarPlayDeviceProbe {
    struct Device: Identifiable {
        let id: String
        let name: String
        /// Every wallpaper identifier the record mentions: the current choice
        /// and the previous one. CarPlay keeps caches for both while switching.
        let wallpaperIdentifiers: [String]

        /// Match a cache filename against an identifier the record actually
        /// wrote. CarPlay appends a device-dependent numeric suffix such as
        /// `-14`, so both `X-Dark.cpbitmap` and `X-Dark-14.cpbitmap` count.
        /// Names outside these explicit identifiers are never assigned.
        func ownsCacheFile(_ fileName: String) -> Bool {
            for identifier in wallpaperIdentifiers where !identifier.isEmpty {
                for appearance in ["Dark", "Light"] {
                    let base = identifier + "-" + appearance
                    if fileName == base + ".cpbitmap" { return true }
                    if fileName.hasPrefix(base + "-"),
                       fileName.hasSuffix(".cpbitmap"),
                       let suffix = fileName.dropLast(".cpbitmap".count).split(separator: "-").last,
                       !suffix.isEmpty, suffix.allSatisfy(\.isNumber) {
                        return true
                    }
                }
            }
            return false
        }
    }

    static func devices() throws -> [Device] {
        let data = try Hotd0gAccess.carPlayPreferences()
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let root = plist as? [String: Any] else {
            CCLog.error("carplay preferences are not a dictionary plist")
            throw NSError(domain: "CarCanvas.Vehicle", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: L("VEHICLE_RECORDS_UNAVAILABLE")])
        }
        let pairings = root["pairings"] as? [String: Any] ?? [:]
        CCLog.info("carplay pairings: \(pairings.count)")
        return devices(from: pairings)
    }

    private static func devices(from pairings: [String: Any]) -> [Device] {
        pairings.keys.sorted().enumerated().compactMap { index, id in
            guard let record = pairings[id] as? [String: Any] else { return nil }
            let name = (record["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            // Both keys are real fields in the pairing record. Keep their order
            // and de-duplicate; a device may reference more than one cache.
            let identifiers = ["wallpaperIdentifierUserPreference", "wallpaperIdentifier",
                               "previousWallpaperIdentifierUserPreference"]
                .compactMap { (record[$0] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            var seen = Set<String>()
            let unique = identifiers.filter { seen.insert($0).inserted }
            return Device(id: id, name: name.isEmpty ? LF("VEHICLE_UNNAMED", index + 1) : name,
                          wallpaperIdentifiers: unique)
        }
    }
}
