import CoreGraphics
import Testing
@testable import ScreenTranslate

/// 실시간 번역 창 배치 — 영역 좌표 변환, 자막 바 위치, 이동·크기 조절 제한.
@Suite struct LiveLayoutTests {
    private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private let visible = CGRect(x: 0, y: 0, width: 1440, height: 875)  // 메뉴바 25pt 제외

    @Test("a top-left local region maps to a bottom-left global frame")
    func globalFrame() {
        let frame = LiveLayout.globalFrame(of: CGRect(x: 100, y: 700, width: 600, height: 80), screenFrame: screen)
        #expect(frame == CGRect(x: 100, y: 120, width: 600, height: 80))
    }

    @Test("the bar follows the region width within limits")
    func barWidth() {
        #expect(LiveLayout.subtitleBarWidth(regionWidth: 600, visibleFrame: visible) == 600)
        #expect(LiveLayout.subtitleBarWidth(regionWidth: 100, visibleFrame: visible) == LiveLayout.barMinWidth)
        #expect(LiveLayout.subtitleBarWidth(regionWidth: 2000, visibleFrame: visible) == 1440 - LiveLayout.screenMargin * 2)
    }

    @Test("the bar sits just below the region when there is room")
    func barBelow() {
        let region = CGRect(x: 400, y: 300, width: 600, height: 80)
        let bar = LiveLayout.subtitleBarFrame(regionFrame: region, barSize: CGSize(width: 600, height: 40),
                                              toolbarHeight: 26, visibleFrame: visible)
        #expect(bar == CGRect(x: 400, y: 300 - LiveLayout.barGap - 40, width: 600, height: 40))
    }

    @Test("the bar moves above the toolbar when the region is at the bottom")
    func barAbove() {
        let region = CGRect(x: 400, y: 10, width: 600, height: 60)
        let bar = LiveLayout.subtitleBarFrame(regionFrame: region, barSize: CGSize(width: 600, height: 40),
                                              toolbarHeight: 26, visibleFrame: visible)
        #expect(bar.minY == 70 + 26 + LiveLayout.barGap)
    }

    @Test("the bar stays inside the screen horizontally")
    func barClamped() {
        let region = CGRect(x: 1300, y: 300, width: 140, height: 60)
        let bar = LiveLayout.subtitleBarFrame(regionFrame: region, barSize: CGSize(width: 280, height: 40),
                                              toolbarHeight: 26, visibleFrame: visible)
        #expect(bar.maxX == 1440 - LiveLayout.screenMargin)
    }

    @Test("moving never pushes the region off the screen")
    func movedClamped() {
        let rect = CGRect(x: 10, y: 10, width: 200, height: 50)
        let moved = LiveLayout.moved(rect, by: CGSize(width: -100, height: 5000), within: screen.size)
        #expect(moved == CGRect(x: 0, y: 900 - 50, width: 200, height: 50))
    }

    @Test("resizing keeps a minimum size and stops at the screen edge")
    func resizedClamped() {
        let rect = CGRect(x: 1300, y: 10, width: 100, height: 50)
        let smaller = LiveLayout.resized(rect, by: CGSize(width: -500, height: -500), within: screen.size)
        #expect(smaller.size == LiveLayout.minRegionSize)
        let larger = LiveLayout.resized(rect, by: CGSize(width: 500, height: 0), within: screen.size)
        #expect(larger.maxX == 1440)
    }

    @Test("outline visibility respects auto-hide and hover controls state")
    func outlineVisibility() {
        #expect(LiveLayout.shouldShowOutline(autoHide: false, controlsVisible: false) == true)
        #expect(LiveLayout.shouldShowOutline(autoHide: false, controlsVisible: true) == true)
        #expect(LiveLayout.shouldShowOutline(autoHide: true, controlsVisible: false) == false)
        #expect(LiveLayout.shouldShowOutline(autoHide: true, controlsVisible: true) == true)
    }

    @Test("cover mode width matches narrow and wide regions within visible screen bounds")
    func coverSubtitleWidth() {
        #expect(LiveLayout.coverSubtitleWidth(regionWidth: 160, visibleFrame: visible) == 160)
        #expect(LiveLayout.coverSubtitleWidth(regionWidth: 850, visibleFrame: visible) == 850)
        #expect(LiveLayout.coverSubtitleWidth(regionWidth: 40, visibleFrame: visible) == LiveLayout.minRegionSize.width)
        #expect(LiveLayout.coverSubtitleWidth(regionWidth: 2000, visibleFrame: visible) == visible.width)
    }

    @Test("cover mode max height always allows at least the full selected region")
    func coverSubtitleMaxHeight() {
        #expect(LiveLayout.coverSubtitleMaxHeight(regionHeight: 100, visibleFrame: visible) == 875 * 0.45)
        #expect(LiveLayout.coverSubtitleMaxHeight(regionHeight: 500, visibleFrame: visible) == 500)
        #expect(LiveLayout.coverSubtitleMaxHeight(regionHeight: 1200, visibleFrame: visible) == visible.height)
    }

    @Test("cover mode fills the exact region when translated text fits inside")
    func coverSubtitleFitsRegion() {
        let region = CGRect(x: 240, y: 120, width: 900, height: 110)
        let frame = LiveLayout.coverSubtitleFrame(
            regionFrame: region,
            barSize: CGSize(width: 900, height: 44),
            visibleFrame: visible
        )
        #expect(frame == region)
    }

    @Test("cover mode expands downward from top edge when text is taller and room exists below")
    func coverSubtitleExpandsDownward() {
        let region = CGRect(x: 240, y: 100, width: 900, height: 90)
        let frame = LiveLayout.coverSubtitleFrame(
            regionFrame: region,
            barSize: CGSize(width: 900, height: 130),
            visibleFrame: visible
        )
        #expect(frame == CGRect(x: 240, y: 60, width: 900, height: 130))
        #expect(frame.contains(region))
    }

    @Test("cover mode shifts upward when overflowing near screen bottom while still covering region")
    func coverSubtitleClampsBottomAndCoversRegion() {
        let region = CGRect(x: 240, y: 10, width: 900, height: 90)
        let frame = LiveLayout.coverSubtitleFrame(
            regionFrame: region,
            barSize: CGSize(width: 900, height: 150),
            visibleFrame: visible
        )
        #expect(frame == CGRect(x: 240, y: 0, width: 900, height: 150))
        #expect(frame.contains(region))
    }

    @Test("cover mode stays directly over a region extending into the Dock area")
    func coverSubtitleOverlappingDockArea() {
        let visibleWithDock = CGRect(x: 0, y: 64, width: 1440, height: 811)
        let region = CGRect(x: 240, y: 20, width: 900, height: 90)
        let frame = LiveLayout.coverSubtitleFrame(
            regionFrame: region,
            barSize: CGSize(width: 900, height: 48),
            visibleFrame: visibleWithDock
        )
        #expect(frame == region)
    }

    @Test("OCR dialogueLineLayouts converts bottom-left pixel boxes to top-left normalized coordinates")
    func ocrDialogueLineLayoutsNormalization() {
        let blocks = [
            OCRTextBlock(text: "「とくにかわりありません。", boundingBox: CGRect(x: 40, y: 420, width: 800, height: 40)),
            OCRTextBlock(text: "食事も普通だと思います。」", boundingBox: CGRect(x: 40, y: 340, width: 820, height: 40)),
        ]
        let ocr = OCRResult(text: "", detectedLanguage: nil, confidence: 1, blocks: blocks)
        let layouts = ocr.dialogueLineLayouts(imageSize: CGSize(width: 1000, height: 500))
        #expect(layouts.count == 2)
        // 第一行距顶 (500 - 460) / 500 = 0.08
        #expect(abs(layouts[0].normalizedRect.minY - 0.08) < 0.001)
        #expect(abs(layouts[0].normalizedRect.height - 0.08) < 0.001)
        // 第二行距顶 (500 - 380) / 500 = 0.24
        #expect(abs(layouts[1].normalizedRect.minY - 0.24) < 0.001)
        #expect(layouts[0].paragraphIndex == layouts[1].paragraphIndex)
    }

    @Test("distributeCoverText splits two-line NVL sentence cleanly at Chinese punctuation")
    func distributeCoverTextSplitsAtPunctuation() {
        let lines = [
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.02, y: 0.05, width: 0.9, height: 0.08), paragraphIndex: 0, weight: 24),
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.02, y: 0.20, width: 0.9, height: 0.08), paragraphIndex: 0, weight: 28),
        ]
        let pieces = LiveLayout.distributeCoverText(
            "「没什么特别的。昨天也正常睡着了。吃饭也正常。没有感觉减少或增加」",
            across: lines
        )
        #expect(pieces.count == 2)
        #expect(pieces[0] == "「没什么特别的。昨天也正常睡着了。")
        #expect(pieces[1] == "吃饭也正常。没有感觉减少或增加」")
    }

    @Test("distributeCoverText keeps paragraphs aligned and keeps fallback prefix inline")
    func distributeCoverTextParagraphsAndFallbackPrefix() {
        let lines = [
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.02, y: 0.05, width: 0.8, height: 0.08), paragraphIndex: 0, weight: 16),
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.02, y: 0.30, width: 0.8, height: 0.08), paragraphIndex: 1, weight: 16),
        ]
        let pieces = LiveLayout.distributeCoverText("［机翻兜底］\n第一段译文。\n\n第二段译文。", across: lines)
        #expect(pieces == ["［机翻兜底］ 第一段译文。", "第二段译文。"])

        let secondParaFallback = LiveLayout.distributeCoverText("第一段译文。\n\n［机翻兜底］\n第二段机翻。", across: lines)
        #expect(secondParaFallback == ["第一段译文。", "［机翻兜底］ 第二段机翻。"])
    }

    @Test("distributeCoverText keeps very short text on first line while keeping blank mask for remaining lines")
    func distributeCoverTextShortText() {
        let lines = [
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.02, y: 0.05, width: 0.5, height: 0.08), paragraphIndex: 0, weight: 10),
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.02, y: 0.20, width: 0.3, height: 0.08), paragraphIndex: 0, weight: 6),
        ]
        let pieces = LiveLayout.distributeCoverText("「嗯，没事。」", across: lines)
        #expect(pieces == ["「嗯，没事。」", ""])
    }

    @Test("coverLineSlots covers each Japanese line individually without blacking out empty background")
    func coverLineSlotsPerLineGeometry() {
        let lines = [
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.04, y: 0.05, width: 0.85, height: 0.06), paragraphIndex: 0, weight: 20),
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.04, y: 0.20, width: 0.70, height: 0.06), paragraphIndex: 0, weight: 16),
        ]
        let slots = LiveLayout.coverLineSlots(
            text: "「没什么特别的。昨天也正常睡着了。吃饭也正常。」",
            lineLayouts: lines,
            regionSize: CGSize(width: 1000, height: 600),
            measureSingleLineWidth: { CGFloat($0.count) * 18 },
            measureWrappedHeight: { _, _ in 24 }
        )
        #expect(slots.count == 2)
        // 两行之间保留透明缝隙（第二行 y=120 附近，第一行底边远小于 120）
        #expect(slots[0].rect.maxY < slots[1].rect.minY)
        // 底部空白背景完全不被覆盖（总高 600，两行都在顶部 200 以内）
        #expect(slots[1].rect.maxY < 220)
        // 原日文每行都被对应遮罩条完整覆盖
        #expect(slots[0].rect.minX <= 40 && slots[0].rect.maxX >= 890)
        #expect(slots[1].rect.minX <= 40 && slots[1].rect.maxX >= 740)
    }

    @Test("coverLineSlots never drifts downward below original Japanese rows across 5 tightly spaced lines")
    func coverLineSlotsNoCascadeDrift() {
        let regionHeight: CGFloat = 500
        let lines = (0..<5).map { row in
            OCRResult.DialogueLineLayout(
                normalizedRect: CGRect(x: 0.04, y: (20 + CGFloat(row) * 34) / regionHeight, width: 0.80, height: 24 / regionHeight),
                paragraphIndex: 0,
                weight: 16
            )
        }
        let slots = LiveLayout.coverLineSlots(
            text: "第一行中文译文。第二行中文译文。第三行中文译文。第四行中文译文。第五行中文译文。",
            lineLayouts: lines,
            regionSize: CGSize(width: 900, height: regionHeight),
            measureSingleLineWidth: { CGFloat($0.count) * 18 },
            measureWrappedHeight: { _, _ in 26 }
        )
        #expect(slots.count == 5)
        for (index, slot) in slots.enumerated() {
            let origTop = 20 + CGFloat(index) * 34
            let origBottom = origTop + 24
            #expect(slot.rect.minY <= origTop, "第 \(index + 1) 行遮罩顶边不应下偏露出原日文")
            #expect(slot.rect.maxY >= origBottom, "第 \(index + 1) 行遮罩底边必须包住原日文")
        }
    }

    @Test("distributeCoverText with locked paragraphTexts never leaks text across paragraph boundaries")
    func distributeCoverTextLocksParagraphsStrictly() {
        let lines = [
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.03, y: 0.02, width: 0.10, height: 0.06), paragraphIndex: 0, weight: 3),
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.02, y: 0.16, width: 0.50, height: 0.07), paragraphIndex: 1, weight: 18),
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.02, y: 0.24, width: 0.55, height: 0.07), paragraphIndex: 1, weight: 20),
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.02, y: 0.40, width: 0.40, height: 0.07), paragraphIndex: 2, weight: 12),
        ]
        // 即使第 1 段内部拆出了两句，也只能待在 paragraphIndex == 1 的两行里，绝不抢占第 0 段「环」或第 2 段的位置
        let pieces = LiveLayout.distributeCoverText(
            "［机翻兜底］\n「环」\n\n紧在身后，响起了和平时一样的声音。\n\n真的是和平时一样温柔的声音。\n\n可明明如此，",
            across: lines,
            paragraphTexts: [
                "［机翻兜底］\n「环」",
                "紧在身后，响起了和平时一样的声音。\n\n真的是和平时一样温柔的声音。",
                "可明明如此，",
            ]
        )
        #expect(pieces == [
            "［机翻兜底］ 「环」",
            "紧在身后，响起了和平时一样的声音。",
            "真的是和平时一样温柔的声音。",
            "可明明如此，",
        ])
    }

    @Test("coverLineSlots avoids dark double-overlap seams on touching wrapped rows")
    func coverLineSlotsZeroOverlapOnTouchingRows() {
        let regionHeight: CGFloat = 500
        let lines = [
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.03, y: 10 / regionHeight, width: 0.85, height: 32 / regionHeight), paragraphIndex: 0, weight: 26),
            OCRResult.DialogueLineLayout(normalizedRect: CGRect(x: 0.03, y: 42 / regionHeight, width: 0.70, height: 32 / regionHeight), paragraphIndex: 0, weight: 20),
        ]
        let slots = LiveLayout.coverLineSlots(
            text: "第一行中文译文，这里长度适中。第二行中文译文，同样长度适中。",
            lineLayouts: lines,
            regionSize: CGSize(width: 900, height: regionHeight),
            baseFontSize: 18,
            measureSingleLineWidth: { CGFloat($0.count) * 18 },
            measureWrappedHeight: { _, _ in 24 }
        )
        #expect(slots.count == 2)
        // 紧贴的两行不产生叠暗缝，且每行完整盖住原日文上下边
        #expect(slots[0].rect.maxY <= slots[1].rect.minY + 0.5)
        #expect(slots[0].rect.minY <= 10 && slots[0].rect.maxY >= 42)
        #expect(slots[1].rect.minY <= 42 && slots[1].rect.maxY >= 74)
    }
}
