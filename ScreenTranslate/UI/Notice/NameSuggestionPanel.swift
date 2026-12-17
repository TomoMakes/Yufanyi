import AppKit
import SwiftUI

/// 检测到主角改名时在屏幕上方弹出的确认卡片：
/// - 不抢游戏窗口焦点，但支持单次点击直接触发按钮；
/// - 不会自动消失，直到用户点「确认启用」或「忽略」（或结束实时翻译）；
/// - 支持按住卡片空白处拖动，避免挡住游戏画面。
final class NameSuggestionPanel: NSPanel {
    let suggestion: LunaPretranslationProvider.NameSuggestion
    var onDidClose: (() -> Void)?
    private var didClose = false

    init(
        suggestion: LunaPretranslationProvider.NameSuggestion,
        onConfirm: @escaping () -> Void,
        onIgnore: @escaping () -> Void
    ) {
        self.suggestion = suggestion
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .statusBar
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let hostingView = FirstMouseHostingView(
            rootView: NameSuggestionView(
                suggestion: suggestion,
                onConfirm: { [weak self] in
                    onConfirm()
                    self?.close()
                },
                onIgnore: { [weak self] in
                    onIgnore()
                    self?.close()
                }
            )
        )
        contentView = hostingView
        setContentSize(hostingView.fittingSize)
    }

    func present(on screen: NSScreen?) {
        guard let screen = screen ?? NSScreen.main else { return }
        didClose = false
        let visible = screen.visibleFrame
        let originX = max(visible.minX + 12, min(visible.midX - frame.width / 2, visible.maxX - frame.width - 12))
        let originY = max(visible.minY + 12, visible.maxY - frame.height - 24)
        setFrameOrigin(NSPoint(x: originX, y: originY))

        alphaValue = 0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            self.animator().alphaValue = 1
        }
    }

    override func close() {
        super.close()
        guard !didClose else { return }
        didClose = true
        onDidClose?()
    }

    override var canBecomeKey: Bool { true }
}

/// 允许在游戏窗口处于前台时，鼠标点一次提示窗按钮就直接生效，不用点两下。
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

private struct NameSuggestionView: View {
    let suggestion: LunaPretranslationProvider.NameSuggestion
    let onConfirm: () -> Void
    let onIgnore: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(L10n.lunaNameSuggestionTitle)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.secondary)

                Text(L10n.lunaNameSuggestionBody(
                    original: suggestion.originalName,
                    custom: suggestion.customName
                ))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
            }
            .lineLimit(1)

            Spacer(minLength: 10)

            Button(action: onIgnore) {
                Text(L10n.lunaNameSuggestionIgnore)
                    .font(.system(size: 13, weight: .medium))
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)

            Button(action: onConfirm) {
                Text(L10n.lunaNameSuggestionConfirm)
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.regular)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .fixedSize()
        .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.16), lineWidth: 1)
        )
    }
}
