import SwiftUI

@MainActor
struct SettingsView: View {
    @EnvironmentObject private var settings: SettingsStore
    @StateObject private var edits = CacheEditStore.shared
    @State private var showGuide = false
    @State private var showClear = false
    @State private var showLogViewer = false
    @State private var isClearing = false
    @State private var message: String?
    @State private var messageIsError = false

    private var entitledGroups: [String] { WQAccess.shared.entitledGroups }
    private var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "-"
        return "\(short) (\(build))"
    }

    var body: some View {
        Form {
            Section {
                Button { showGuide = true } label: {
                    Label(L("SETTINGS_GUIDE"), systemImage: "book.pages")
                }
            } header: {
                Text(L("SETTINGS_SECTION_GUIDE"))
            } footer: {
                Text(L("SETTINGS_GUIDE_SUBTITLE"))
            }

            Section {
                Picker(selection: $settings.channelOrder) {
                    ForEach(CPBitmapTemplate.ChannelOrder.allCases) { order in
                        Text(order.label).tag(order)
                    }
                } label: {
                    Label(L("SETTINGS_CHANNEL_ORDER"), systemImage: "paintpalette")
                }
            } header: {
                Text(L("SETTINGS_SECTION_CPBITMAP"))
            } footer: {
                Text(L("SETTINGS_CHANNEL_ORDER_FOOTER"))
            }

            Section(L("SETTINGS_SECTION_ABOUT")) {
                LabeledContent {
                    Text(appVersion).foregroundStyle(.secondary)
                } label: {
                    Label("Version", systemImage: "info.circle")
                }
                LabeledContent("Bundle", value: Bundle.main.bundleIdentifier ?? "-")
                    .font(.caption)
                LabeledContent("App Group", value: WQAccess.shared.appGroupIdentifier ?? "NONE")
                    .font(.caption)
                if entitledGroups.isEmpty {
                    Label(L("SETTINGS_APP_GROUP_NONE"), systemImage: "exclamationmark.triangle.fill")
                        .font(.caption).foregroundStyle(.orange)
                }
            }

            Section {
                Link(destination: URL(string: "https://t.me/linkpass666")!) {
                    Label(L("SETTINGS_CHANNEL_TELEGRAM"), systemImage: "paperplane")
                }
                Link(destination: URL(string: "https://afdian.com/a/linkpass")!) {
                    Label(L("SETTINGS_DONATE"), systemImage: "heart")
                }
            } header: {
                Text(L("SETTINGS_SECTION_DEVELOPER"))
            } footer: {
                Text(L("SETTINGS_CHANNEL_TELEGRAM_SUBTITLE") + " · " + L("SETTINGS_DONATE_SUBTITLE"))
            }

            Section(L("SETTINGS_SECTION_CREDITS")) {
                Link(destination: URL(string: "https://github.com/lostfnm/hotd0g")!) {
                    Label("lostfnm / hotd0g", systemImage: "link")
                }
                Link(destination: URL(string: "https://github.com/Dcsyhi1998/CarCanvas")!) {
                    Label("Dcsyhi / CarCanvas", systemImage: "link")
                }
            }

            Section {
                Button(role: .destructive) { showClear = true } label: {
                    Label(L("WALLPAPER_CLEAR_SAVED_DATA"), systemImage: "trash")
                }
                .disabled(isClearing || edits.isWorking)
                if isClearing { ProgressView(L("COMMON_PLEASE_WAIT")) }
            } footer: {
                Text(L("SETTINGS_CACHE_CLEAR_FOOTER"))
            }

            Section {
                Button { showLogViewer = true } label: {
                    Label(L("SETTINGS_LOG_VIEW"), systemImage: "doc.text.magnifyingglass")
                }
            } footer: {
                Text(L("SETTINGS_LOG_FOOTER"))
            }
        }
        .navigationTitle(L("SETTINGS_TITLE"))
        .sheet(isPresented: $showGuide) { GuideView().environmentObject(settings) }
        .confirmationDialog(L("WALLPAPER_CLEAR_CONFIRM_TITLE"), isPresented: $showClear) {
            Button(L("WALLPAPER_CLEAR"), role: .destructive) { clearCache() }
        } message: { Text(L("WALLPAPER_CLEAR_CONFIRM_MESSAGE")) }
        .alert(messageIsError ? L("COMMON_ERROR") : L("COMMON_SUCCESS"),
               isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button(L("COMMON_OK")) { message = nil }
        } message: { Text(message ?? "") }
        .sheet(isPresented: $showLogViewer) {
            LogViewerView()
        }
    }

    private func clearCache() {
        guard !isClearing && !edits.isWorking else { return }
        isClearing = true
        Task {
            do {
                let count = try await edits.clearCacheAndBackups()
                message = LF("CACHE_CLEAR_DONE", count)
                messageIsError = false
            } catch {
                message = error.localizedDescription
                messageIsError = true
            }
            isClearing = false
        }
    }
}
