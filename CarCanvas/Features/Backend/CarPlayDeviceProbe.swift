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
        let wallpaperIdentifier: String?

        // Only direct references from the saved pairing record. Do not guess
        // which vehicle owns a numeric cache suffix or a screen resolution.
        var cacheFileNames: Set<String> {
            guard let wallpaperIdentifier else { return [] }
            return [wallpaperIdentifier + "-Dark.cpbitmap", wallpaperIdentifier + "-Light.cpbitmap"]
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
            let identifier = ["wallpaperIdentifierUserPreference", "wallpaperIdentifier"]
                .compactMap { (record[$0] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty }
            return Device(id: id, name: name.isEmpty ? LF("VEHICLE_UNNAMED", index + 1) : name,
                          wallpaperIdentifier: identifier)
        }
    }
}
