import AppKit
import KeyboardShortcuts
import ServiceManagement
import SwiftUI
import TelemetryDeck
import Translation
import UniformTypeIdentifiers

struct SettingsView: View {
    @State private var settings = AppSettings.shared
    @State private var packManager = LanguagePackManager()
    @State private var showDownloadAlert = false
    @State private var pendingDownloadCode: String?
    @State private var launchAtLogin = (SMAppService.mainApp.status == .enabled)
    @State private var isDownloading = false
    @State private var downloadStartTime: Date?

    /// @AppStorage로 직접 관찰 — 시스템이 아이콘을 빼서 값이 바뀌어도 토글이 따라온다
    @AppStorage(AppSettings.showMenuBarIconKey) private var showMenuBarIcon = true
    @AppStorage(AppSettings.showHitRateInMenuBarKey) private var showHitRateInMenuBar = true
    @AppStorage(AppSettings.coverOriginalTextKey) private var coverOriginalText = false
    @AppStorage(AppSettings.coverOriginalOpacityKey) private var coverOriginalOpacity = AppSettings.defaultCoverOriginalOpacity
    @AppStorage(AppSettings.lunaLookAlikeKey) private var lunaLookAlike = false
    @AppStorage(AppSettings.lunaFallbackTranslateKey) private var lunaFallbackTranslate = false
    @AppStorage(LunaMissRecorder.enabledKey) private var recordLunaMisses = false
    @State private var feedbackCopied = false
    @State private var showHideIconConfirm = false
    @State private var libraryStore = LunaLibraryStore.shared
    @State private var libraryToRemove: LunaLibraryStore.Library?
    @State private var libraryForNameOverrides: LunaLibraryStore.Library?
    @State private var libraryImportError: String?

    var body: some View {
        TabView {
            commonTab
                .tabItem { Label(L10n.generalTab, systemImage: "star") }
            moreTab
                .tabItem { Label(L10n.advancedTab, systemImage: "ellipsis.circle") }
        }
        .frame(width: 500)
        .fixedSize(horizontal: false, vertical: true)
        .task {
            libraryStore.migrateLegacyPathIfNeeded()
            await packManager.refreshAllStatuses()
            let selected = settings.translationProviderName
            if !settings.canUse(selected) {
                settings.translationProviderName = .apple
                AppOrchestrator.shared.updateTranslationProvider()
            }
        }
        .alert(L10n.languagePackNotInstalled, isPresented: $showDownloadAlert) {
            Button(L10n.download) {
                isDownloading = true
                downloadStartTime = Date()
                Task {
                    let downloadCode = pendingDownloadCode ?? normalizedSubtitleLanguageCode
                    let installedRef = packManager.findInstalledLanguage(excluding: downloadCode) ?? "en"

                    let source: Locale.Language
                    let target: Locale.Language
                    if downloadCode == settings.sourceLanguageCode {
                        source = Locale.Language(identifier: downloadCode)
                        target = Locale.Language(identifier: installedRef)
                    } else {
                        source = Locale.Language(identifier: installedRef)
                        target = Locale.Language(identifier: downloadCode)
                    }

                    do {
                        _ = try await TranslationBridge.shared.translate(
                            text: " ", from: source, to: target
                        )
                    } catch {
                        // 下载弹窗结束后仍刷新一次系统语言包状态
                    }
                    await packManager.refreshAllStatuses()
                    isDownloading = false
                }
            }
            .keyboardShortcut(.defaultAction)
            Button(L10n.later, role: .cancel) {}
        } message: {
            if let code = pendingDownloadCode,
               let name = AppSettings.supportedLanguages.first(where: { $0.code == code })?.name {
                Text(L10n.languagePackMessage(name: name))
            }
        }
        .alert(L10n.hideMenuBarIconTitle, isPresented: $showHideIconConfirm) {
            Button(L10n.hideMenuBarIconConfirm) {
                showMenuBarIcon = false
                TelemetryDeck.signal("menuBarIconHidden")
            }
            .keyboardShortcut(.defaultAction)
            Button(L10n.cancel, role: .cancel) {}
        } message: {
            Text(hideMenuBarIconMessage)
        }
        .overlay {
            if isDownloading {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        HStack(spacing: 8) {
                            Text(L10n.downloading)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                            if let start = downloadStartTime {
                                Text(DateFormatting.elapsedText(from: start))
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                    .monospacedDigit()
                            }
                        }
                    }
                    Text(L10n.downloadingHint)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.ultraThinMaterial)
            }
        }
    }

    // MARK: - 第 1 页：常用

    private var commonTab: some View {
        Form {
            Section {
                if libraryStore.libraries.isEmpty {
                    Text(L10n.lunaLibraryEmpty)
                        .foregroundStyle(.secondary)
                }
                ForEach(libraryStore.libraries) { library in
                    HStack(spacing: 8) {
                        Button {
                            AppOrchestrator.shared.activateLunaLibrary(library)
                        } label: {
                            Image(systemName: libraryStore.activeID == library.id ? "largecircle.fill.circle" : "circle")
                                .foregroundStyle(libraryStore.activeID == library.id ? Color.accentColor : .secondary)
                        }
                        .buttonStyle(.plain)
                        .help(L10n.lunaLibraryUse)

                        Text(library.name)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Spacer()

                        Button(library.nameOverrides.isEmpty
                               ? L10n.lunaNameButton
                               : L10n.lunaNameButtonWithCount(library.nameOverrides.count)) {
                            libraryForNameOverrides = library
                        }
                        .controlSize(.small)

                        Button(L10n.lunaLibraryRemove) {
                            libraryToRemove = library
                        }
                        .controlSize(.small)
                    }
                }
                HStack(spacing: 12) {
                    Text(libraryStore.canImport
                         ? L10n.lunaLibraryShortHelp
                         : L10n.lunaLibraryLimitNote(LunaLibraryStore.maxCount))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(L10n.lunaLibraryImport) {
                        importLunaLibrary()
                    }
                    .disabled(!libraryStore.canImport)
                }
            } header: {
                HStack {
                    Text(L10n.lunaLibraryMenuSection)
                    Spacer()
                    Text("\(libraryStore.libraries.count) / \(LunaLibraryStore.maxCount)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .alert(L10n.lunaLibraryRemoveTitle, isPresented: Binding(
                get: { libraryToRemove != nil },
                set: { if !$0 { libraryToRemove = nil } }
            ), presenting: libraryToRemove) { library in
                Button(L10n.lunaLibraryRemove, role: .destructive) {
                    libraryStore.remove(library)
                    AppOrchestrator.shared.reloadLiveSessionIfUsingLuna()
                }
            } message: { library in
                Text(L10n.lunaLibraryRemoveMessage(library.name))
            }
            .alert(L10n.lunaLibraryImportFailed, isPresented: Binding(
                get: { libraryImportError != nil },
                set: { if !$0 { libraryImportError = nil } }
            )) {
                Button("OK") {}
            } message: {
                Text(libraryImportError ?? "")
            }
            .sheet(item: $libraryForNameOverrides) { library in
                LunaNameOverridesSheet(libraryID: library.id)
            }

            Section(L10n.subtitleAndControlsSection) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.subtitleScriptTitle)
                        Text(L10n.subtitleScriptShortDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker(L10n.subtitleScriptTitle, selection: subtitleLanguageBinding) {
                        Text(L10n.subtitleScriptHans).tag("zh-Hans")
                        Text(L10n.subtitleScriptHant).tag("zh-Hant")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 176)
                }

                Stepper(value: $settings.subtitleFontSize, in: AppSettings.subtitleFontSizeRange, step: 1) {
                    HStack {
                        Text(L10n.popupFontSize)
                        Spacer()
                        Text("\(Int(settings.subtitleFontSize))pt")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
                .help(L10n.popupFontSizeDesc)
                .onChange(of: settings.subtitleFontSize) { _, _ in
                    AppOrchestrator.shared.refreshLiveSubtitleAppearance()
                }

                Toggle(isOn: $coverOriginalText) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.coverOriginalText)
                        Text(L10n.coverOriginalTextDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .onChange(of: coverOriginalText) { _, _ in
                    AppOrchestrator.shared.refreshLiveSubtitleAppearance()
                }

                if coverOriginalText {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(L10n.coverOriginalOpacity)
                            Spacer()
                            Text("\(Int(round(coverOriginalOpacity * 100)))%")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $coverOriginalOpacity, in: AppSettings.coverOriginalOpacityRange, step: 0.05)
                            .onChange(of: coverOriginalOpacity) { _, _ in
                                AppOrchestrator.shared.refreshLiveSubtitleAppearance()
                            }
                    }
                }

                KeyboardShortcuts.Recorder(L10n.liveTranslateShortcut, name: .liveTranslate)
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
    }

    // MARK: - 第 2 页：更多

    private var moreTab: some View {
        Form {
            Section(L10n.recognitionAndFallbackSection) {
                Toggle(isOn: $lunaLookAlike) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.lunaLookAlikeToggle)
                        Text(L10n.lunaLookAlikeDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $lunaFallbackTranslate) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.lunaFallbackToggle)
                        Text(L10n.lunaFallbackDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .onChange(of: lunaFallbackTranslate) { _, enabled in
                    guard enabled else { return }
                    promptLanguagePackIfNeeded(for: normalizedSubtitleLanguageCode)
                }
            }

            Section(L10n.missFeedbackSection) {
                Toggle(isOn: $recordLunaMisses) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.missRecordToggle)
                        Text(L10n.missRecordDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 8) {
                    Button(feedbackCopied ? L10n.feedbackCopied : L10n.feedbackCopy) {
                        AppOrchestrator.shared.copyLunaFeedback()
                        feedbackCopied = true
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            feedbackCopied = false
                        }
                    }
                    Button(L10n.feedbackOpenFolder) {
                        AppOrchestrator.shared.openMissFolder()
                    }
                    Spacer()
                    Text(L10n.feedbackShortHelp)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section(L10n.appAndMenuBarSection) {
                Picker(L10n.appLanguageLabel, selection: $settings.appLanguage) {
                    Text("简体中文").tag("zh-Hans")
                    Text("繁體中文").tag("zh-Hant")
                    Text("English").tag("en")
                }
                .pickerStyle(.menu)
                .help(L10n.appLanguageHelp)

                Toggle(L10n.launchAtLogin, isOn: $launchAtLogin)
                    .help(L10n.launchAtLoginHelp)
                    .onChange(of: launchAtLogin) { _, newValue in
                        Task {
                            do {
                                if newValue {
                                    try SMAppService.mainApp.register()
                                } else {
                                    try await SMAppService.mainApp.unregister()
                                }
                            } catch {
                                launchAtLogin = (SMAppService.mainApp.status == .enabled)
                            }
                        }
                    }

                Toggle(isOn: $showHitRateInMenuBar) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.showHitRateInMenuBar)
                        Text(L10n.showHitRateInMenuBarDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(!showMenuBarIcon)

                Toggle(isOn: menuBarIconBinding) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.showMenuBarIcon)
                        Text(showMenuBarIcon ? L10n.menuBarIconDesc : L10n.menuBarIconHiddenDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .help(L10n.showMenuBarIconHelp)

                // macOS 26 起系统控制中心允许用户单独隐藏某个 App 的菜单栏图标
                if #available(macOS 26, *) {
                    if showMenuBarIcon {
                        Button(L10n.menuBarIconMissing) {
                            openSystemMenuBarSettings()
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }
                }

                // 菜单栏图标被隐藏时，这里仍保留关于和退出入口
                HStack {
                    Button(L10n.aboutApp) {
                        AppOrchestrator.shared.showAbout()
                    }
                    Spacer()
                    Button(L10n.quit) {
                        NSApplication.shared.terminate(nil)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
    }

    // MARK: - Helpers

    private var normalizedSubtitleLanguageCode: String {
        settings.shouldConvertLunaSubtitleToTraditional ? "zh-Hant" : "zh-Hans"
    }

    private var subtitleLanguageBinding: Binding<String> {
        Binding(
            get: { normalizedSubtitleLanguageCode },
            set: { newValue in
                let code = (newValue == "zh-Hant") ? "zh-Hant" : "zh-Hans"
                settings.targetLanguageCode = code
                settings.lunaSubtitleScript = .followTargetLanguage
                AppOrchestrator.shared.refreshLiveSubtitleScript()
                if lunaFallbackTranslate {
                    promptLanguagePackIfNeeded(for: code)
                }
            }
        )
    }

    private func promptLanguagePackIfNeeded(for code: String) {
        if packManager.languageStatuses[code] == .available {
            pendingDownloadCode = code
            showDownloadAlert = true
        }
    }

    private func importLunaLibrary() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = L10n.lunaLibraryImportPanel
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try libraryStore.importDatabase(from: url)
            AppOrchestrator.shared.reloadLiveSessionIfUsingLuna()
        } catch {
            libraryImportError = error.errorDescription
        }
    }

    /// 隐藏图标前弹出确认，避免用户找不到入口
    private var menuBarIconBinding: Binding<Bool> {
        Binding(
            get: { showMenuBarIcon },
            set: { isOn in
                if isOn {
                    showMenuBarIcon = true
                } else {
                    showHideIconConfirm = true
                }
            }
        )
    }

    /// 若实时翻译未绑定快捷键，提醒用户隐藏图标后需重新打开 App 才能进设置
    private var hideMenuBarIconMessage: String {
        let missing = MenuBarIconPolicy.featuresWithoutShortcut(
            hasScreenTranslateShortcut: KeyboardShortcuts.getShortcut(for: .translate) != nil,
            hasDragTranslateShortcut: KeyboardShortcuts.getShortcut(for: .dragTranslate) != nil,
            dragTranslateMode: settings.dragTranslateMode,
            hasQuickTranslateShortcut: KeyboardShortcuts.getShortcut(for: .quickTranslate) != nil,
            liveTranslateEnabled: settings.liveTranslateEnabled,
            hasLiveTranslateShortcut: KeyboardShortcuts.getShortcut(for: .liveTranslate) != nil
        )
        return MenuBarIconPolicy.hideConfirmationMessage(featuresWithoutShortcut: missing)
    }

    private func openSystemMenuBarSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }
}
