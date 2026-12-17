import AppKit
import KeyboardShortcuts
import SwiftUI

struct MenuBarView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(LunaMissRecorder.enabledKey) private var recordMisses = false
    @AppStorage(AppSettings.coverOriginalTextKey) private var coverOriginalText = false
    @AppStorage(AppSettings.coverOriginalOpacityKey) private var coverOriginalOpacity = AppSettings.defaultCoverOriginalOpacity
    @AppStorage(AppSettings.autoHideLiveBorderKey) private var autoHideLiveBorder = false
    @State private var libraryStore = LunaLibraryStore.shared
    @State private var updateChecker = UpdateChecker.shared
    @State private var hoveredID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if AppOrchestrator.shared.liveHitStats?.showsLowRateWarning == true {
                Text(L10n.hitRateLowWarning)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                if !recordMisses {
                    menuRow(id: "enableMiss", title: L10n.missRecordMenuEnable) {
                        recordMisses = true
                    }
                }
                menuDivider
            }

            // 开始 / 停止实时翻译（主按钮浅底高亮）
            primaryLiveRow

            menuDivider

            // 预翻译库分组（直观切换 + 右侧蓝色 ✕ 直接删除）
            HStack {
                Text(L10n.lunaLibraryMenuSection)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(libraryStore.libraries.count)/\(LunaLibraryStore.maxCount)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.top, 2)
            .padding(.bottom, 2)

            if libraryStore.libraries.isEmpty {
                Text(L10n.lunaLibraryEmpty)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 4)
            } else {
                ForEach(libraryStore.libraries) { library in
                    libraryRow(library)
                }
            }

            if libraryStore.canImport {
                menuRow(id: "importLibrary", title: L10n.lunaLibraryImport) {
                    dismiss()
                    DispatchQueue.main.async {
                        AppOrchestrator.shared.importLunaLibraryFromMenu()
                    }
                }
            } else {
                Text(L10n.lunaLibraryFullMenuHint(LunaLibraryStore.maxCount))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 5)
            }

            menuDivider

            // 译文盖住原文、自动隐藏框选边框 & 设置
            menuRow(id: "coverOriginalText", title: L10n.coverOriginalText, checked: coverOriginalText) {
                coverOriginalText.toggle()
                AppOrchestrator.shared.refreshLiveSubtitleAppearance()
            }
            .help(L10n.coverOriginalTextDesc)

            if coverOriginalText {
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(L10n.coverOriginalOpacity)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(Int(round(coverOriginalOpacity * 100)))%")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $coverOriginalOpacity, in: AppSettings.coverOriginalOpacityRange, step: 0.05)
                        .controlSize(.small)
                        .onChange(of: coverOriginalOpacity) { _, _ in
                            AppOrchestrator.shared.refreshLiveSubtitleAppearance()
                        }
                }
                .padding(.leading, 24)
                .padding(.trailing, 10)
                .padding(.vertical, 3)
            }

            menuRow(id: "autoHideBorder", title: L10n.autoHideLiveBorder, checked: autoHideLiveBorder) {
                autoHideLiveBorder.toggle()
            }
            .help(L10n.autoHideLiveBorderDesc)

            menuRow(id: "settings", title: L10n.settingsMenu, shortcut: "⌘,") {
                dismiss()
                AppOrchestrator.shared.showSettings()
            }

            menuDivider

            // 联系作者 / 获取更新（平时显示当前版本号，有新版时亮出蓝色 NEW 胶囊）
            contactAndUpdateRow

            menuDivider

            menuRow(id: "quit", title: L10n.quit) {
                NSApplication.shared.terminate(nil)
            }
        }
        .padding(6)
        .frame(width: 304)
    }

    // MARK: - Subviews

    private var menuDivider: some View {
        Divider()
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
    }

    private func libraryRow(_ library: LunaLibraryStore.Library) -> some View {
        let isActive = libraryStore.activeID == library.id
        let rowID = "lib-\(library.id)"
        let isHovered = hoveredID == rowID

        return HStack(spacing: 6) {
            Button {
                AppOrchestrator.shared.activateLunaLibrary(library)
            } label: {
                HStack(spacing: 0) {
                    ZStack {
                        if isActive {
                            Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    .frame(width: 18, alignment: .leading)

                    Text(library.name)
                        .font(.system(size: 13))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .foregroundStyle(.primary)

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                confirmRemove(library)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 20, height: 20)
                    .background(Color.accentColor.opacity(0.14), in: Circle())
            }
            .buttonStyle(.plain)
            .help(L10n.lunaLibraryRemove)
        }
        .padding(.leading, 6)
        .padding(.trailing, 6)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isActive ? Color.accentColor.opacity(0.10) : (isHovered ? Color.primary.opacity(0.06) : Color.clear))
        )
        .onHover { hovering in
            hoveredID = hovering ? rowID : (hoveredID == rowID ? nil : hoveredID)
        }
    }

    private var primaryLiveRow: some View {
        let rowID = "liveTranslate"
        let isHovered = hoveredID == rowID
        let isLive = AppOrchestrator.shared.isLiveTranslating
        let shortcut = KeyboardShortcuts.getShortcut(for: .liveTranslate)?.description

        return Button {
            dismiss()
            AppOrchestrator.shared.toggleLiveTranslation()
        } label: {
            HStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(isLive ? Color.red : Color.accentColor)
                        .frame(width: 7, height: 7)
                }
                .frame(width: 18, alignment: .leading)

                Text(isLive ? L10n.stopLiveTranslation : L10n.liveTranslateMenu)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if let shortcut, !shortcut.isEmpty {
                    Text(shortcut)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill((isLive ? Color.red : Color.accentColor).opacity(isHovered ? 0.18 : 0.11))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredID = hovering ? rowID : (hoveredID == rowID ? nil : hoveredID)
        }
    }

    private var contactAndUpdateRow: some View {
        let rowID = "contact"
        let isHovered = hoveredID == rowID
        let availableUpdate = updateChecker.availableUpdate

        return Button {
            dismiss()
            AppOrchestrator.shared.showContact()
        } label: {
            HStack(spacing: 0) {
                Color.clear.frame(width: 18, height: 1)

                Text(L10n.contactAuthor)
                    .font(.system(size: 13, weight: availableUpdate == nil ? .regular : .medium))
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if let update = availableUpdate {
                    Text("NEW v\(update.version)")
                        .font(.system(size: 10, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.accentColor, in: Capsule())
                } else {
                    Text("v\(AppVersion.version)")
                        .font(.system(size: 11))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        availableUpdate != nil
                            ? Color.accentColor.opacity(isHovered ? 0.14 : 0.08)
                            : (isHovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredID = hovering ? rowID : (hoveredID == rowID ? nil : hoveredID)
        }
    }

    private func menuRow(
        id: String,
        title: String,
        shortcut: String? = nil,
        checked: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        let isHovered = hoveredID == id
        return Button(action: action) {
            HStack(spacing: 0) {
                ZStack {
                    if checked {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .frame(width: 18, alignment: .leading)

                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)

                Spacer(minLength: 8)

                if let shortcut, !shortcut.isEmpty {
                    Text(shortcut)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isHovered ? Color.primary.opacity(0.06) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            hoveredID = hovering ? id : (hoveredID == id ? nil : hoveredID)
        }
    }

    private func confirmRemove(_ library: LunaLibraryStore.Library) {
        dismiss()
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = L10n.lunaLibraryRemoveTitle
            alert.informativeText = L10n.lunaLibraryRemoveMessage(library.name)
            alert.addButton(withTitle: L10n.lunaLibraryRemove)
            alert.addButton(withTitle: L10n.cancel)
            if alert.runModal() == .alertFirstButtonReturn {
                libraryStore.remove(library)
                AppOrchestrator.shared.reloadLiveSessionIfUsingLuna()
            }
        }
    }
}
