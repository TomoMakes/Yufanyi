import SwiftUI

/// 单个预翻译库的「主角改名」设置弹窗（方案 B）：
/// 默认只需填 1 格「你在游戏里起的新名字」；库里原名与原中文名由后台自动识别。
/// 每条仅保留可选的「改字幕名」单框，方便日文游戏只能输假名（如 ユキ）时指定中文字幕显示名（如 小雪）。
struct LunaNameOverridesSheet: View {
    let libraryID: String
    @Environment(\.dismiss) private var dismiss
    @State private var libraryStore = LunaLibraryStore.shared
    @State private var newCustomName = ""
    @State private var expandedIDs: Set<String> = []

    private var library: LunaLibraryStore.Library? {
        libraryStore.library(withID: libraryID)
    }

    private var overrides: [LunaPretranslationProvider.NameOverride] {
        library?.nameOverrides ?? []
    }

    private var canAddNewName: Bool {
        !newCustomName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                // 顶栏：仅展示标题和对应词库名
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.lunaNameSheetTitle)
                        .font(.headline)
                    if let name = library?.name {
                        Text(name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                // 一句话说明
                Text(L10n.lunaNameSheetIntro)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                // 单格快捷添加
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        TextField(L10n.lunaNameQuickPlaceholder, text: $newCustomName)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { addQuickOverride() }
                        Button(L10n.lunaNameQuickAdd) {
                            addQuickOverride()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!canAddNewName)
                    }
                    Text(L10n.lunaNameQuickHint)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                Divider()

                // 已添加 / 自动识别到的改名列表
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if overrides.isEmpty {
                            Text(L10n.lunaNameEmpty)
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 24)
                        } else {
                            ForEach(overrides) { item in
                                overrideCard(item)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(minHeight: 150, maxHeight: 320)
            }
            .padding(18)

            Divider()

            // 底部栏：macOS 规范「完成」放右下角，不抢输入框回车键
            HStack {
                Spacer()
                Button(L10n.lunaNameDone) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .frame(width: 480)
    }

    @ViewBuilder
    private func overrideCard(_ item: LunaPretranslationProvider.NameOverride) -> some View {
        let isExpanded = expandedIDs.contains(item.id)
        let trimmedOrigTrans = item.originalTranslationName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCustomTrans = item.customTranslationName.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        if item.originalName.isEmpty {
                            Text(L10n.lunaNamePendingBadge)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(Color.orange.opacity(0.14), in: Capsule())
                        } else {
                            Text(item.originalName)
                                .font(.body)
                                .foregroundStyle(.secondary)
                        }
                        Text("→")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        Text(item.customName)
                            .font(.body.weight(.semibold))
                    }

                    if item.originalName.isEmpty {
                        Text(L10n.lunaNameWaitingAutoLearn)
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    } else if !trimmedOrigTrans.isEmpty, !trimmedCustomTrans.isEmpty {
                        Text(L10n.lunaNameTransSummary(
                            from: trimmedOrigTrans,
                            to: trimmedCustomTrans
                        ))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    } else if !trimmedCustomTrans.isEmpty {
                        Text(L10n.lunaNameTransTargetOnly(trimmedCustomTrans))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button(isExpanded ? L10n.lunaNameCollapse : L10n.lunaNameEditSubtitle) {
                    if isExpanded {
                        expandedIDs.remove(item.id)
                    } else {
                        expandedIDs.insert(item.id)
                    }
                }
                .controlSize(.small)
                Button(role: .destructive) {
                    removeOverride(id: item.id)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
                .help(L10n.delete)
            }

            if isExpanded {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(L10n.lunaNameSubtitleShowAsLabel)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                        TextField(
                            L10n.lunaNameSubtitleShowAsPlaceholder,
                            text: binding(for: item.id, keyPath: \.customTranslationName)
                        )
                        .textFieldStyle(.roundedBorder)
                        .font(.callout)
                    }
                    Text(L10n.lunaNameSubtitleEditHint)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(9)
                .background(
                    Color(nsColor: .windowBackgroundColor).opacity(0.65),
                    in: RoundedRectangle(cornerRadius: 7)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }
        }
        .padding(11)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
    }

    private func addQuickOverride() {
        let trimmed = newCustomName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var list = overrides
        if !list.contains(where: { $0.customName == trimmed }) {
            list.append(LunaPretranslationProvider.NameOverride(customName: trimmed))
            save(list)
        }
        newCustomName = ""
    }

    private func removeOverride(id: String) {
        var list = overrides
        list.removeAll { $0.id == id }
        expandedIDs.remove(id)
        save(list)
    }

    private func binding(
        for id: String,
        keyPath: WritableKeyPath<LunaPretranslationProvider.NameOverride, String>
    ) -> Binding<String> {
        Binding(
            get: {
                overrides.first(where: { $0.id == id })?[keyPath: keyPath] ?? ""
            },
            set: { newValue in
                var list = overrides
                guard let idx = list.firstIndex(where: { $0.id == id }) else { return }
                list[idx][keyPath: keyPath] = newValue
                save(list)
            }
        )
    }

    private func save(_ list: [LunaPretranslationProvider.NameOverride]) {
        libraryStore.updateNameOverrides(for: libraryID, overrides: list)
        AppOrchestrator.shared.syncNameOverridesToLiveSession(for: libraryID)
    }
}
