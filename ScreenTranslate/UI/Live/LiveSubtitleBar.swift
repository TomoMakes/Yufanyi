import AppKit
import SwiftUI

/// 실시간 번역 결과를 영역 옆에 보여주는 자막 바 — 클릭을 통과시키고 포커스를 빼앗지 않는다.
final class LiveSubtitleBar: NSPanel {
    private let hostingView = NSHostingView(
        rootView: LiveSubtitleView(
            display: .hidden,
            width: LiveLayout.barMinWidth,
            fixedHeight: nil,
            heightLimit: nil,
            coverOriginal: false,
            coverOpacity: AppSettings.defaultCoverOriginalOpacity,
            coverSlots: []
        )
    )
    private var currentText = ""
    private var fullTextPanel: NSPanel?

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        ignoresMouseEvents = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        contentView = hostingView
    }

    func update(display: LiveTranslationSession.Display, regionFrame: CGRect, visibleFrame: CGRect,
                lineLayouts: [OCRResult.DialogueLineLayout] = [],
                paragraphTexts: [String]? = nil,
                coverOriginal: Bool = AppSettings.shared.coverOriginalText,
                coverOpacity: Double = AppSettings.shared.coverOriginalOpacity) {
        guard display != .hidden else {
            currentText = ""
            fadeOut()
            return
        }
        switch display {
        case .subtitle(let text), .message(let text): currentText = text
        case .hidden: currentText = ""
        }

        let targetFrame: CGRect
        if coverOriginal {
            let width = LiveLayout.coverSubtitleWidth(regionWidth: regionFrame.width, visibleFrame: visibleFrame)
            let maximumHeight = LiveLayout.coverSubtitleMaxHeight(regionHeight: regionFrame.height, visibleFrame: visibleFrame)

            if case .subtitle(let text) = display, !lineLayouts.isEmpty {
                let baseFontSize = AppSettings.shared.subtitleFontSize
                let font = NSFont.systemFont(ofSize: baseFontSize)
                let rawSlots = LiveLayout.coverLineSlots(
                    text: text,
                    lineLayouts: lineLayouts,
                    regionSize: CGSize(width: width, height: regionFrame.height),
                    paragraphTexts: paragraphTexts,
                    baseFontSize: baseFontSize,
                    measureSingleLineWidth: { Self.measureSingleLineWidth($0, font: font) },
                    measureWrappedHeight: { Self.measureWrappedHeight($0, width: $1, font: font) }
                )
                let slotsBottom = rawSlots.map(\.rect.maxY).max() ?? regionFrame.height
                let truncated = slotsBottom > maximumHeight
                let panelHeight = min(max(regionFrame.height, slotsBottom), maximumHeight)
                targetFrame = LiveLayout.coverSubtitleFrame(
                    regionFrame: regionFrame,
                    barSize: CGSize(width: width, height: panelHeight),
                    visibleFrame: visibleFrame
                )
                let topOffset = max(0, targetFrame.maxY - regionFrame.maxY)
                let shiftedSlots = topOffset > 0
                    ? rawSlots.map { slot -> LiveLayout.CoverLineSlot in
                        var adjusted = slot
                        adjusted.rect.origin.y += topOffset
                        return adjusted
                    }
                    : rawSlots
                hostingView.rootView = LiveSubtitleView(
                    display: display,
                    width: width,
                    fixedHeight: panelHeight,
                    heightLimit: truncated ? maximumHeight : nil,
                    coverOriginal: true,
                    coverOpacity: coverOpacity,
                    coverSlots: shiftedSlots
                )
            } else {
                // 无行坐标（如「等待文字出现…」提示或无框回退）：紧凑贴合内容高度，不涂黑整块大背景
                hostingView.rootView = LiveSubtitleView(
                    display: display,
                    width: width,
                    fixedHeight: nil,
                    heightLimit: nil,
                    coverOriginal: true,
                    coverOpacity: coverOpacity,
                    coverSlots: []
                )
                let naturalSize = hostingView.fittingSize
                let truncated = naturalSize.height > maximumHeight
                let compactHeight = min(naturalSize.height, maximumHeight)
                let panelHeight = max(compactHeight, min(regionFrame.height, maximumHeight))
                targetFrame = LiveLayout.coverSubtitleFrame(
                    regionFrame: regionFrame,
                    barSize: CGSize(width: width, height: panelHeight),
                    visibleFrame: visibleFrame
                )
                hostingView.rootView = LiveSubtitleView(
                    display: display,
                    width: width,
                    fixedHeight: panelHeight,
                    heightLimit: truncated ? maximumHeight : nil,
                    coverOriginal: true,
                    coverOpacity: coverOpacity,
                    coverSlots: []
                )
            }
            hasShadow = false
        } else {
            let width = LiveLayout.subtitleBarWidth(regionWidth: regionFrame.width, visibleFrame: visibleFrame)
            hostingView.rootView = LiveSubtitleView(
                display: display,
                width: width,
                fixedHeight: nil,
                heightLimit: nil,
                coverOriginal: false,
                coverOpacity: coverOpacity,
                coverSlots: []
            )
            let naturalSize = hostingView.fittingSize
            let maximumHeight = max(60, min(visibleFrame.height * 0.35, visibleFrame.height - 32))
            let truncated = naturalSize.height > maximumHeight
            let targetHeight = min(naturalSize.height, maximumHeight)
            hostingView.rootView = LiveSubtitleView(
                display: display,
                width: width,
                fixedHeight: truncated ? maximumHeight : nil,
                heightLimit: truncated ? maximumHeight : nil,
                coverOriginal: false,
                coverOpacity: coverOpacity,
                coverSlots: []
            )
            hasShadow = true
            targetFrame = LiveLayout.subtitleBarFrame(
                regionFrame: regionFrame,
                barSize: CGSize(width: width, height: targetHeight),
                toolbarHeight: LiveRegionWindow.toolbarSize.height,
                visibleFrame: visibleFrame
            )
        }

        setFrame(targetFrame, display: true)
        if !isVisible {
            alphaValue = 0
            orderFrontRegardless()
        }
        if alphaValue < 1 {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                self.animator().alphaValue = 1
            }
        }
    }

    private static func measureSingleLineWidth(_ text: String, font: NSFont) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let rect = (text as NSString).boundingRect(
            with: NSSize(width: CGFloat.greatestFiniteMagnitude, height: font.pointSize * 2),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        )
        return rect.width
    }

    private static func measureWrappedHeight(_ text: String, width: CGFloat, font: NSFont) -> CGFloat {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .paragraphStyle: style]
        let rect = (text as NSString).boundingRect(
            with: NSSize(width: max(1, width), height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        )
        return rect.height
    }

    func showFullText() {
        guard !currentText.isEmpty else { return }
        fullTextPanel?.close()
        let panel = NSPanel(contentRect: CGRect(x: 0, y: 0, width: 620, height: 420),
                            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.title = L10n.liveFullTextSnapshot
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let scroll = NSScrollView(frame: panel.contentView!.bounds)
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        let text = NSTextView(frame: scroll.bounds)
        text.isEditable = false
        text.isSelectable = true
        text.isVerticallyResizable = true
        text.isHorizontallyResizable = false
        text.autoresizingMask = [.width]
        text.textContainer?.widthTracksTextView = true
        text.textContainerInset = NSSize(width: 16, height: 16)
        text.font = .systemFont(ofSize: AppSettings.shared.subtitleFontSize)
        text.string = currentText
        scroll.documentView = text
        panel.contentView = scroll
        panel.center()
        fullTextPanel = panel
        panel.makeKeyAndOrderFront(nil)
    }

    override func close() {
        fullTextPanel?.close()
        fullTextPanel = nil
        super.close()
    }

    private func fadeOut() {
        guard isVisible else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.15
            self.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            // NSAnimationContext 완료 핸들러는 메인 스레드에서 불리지만 @Sendable로 선언되어 있다
            MainActor.assumeIsolated {
                guard let self, self.alphaValue == 0 else { return }
                self.orderOut(nil)
            }
        })
    }
}

private struct LiveSubtitleView: View {
    let display: LiveTranslationSession.Display
    let width: CGFloat
    let fixedHeight: CGFloat?
    let heightLimit: CGFloat?
    let coverOriginal: Bool
    let coverOpacity: Double
    let coverSlots: [LiveLayout.CoverLineSlot]

    private var isMessage: Bool {
        if case .message = display { return true }
        return false
    }

    var body: some View {
        if coverOriginal && !coverSlots.isEmpty {
            lineByLineCoverBody
        } else if coverOriginal {
            compactCoverFallbackBody
        } else {
            classicBarBody
        }
    }

    /// 逐行盖住原文：只遮住有日文的每一行，行间距与空背景完全透明
    private var lineByLineCoverBody: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(Array(coverSlots.enumerated()), id: \.offset) { _, slot in
                ZStack(alignment: .leading) {
                    CoverPillBackground(cornerRadius: 6, opacity: coverOpacity)
                    if !slot.text.isEmpty {
                        Text(slot.text)
                            .font(.system(size: slot.fontSize > 0 ? slot.fontSize : AppSettings.shared.subtitleFontSize))
                            .lineSpacing(2)
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.65), radius: 1.5, x: 0, y: 1)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, slot.horizontalPadding)
                            .padding(.vertical, slot.verticalPadding)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(width: slot.rect.width, height: slot.rect.height, alignment: .leading)
                .offset(x: slot.rect.minX, y: slot.rect.minY)
            }

            if heightLimit != nil {
                VStack {
                    Spacer()
                    Text(L10n.liveMoreText)
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(CoverPillBackground(cornerRadius: 6, opacity: max(coverOpacity, 0.8)))
                        .padding(.bottom, 6)
                }
                .frame(width: width, height: fixedHeight)
            }
        }
        .frame(width: width, height: fixedHeight, alignment: .topLeading)
        .clipped()
    }

    /// 盖住原文模式下的无行坐标回退（如刚开始「等待文字出现…」）：只画紧凑一条，不把整个选区涂黑
    private var compactCoverFallbackBody: some View {
        VStack(alignment: isMessage ? .center : .leading, spacing: 4) {
            content(shadowed: true)
                .multilineTextAlignment(isMessage ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: isMessage ? nil : .infinity, alignment: isMessage ? .center : .leading)
                .frame(maxHeight: heightLimit.map { max(20, $0 - 56) }, alignment: .top)
                .clipped()
            if heightLimit != nil {
                Text(L10n.liveMoreText)
                    .font(.caption)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(CoverPillBackground(cornerRadius: 6, opacity: isMessage ? min(coverOpacity, 0.72) : coverOpacity))
        .frame(width: width, height: fixedHeight, alignment: isMessage ? .center : .topLeading)
    }

    /// 原有框外字幕条模式（默认关闭盖住原文时保持 100% 原样）
    private var classicBarBody: some View {
        VStack(spacing: 4) {
            content(shadowed: false)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxHeight: heightLimit.map { max(20, $0 - 56) }, alignment: .top)
                .clipped()
            if heightLimit != nil {
                Text(L10n.liveMoreText).font(.caption).foregroundStyle(.white)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(width: width, height: fixedHeight)
        .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func content(shadowed: Bool) -> some View {
        switch display {
        case .subtitle(let text):
            Text(text)
                .font(.system(size: AppSettings.shared.subtitleFontSize))  // 字幕字体固定系统字体（字体选择以后作为收费功能）
                .lineSpacing(shadowed ? 2 : 0)
                .foregroundStyle(.white)
                .shadow(color: shadowed ? .black.opacity(0.65) : .clear, radius: 1.5, x: 0, y: 1)
        case .message(let text):
            Text(text)
                .font(.callout)
                .foregroundStyle(.white.opacity(0.85))
        case .hidden:
            EmptyView()
        }
    }
}

/// 盖住原文单行遮罩底：低/中不透明度时用毛玻璃把底下日文柔化盖掉（避免重影），高不透明度渐进到纯黑底。
private struct CoverPillBackground: View {
    let cornerRadius: CGFloat
    let opacity: Double

    private var tintAlpha: Double {
        max(0, min(1, (opacity - 0.30) / 0.70))
    }

    var body: some View {
        ZStack {
            FrostedCoverBackdrop(cornerRadius: cornerRadius, opacity: opacity)
            RoundedRectangle(cornerRadius: cornerRadius)
                .fill(Color.black.opacity(tintAlpha))
        }
    }
}

private struct FrostedCoverBackdrop: NSViewRepresentable {
    let cornerRadius: CGFloat
    let opacity: Double

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .hudWindow
        view.state = .active
        view.wantsLayer = true
        view.maskImage = Self.roundedMaskImage(cornerRadius: cornerRadius)
        view.alphaValue = Self.blurAlpha(for: opacity)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.state = .active
        view.alphaValue = Self.blurAlpha(for: opacity)
    }

    private static func blurAlpha(for opacity: Double) -> CGFloat {
        CGFloat(min(1.0, max(0.0, opacity * 1.15)))
    }

    private static func roundedMaskImage(cornerRadius: CGFloat) -> NSImage {
        let edge = max(2, cornerRadius * 2 + 2)
        let size = NSSize(width: edge, height: edge)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: cornerRadius, left: cornerRadius,
                                       bottom: cornerRadius, right: cornerRadius)
        image.resizingMode = .stretch
        return image
    }
}
