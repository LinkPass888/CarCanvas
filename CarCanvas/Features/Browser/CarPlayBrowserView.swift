import SwiftUI
import Combine
import CoreGraphics
import PhotosUI
import UIKit

/// Cache photos are edited in place, but remain app-local until Apply.
@MainActor
struct CarPlayBrowserView: View {
    @EnvironmentObject private var history: HistoryStore
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var store = CarPlayBrowserStore.shared
    @StateObject private var edits = CacheEditStore.shared
    @State private var pickedItem: PhotosPickerItem?
    @State private var pickedTarget: WallpaperTarget?
    @State private var showPhotoPicker = false
    @State private var isPreparingCrop = false
    @State private var preparedCrop: PhotoCropRequest?
    @State private var cropSelection: PhotoCropRequest?
    @State private var showRestoreAllConfirm = false
    @State private var isRespringing = false
    @State private var error: String?
    @State private var selectedDeviceID: String?

    private var selectedDevice: CarPlayDeviceProbe.Device? {
        store.devices.first(where: { $0.id == selectedDeviceID }) ?? store.devices.first
    }

    /// The pairing list can fail to load while the cache scan succeeds. With no
    /// known owner there is nothing to filter by, so every cache stays visible
    /// rather than the list silently emptying.
    /// All cached files, filtered by nothing. The pairing record only names the
    /// current and previous wallpaper, so restricting the list to those would
    /// hide the rest of the generated caches. Ownership is reported beside each
    /// file instead of being used to hide it.
    private var currentFileNames: Set<String> {
        Set(store.targets.map(\.fileName)).union(edits.pending.map { $0.target.fileName })
    }

    /// The selected vehicle's name for a cache, or nil when the pairing record
    /// does not name it for anyone.
    private func ownerLabel(for fileName: String) -> String? {
        guard !store.devices.isEmpty else { return nil }
        let owners = store.devices.filter { $0.ownsCacheFile(fileName) }
        if owners.count == 1 { return owners.first?.name }
        if owners.count > 1 { return owners.first?.name }
        return nil
    }

    private var hasSharedCache: Bool {
        guard let selectedDevice else { return false }
        let all = Set(store.targets.map(\.fileName)).union(edits.pending.map { $0.target.fileName })
        return all.contains { name in
            selectedDevice.ownsCacheFile(name) && store.devices.filter { $0.ownsCacheFile(name) }.count > 1
        }
    }

    private var currentPending: [CacheEditStore.PendingEdit] {
        edits.pending.filter { currentFileNames.contains($0.target.fileName) }
    }

    private var currentBackups: [HistoryStore.OriginalBackup] {
        history.originalBackups.filter { currentFileNames.contains($0.cacheFileName) }
    }

    private var currentBackupFailures: [String] {
        history.backupFailures.filter { currentFileNames.contains($0) }
    }

    // Include a staged restore whose exact backed-up filename is absent.
    private var displayedTargets: [WallpaperTarget] {
        var targets = store.targets
        let known = Set(targets.map(\.path))
        for edit in edits.pending where !known.contains(edit.target.path) { targets.append(edit.target) }
        return targets.sorted { $0.path < $1.path }
    }

    var body: some View {
        List {
            if !store.devices.isEmpty {
                Section {
                    Menu {
                        Picker(L("VEHICLE_MENU"), selection: Binding(
                            get: { selectedDevice?.id ?? "" }, set: { selectedDeviceID = $0 })) {
                            ForEach(store.devices) { device in
                                Text(device.name).tag(device.id)
                            }
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "car.fill")
                                .font(.body).foregroundStyle(Color.accentColor)
                                .frame(width: 32, height: 32)
                                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(L("VEHICLE_MENU")).font(.caption).foregroundStyle(.secondary)
                                Text(selectedDevice?.name ?? L("VEHICLE_MENU"))
                                    .font(.body.weight(.medium)).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            if store.devices.count > 1 {
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }.frame(minHeight: 40)
                    }
                    .disabled(store.devices.count <= 1 || edits.isWorking || store.isLoading || isPreparingCrop
                              || showPhotoPicker || preparedCrop != nil || cropSelection != nil)
                }
            }
            Section {
                if store.isLoading || (!edits.isReady && edits.loadError == nil) { ProgressView(L("BROWSER_LOADING")) }
                if let loadError = edits.loadError { Text(loadError).font(.caption).foregroundStyle(.red) }
                if !store.isLoading {
                    if let deviceError = store.deviceError {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L("VEHICLE_RECORDS_UNAVAILABLE") + " " + deviceError)
                                Text(L("VEHICLE_UNKNOWN_OWNER"))
                            }
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill")
                        }.font(.caption).foregroundStyle(.red)
                    } else if hasSharedCache {
                        Label(L("VEHICLE_SHARED_CACHE"), systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.secondary)
                    } else if displayedTargets.isEmpty {
                        VStack(spacing: 10) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.system(size: 34)).foregroundStyle(.tertiary)
                            Text(L("BROWSER_WALLPAPER_CACHE_EMPTY"))
                                .multilineTextAlignment(.center).foregroundStyle(.secondary)
                        }.frame(maxWidth: .infinity).padding(.vertical, 18)
                    }
                }
                ForEach(displayedTargets) { target in
                    CacheTargetRow(target: target, image: preview(for: target), byteCount: byteCount(for: target),
                                   pixelSize: pixelSize(for: target), status: status(for: target),
                                   ownerLabel: ownerLabel(for: target.fileName),
                                   statusIsPending: hasPending(target),
                                   canPick: canPick(target), canRestore: canRestore(target),
                                   canClear: hasPending(target) && edits.isReady && !edits.isWorking && !isPreparingCrop,
                                   onPick: { pick(target) }, onRestore: { restore(target) },
                                   onClear: { clear(target) })
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                }
                if edits.isWorking || isPreparingCrop { ProgressView(L("COMMON_PLEASE_WAIT")) }
            } header: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L("BROWSER_TITLE"))
                    Text(L("CACHE_EDIT_PICK_HINT"))
                        .font(.caption).foregroundStyle(.secondary).textCase(nil)
                }
            }
            Section {
                if currentBackups.isEmpty {
                    Text(L("HISTORY_BACKUP_EMPTY")).foregroundStyle(.secondary)
                }
                ForEach(currentBackups) { backup in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "clock.arrow.circlepath")
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 30, height: 30)
                            .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(backup.cacheFileName)
                                .font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                            Text(backup.createdAt.formatted() + " · " + backupSourceLabel(backup))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Text(ByteCountFormatter.string(fromByteCount: Int64(backup.byteCount), countStyle: .file))
                            .font(.caption).foregroundStyle(.secondary)
                    }.padding(.vertical, 2)
                }
                if !currentBackupFailures.isEmpty {
                    Text(LF("HISTORY_BACKUP_FAILED", currentBackupFailures.joined(separator: ", ")))
                        .font(.caption).foregroundStyle(.red)
                }
            } header: {
                HStack {
                    Text(L("BROWSER_BACKUPS"))
                    Spacer()
                    Button(L("WALLPAPER_RESTORE")) { showRestoreAllConfirm = true }
                        .buttonStyle(.bordered).controlSize(.small)
                        .disabled(currentBackups.isEmpty || !currentBackupFailures.isEmpty
                                  || edits.isWorking || !edits.isReady || store.isLoading || isPreparingCrop
                                  || store.cacheDirectory == nil)
                }.textCase(nil)
            }
        }
        .navigationTitle(L("ROOT_CARPLAY_WALLPAPER"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if currentPending.isEmpty {
                    Button(L("BROWSER_RETRY")) { Task { await store.load(forceRefresh: true) } }
                        .disabled(edits.isWorking || store.isLoading || !edits.isReady || isPreparingCrop || preparedCrop != nil || cropSelection != nil)
                } else {
                    Button { apply() } label: {
                        Text(L("HISTORY_APPLY"))
                            .padding(.trailing, 6)
                            .overlay(alignment: .topTrailing) {
                                Text("\(currentPending.count)").font(.caption2.monospacedDigit())
                                    .padding(.horizontal, 5).padding(.vertical, 2)
                                    .background(Color.accentColor, in: Capsule()).foregroundStyle(.white)
                                    .offset(x: 10, y: -10)
                                    .allowsHitTesting(false)
                            }
                    }
                    .accessibilityLabel(LF("CACHE_APPLY_COUNT", currentPending.count))
                    .disabled(edits.isWorking || store.isLoading || !edits.isReady || isPreparingCrop || preparedCrop != nil || cropSelection != nil)
                }
            }
        }
        .task { await store.load() }
        .refreshable { if !edits.isWorking && !isPreparingCrop { await store.load(forceRefresh: true) } }
        .photosPicker(isPresented: $showPhotoPicker, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { _, item in
            guard let item, let target = pickedTarget else { return }
            prepareCrop(item: item, target: target, channelOrder: settings.channelOrder)
        }
        .onChange(of: showPhotoPicker) { _, presented in
            if !presented {
                if !isPreparingCrop && pickedItem == nil { pickedTarget = nil }
                Task { await Task.yield(); presentPreparedCrop() }
            }
        }
        .sheet(item: $cropSelection) { request in
            PhotoCropView(image: request.preview, targetPixelSize: request.pixelSize,
                          customCropSize: settings.customCropSize,
                          onSaveCropSize: { settings.customCropSize = $0 }) { center, size in
                try await edits.stagePhoto(for: request.target, channelOrder: request.channelOrder,
                                           cropCenter: center, expectedPixelSize: request.pixelSize,
                                           outputPixelSize: size) { request.data }
            }
        }
        .confirmationDialog(L("CACHE_RESTORE_ALL_TITLE"), isPresented: $showRestoreAllConfirm) {
            Button(L("WALLPAPER_RESTORE")) { restoreAll() }
        } message: { Text(L("CACHE_RESTORE_ALL_MESSAGE")) }
        .fullScreenCover(isPresented: $isRespringing) { NeoSpringOverlay() }
        .alert(L("COMMON_ERROR"), isPresented: Binding(get: { error != nil || store.error != nil }, set: {
            if !$0 { error = nil; store.error = nil }
        })) {
            Button(L("COMMON_OK")) { error = nil; store.error = nil }
        } message: { Text(error ?? store.error ?? "") }
    }

    private func prepareCrop(item: PhotosPickerItem, target: WallpaperTarget,
                             channelOrder: CPBitmapTemplate.ChannelOrder) {
        guard !isPreparingCrop else { return }
        isPreparingCrop = true
        Task {
            defer { isPreparingCrop = false; pickedItem = nil; pickedTarget = nil }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { throw CCError.renderFailed }
                let prepared = try await Task.detached(priority: .userInitiated) {
                    guard let preview = WallpaperService.photoPreview(data: data, maxPixelSize: 1600) else { throw CCError.renderFailed }
                    let size = try WallpaperService(channelOrder: channelOrder).targetPixelSize(for: target)
                    return (preview, size)
                }.value
                preparedCrop = PhotoCropRequest(target: target, data: data, preview: prepared.0,
                                                pixelSize: prepared.1, channelOrder: channelOrder)
                await Task.yield()
                presentPreparedCrop()
            } catch { self.error = error.localizedDescription }
        }
    }

    private func presentPreparedCrop() {
        guard !showPhotoPicker, let preparedCrop else { return }
        cropSelection = preparedCrop
        self.preparedCrop = nil
    }

    private func hasPending(_ target: WallpaperTarget) -> Bool {
        edits.pending.contains { $0.target.path == target.path }
    }

    private func preview(for target: WallpaperTarget) -> CGImage? {
        hasPending(target) ? edits.thumbnails[target.path] : store.thumbnails[target.path]
    }

    private func byteCount(for target: WallpaperTarget) -> Int {
        (hasPending(target) ? edits.byteCounts[target.path] : nil) ?? target.byteCount
    }

    private func pixelSize(for target: WallpaperTarget) -> CGSize? {
        hasPending(target) ? edits.pixelSizes[target.path] : store.pixelSizes[target.path]
    }

    private func status(for target: WallpaperTarget) -> String? {
        if let edit = edits.pending.first(where: { $0.target.path == target.path }) {
            return edit.isRestore ? L("CACHE_EDIT_PENDING_RESTORE") : L("CACHE_EDIT_PENDING_REPLACE")
        }
        if edits.appliedTargets.contains(where: { $0.path == target.path }) { return L("CACHE_EDIT_APPLIED") }
        return nil
    }

    private func canPick(_ target: WallpaperTarget) -> Bool {
        currentFileNames.contains(target.fileName)
            && edits.isReady && !edits.isWorking && !store.isLoading && !isPreparingCrop
            && !showPhotoPicker && preparedCrop == nil && cropSelection == nil
            && store.targets.contains(where: { $0.path == target.path })
            && !history.backupFailures.contains(target.fileName)
    }

    private func canRestore(_ target: WallpaperTarget) -> Bool {
        currentFileNames.contains(target.fileName)
            && edits.isReady && !edits.isWorking && !store.isLoading && !isPreparingCrop && !hasPending(target)
            && edits.appliedTargets.contains(where: { $0.path == target.path })
            && history.originalBackups.contains(where: { $0.cacheFileName == target.fileName })
            && !history.backupFailures.contains(target.fileName)
    }

    private func pick(_ target: WallpaperTarget) {
        guard canPick(target) else { return }
        pickedItem = nil
        pickedTarget = target
        showPhotoPicker = true
    }

    private func restore(_ target: WallpaperTarget) {
        guard canRestore(target), let backup = history.originalBackups.first(where: { $0.cacheFileName == target.fileName }) else { return }
        let order = settings.channelOrder
        Task {
            do { try await edits.stageRestores([backup], for: target, channelOrder: order) }
            catch { self.error = error.localizedDescription }
        }
    }

    private func restoreAll() {
        let backups = currentBackups, order = settings.channelOrder
        Task {
            do { try await edits.stageRestores(backups, channelOrder: order) }
            catch { self.error = error.localizedDescription }
        }
    }

    private func clear(_ target: WallpaperTarget) {
        Task {
            do { try await edits.clearPending(for: target) }
            catch { self.error = error.localizedDescription }
        }
    }

    private func apply() {
        Task {
            do {
                try await edits.applyPending(for: Set(currentPending.map { $0.target.path }))
                // Every successful file and its status are on disk already.
                isRespringing = true
            } catch { self.error = error.localizedDescription }
        }
    }

    private func backupSourceLabel(_ backup: HistoryStore.OriginalBackup) -> String {
        switch backup.source {
        case .firstScan: return L("HISTORY_BACKUP_FIRST_SCAN")
        case .legacy: return LF("HISTORY_BACKUP_LEGACY", backup.sourceFileName ?? backup.backupFileName)
        case .recovered: return L("HISTORY_BACKUP_RECOVERED")
        }
    }
}

/// Full-width wallpaper preview card; tapping the preview picks a photo,
/// restore / clear stay as explicit buttons under it.
@MainActor
private struct CacheTargetRow: View {
    let target: WallpaperTarget
    let image: CGImage?
    let byteCount: Int
    let pixelSize: CGSize?
    let status: String?
    let ownerLabel: String?
    let statusIsPending: Bool
    let canPick: Bool
    let canRestore: Bool
    let canClear: Bool
    let onPick: () -> Void
    let onRestore: () -> Void
    let onClear: () -> Void

    var body: some View {
        let previewImage = image
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onPick) {
                Color(uiColor: .tertiarySystemFill)
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .overlay {
                    if let previewImage {
                        Image(decorative: previewImage, scale: 1)
                            .resizable().scaledToFill()
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: "photo.badge.exclamationmark")
                                .font(.title3)
                            Text(L("BROWSER_PREVIEW_FAILED")).font(.caption)
                        }.foregroundStyle(.secondary)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                }
                .overlay(alignment: .topLeading) {
                    if let status {
                        Text(status)
                            .font(.caption2.weight(.semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(statusIsPending ? Color.orange : Color.green, in: Capsule())
                            .padding(8)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if canPick {
                        Image(systemName: "photo.on.rectangle")
                            .font(.footnote.weight(.semibold)).foregroundStyle(.white)
                            .frame(width: 32, height: 32)
                            .background(.black.opacity(0.45), in: Circle())
                            .padding(8)
                    }
                }
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain).disabled(!canPick)
            .accessibilityLabel(LF("CACHE_EDIT_PICK_FILE", target.fileName))

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(target.fileName)
                        .font(.caption.monospaced()).lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                    if let ownerLabel {
                        Label(ownerLabel, systemImage: "car.fill")
                            .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                Text(metaText).font(.caption2).foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
            }

            HStack(spacing: 10) {
                Button(action: onPick) {
                    Label(L("BROWSER_REPLACE"), systemImage: "photo.on.rectangle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent).disabled(!canPick)
                Button(action: onRestore) {
                    Label(L("WALLPAPER_RESTORE"), systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(.bordered).disabled(!canRestore)
                Button(action: onClear) {
                    Label(L("CACHE_EDIT_CLEAR"), systemImage: "xmark")
                }
                .buttonStyle(.bordered).disabled(!canClear)
            }.font(.footnote)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var metaText: String {
        let size = pixelSize.map { "\(Int($0.width)) × \(Int($0.height))" } ?? "—"
        let bytes = ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)
        return size + "\n" + bytes
    }
}

/// One session cache for the browser. Failed preview /
/// discovery results are cached too; only refresh/mutation retries them. Original
/// file bytes and full-size images never live in this store.
@MainActor
final class CarPlayBrowserStore: ObservableObject {
    static let shared = CarPlayBrowserStore()
    @Published private(set) var targets: [WallpaperTarget] = []
    @Published private(set) var thumbnails: [String: CGImage] = [:]
    @Published private(set) var pixelSizes: [String: CGSize] = [:]
    @Published private(set) var cacheDirectory: String?
    @Published private(set) var devices: [CarPlayDeviceProbe.Device] = []
    @Published private(set) var deviceError: String?
    @Published var error: String?
    @Published private(set) var isLoading = false

    private var hasLoadedOnce = false
    private var loadTask: Task<Void, Never>?
    private var generation = 0
    private var completedGeneration = 0
    private var minimumGeneration = 1
    private var revision = 0
    private var isRefreshing = false
    private var pendingForceRefresh = false
    private var subscriptions: Set<AnyCancellable> = []

    private init() {
        NotificationCenter.default.publisher(for: .carCanvasCacheDidChange).receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                invalidate()
                Task { await self.load() }
            }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification).receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                // Reload small images on next appearance, reusing the resolver
                // session result rather than doing another full discovery.
                self?.invalidate(keepTargets: true)
            }.store(in: &subscriptions)
    }

    private func invalidate(keepTargets: Bool = false) {
        revision += 1
        minimumGeneration = generation + 1
        hasLoadedOnce = false
        thumbnails = [:]
        pixelSizes = [:]
        error = nil
        if !keepTargets {
            targets = []; cacheDirectory = nil
            devices = []; deviceError = nil
        }
    }

    func load(forceRefresh: Bool = false) async {
        let requestedGeneration: Int
        if forceRefresh {
            pendingForceRefresh = true
            requestedGeneration = max(minimumGeneration, generation + (loadTask != nil && isRefreshing ? 0 : 1))
        } else {
            guard !hasLoadedOnce else { return }
            requestedGeneration = max(minimumGeneration, max(1, generation))
        }
        while completedGeneration < requestedGeneration {
            if let current = loadTask { await current.value }
            else { await startLoad(forceRefresh: forceRefresh).value }
        }
    }

    private struct Snapshot {
        let resolved: ContainerResolver.Resolved
        let thumbnails: [String: CGImage]
        let pixelSizes: [String: CGSize]
    }

    private func startLoad(forceRefresh: Bool) -> Task<Void, Never> {
        generation += 1
        let currentGeneration = generation, currentRevision = revision
        let channelOrder = SettingsStore.shared.channelOrder
        let refresh = forceRefresh || pendingForceRefresh
        pendingForceRefresh = false
        isRefreshing = refresh
        isLoading = true
        error = nil
        let task = Task { @MainActor in
            // Pairing records are a separate, slower route than the cache scan.
            // A failure here must never hide caches the scan already found.
            do {
                let paired = try await Task.detached(priority: .userInitiated) {
                    if refresh { Hotd0gAccess.invalidate() }
                    return try CarPlayDeviceProbe.devices()
                }.value
                if currentRevision == revision { devices = paired; deviceError = nil }
            } catch {
                if currentRevision == revision { devices = []; deviceError = error.localizedDescription }
            }
            do {
                let snapshot = try await Task.detached(priority: .userInitiated) {
                    let resolved = try ContainerResolver().resolve(forceRefresh: refresh)
                    let service = WallpaperService(channelOrder: channelOrder)
                    var images: [String: CGImage] = [:]
                    var sizes: [String: CGSize] = [:]
                    // A serial loop bounds peak memory to one decoded original.
                    for target in resolved.files {
                        autoreleasepool {
                            if let image = service.previewImage(for: target, resolved: resolved,
                                                                onPixelSize: { sizes[target.path] = $0 }) { images[target.path] = image }
                        }
                    }
                    try CacheEditStore.shared.reconcile(with: resolved)
                    return Snapshot(resolved: resolved, thumbnails: images, pixelSizes: sizes)
                }.value
                if currentRevision == revision {
                    targets = snapshot.resolved.files
                    thumbnails = snapshot.thumbnails
                    pixelSizes = snapshot.pixelSizes
                    cacheDirectory = snapshot.resolved.cacheDirectory
                    hasLoadedOnce = true
                }
            } catch {
                if currentRevision == revision {
                    targets = []; thumbnails = [:]; pixelSizes = [:]; cacheDirectory = nil
                    self.error = error.localizedDescription
                    hasLoadedOnce = true
                }
            }
            completedGeneration = currentGeneration
            isLoading = false
            isRefreshing = false
            loadTask = nil
        }
        loadTask = task
        return task
    }
}
