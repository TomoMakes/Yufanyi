import CoreGraphics
import Foundation

/// 실시간 번역 창들의 배치 계산 — AppKit 없이 테스트한다.
/// 영역 좌표는 화면 로컬·좌상단 원점(오버레이와 같음), 프레임은 AppKit 전역·좌하단 원점.
nonisolated enum LiveLayout {
    static let barGap: CGFloat = 6
    static let barMinWidth: CGFloat = 280
    static let screenMargin: CGFloat = 16
    static let minRegionSize = CGSize(width: 80, height: 24)

    static func toolbarFrame(region: CGRect, size: CGSize, visible: CGRect) -> CGRect {
        let x = min(max(region.maxX - size.width, visible.minX), visible.maxX - size.width)
        let above = region.maxY + 4
        let y = above + size.height <= visible.maxY ? above : max(visible.minY, region.minY - size.height - 4)
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    static func nearBorder(_ point: CGPoint, region: CGRect) -> Bool {
        region.insetBy(dx: -12, dy: -12).contains(point)
            && !region.insetBy(dx: 12, dy: 12).contains(point)
    }

    static func shouldShowOutline(autoHide: Bool, controlsVisible: Bool) -> Bool {
        !autoHide || controlsVisible
    }

    static func globalFrame(of rect: CGRect, screenFrame: CGRect) -> CGRect {
        CGRect(x: screenFrame.minX + rect.minX, y: screenFrame.maxY - rect.maxY,
               width: rect.width, height: rect.height)
    }

    static func subtitleBarWidth(regionWidth: CGFloat, visibleFrame: CGRect) -> CGFloat {
        min(max(regionWidth, barMinWidth), visibleFrame.width - screenMargin * 2)
    }

    /// 盖住原文模式下的宽度：与框选区等宽，只在极端情况下限制在可见区域内。
    static func coverSubtitleWidth(regionWidth: CGFloat, visibleFrame: CGRect) -> CGFloat {
        let maxWidth = max(minRegionSize.width, visibleFrame.width)
        return min(max(regionWidth, minRegionSize.width), maxWidth)
    }

    /// 盖住原文模式下的最大允许高度：至少容下整个框选区，超出时最多延展到屏幕 45% 高度。
    static func coverSubtitleMaxHeight(regionHeight: CGFloat, visibleFrame: CGRect) -> CGFloat {
        let screenCap = max(60, visibleFrame.height)
        let preferredCap = max(60, min(visibleFrame.height * 0.45, visibleFrame.height - 32))
        return min(max(regionHeight, preferredCap), screenCap)
    }

    /// 영역 아래에 두고, 아래 공간이 없으면 툴바 위로 올린다. 가로는 화면 안으로 제한.
    static func subtitleBarFrame(regionFrame: CGRect, barSize: CGSize, toolbarHeight: CGFloat,
                                 visibleFrame: CGRect) -> CGRect {
        let x = min(max(regionFrame.midX - barSize.width / 2, visibleFrame.minX + screenMargin),
                    visibleFrame.maxX - screenMargin - barSize.width)
        let below = regionFrame.minY - barGap - barSize.height
        let y = below >= visibleFrame.minY
            ? below
            : min(regionFrame.maxY + toolbarHeight + barGap, visibleFrame.maxY - barSize.height)
        return CGRect(x: x, y: y, width: barSize.width, height: barSize.height)
    }

    /// 盖住原文模式下，每一行中文译文的独立遮罩条（坐标以区域左上角为原点，单位 pt）。
    nonisolated struct CoverLineSlot: Equatable, Sendable {
        var rect: CGRect
        var text: String
        var horizontalPadding: CGFloat
        var verticalPadding: CGFloat
        var fontSize: CGFloat = 0
    }

    /// 盖住原文模式下的字幕框位置：
    /// 至少铺满整个框选区（不漏原日文）；译文超出框高时优先向下延展（首行与角色名保持对齐），下方空间不足再向上撑开。
    static func coverSubtitleFrame(regionFrame: CGRect, barSize: CGSize, visibleFrame: CGRect) -> CGRect {
        let bounds = visibleFrame.union(regionFrame)
        let width = min(max(barSize.width, regionFrame.width), max(1, bounds.width))
        let height = min(max(barSize.height, regionFrame.height), max(1, bounds.height))
        let x = min(max(regionFrame.minX, bounds.minX), bounds.maxX - width)
        let idealY = regionFrame.maxY - height
        let y = min(max(idealY, bounds.minY), bounds.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// 把译文按原日文行的段落与行长比例自然拆回各行，尽量在中文标点处断开、避免下句开头落单标点。
    /// 若提供了与 OCR 段落一一对应的 `paragraphTexts`，则严格锁死在各自段落内部拆行，绝不跨段落乱跳。
    static func distributeCoverText(
        _ text: String,
        across lines: [OCRResult.DialogueLineLayout],
        paragraphTexts: [String]? = nil
    ) -> [String] {
        guard !lines.isEmpty else { return [] }

        var lineGroups: [[OCRResult.DialogueLineLayout]] = []
        for line in lines {
            if let lastGroup = lineGroups.last, lastGroup.first?.paragraphIndex == line.paragraphIndex {
                lineGroups[lineGroups.count - 1].append(line)
            } else {
                lineGroups.append([line])
            }
        }

        if let paragraphTexts, paragraphTexts.count == lineGroups.count {
            var locked: [String] = []
            locked.reserveCapacity(lines.count)
            for (rawPara, group) in zip(paragraphTexts, lineGroups) {
                let subSegments = rawPara.components(separatedBy: "\n\n")
                    .map { Self.inlineStatusPrefix($0) }
                    .filter { !$0.isEmpty }
                if subSegments.isEmpty {
                    locked.append(contentsOf: Array(repeating: "", count: group.count))
                } else if subSegments.count == group.count {
                    locked.append(contentsOf: subSegments)
                } else {
                    let mergedGroup = subSegments
                        .flatMap { $0.components(separatedBy: .newlines) }
                        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                        .joined(separator: " ")
                    locked.append(contentsOf: splitSingleParagraph(mergedGroup, across: group))
                }
            }
            return locked
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return Array(repeating: "", count: lines.count) }
        if lines.count == 1 { return [Self.inlineStatusPrefix(trimmed)] }

        // 把每一段里的「［机翻兜底］\n译文」或「［预翻译未命中］\n原文」收成同行前缀，避免标签自己白占一整行
        let paragraphs = trimmed.components(separatedBy: "\n\n")
            .map { Self.inlineStatusPrefix($0) }
            .filter { !$0.isEmpty }

        var distributed: [String]
        if paragraphs.count == lineGroups.count {
            distributed = []
            for (paragraph, group) in zip(paragraphs, lineGroups) {
                distributed.append(contentsOf: splitSingleParagraph(paragraph, across: group))
            }
        } else if paragraphs.count == lines.count {
            distributed = paragraphs
        } else {
            let explicitLines = paragraphs
                .flatMap { $0.components(separatedBy: .newlines) }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if explicitLines.count == lines.count {
                distributed = explicitLines
            } else {
                let merged = explicitLines.joined(separator: " ")
                distributed = splitSingleParagraph(merged, across: lines)
            }
        }
        return distributed
    }

    private static func inlineStatusPrefix(_ segment: String) -> String {
        let trimmed = segment.trimmingCharacters(in: .whitespacesAndNewlines)
        let knownPrefixes = [
            "［机翻兜底］\n", "［機翻兜底］\n", "[Fallback]\n",
            "［预翻译未命中］\n", "［預翻譯未命中］\n",
            "［原文前缀］\n", "［原文前綴］\n",
        ]
        for tag in knownPrefixes where trimmed.hasPrefix(tag) {
            let label = String(tag.dropLast())
            let rest = String(trimmed.dropFirst(tag.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            return rest.isEmpty ? label : "\(label) \(rest)"
        }
        return trimmed
    }

    /// 根据各行原日文框的归一化位置，生成逐行贴合的遮罩条几何布局（不会把整块背景涂黑）。
    static func coverLineSlots(
        text: String,
        lineLayouts: [OCRResult.DialogueLineLayout],
        regionSize: CGSize,
        paragraphTexts: [String]? = nil,
        baseFontSize: CGFloat = 18,
        measureSingleLineWidth: (String) -> CGFloat,
        measureWrappedHeight: (String, CGFloat) -> CGFloat
    ) -> [CoverLineSlot] {
        guard !lineLayouts.isEmpty, regionSize.width > 0, regionSize.height > 0 else { return [] }
        let lineTexts = distributeCoverText(text, across: lineLayouts, paragraphTexts: paragraphTexts)
        let validItems: [(origRect: CGRect, text: String)] = zip(lineLayouts, lineTexts).compactMap { layout, lineText in
            let origX = layout.normalizedRect.minX * regionSize.width
            let origY = layout.normalizedRect.minY * regionSize.height
            let origW = layout.normalizedRect.width * regionSize.width
            let origH = layout.normalizedRect.height * regionSize.height
            guard origW > 0, origH > 0 else { return nil }
            return (CGRect(x: origX, y: origY, width: origW, height: origH), lineText)
        }
        var slots: [CoverLineSlot] = []
        slots.reserveCapacity(validItems.count)

        for (index, item) in validItems.enumerated() {
            let origRect = item.origRect
            let origX = origRect.minX
            let origY = origRect.minY
            let origW = origRect.width
            let origH = origRect.height
            let lineText = item.text

            let padX = max(8, min(14, origH * 0.32))
            let basePadY = max(2, min(5, origH * 0.14))
            let prevOrigBottom = index > 0 ? validItems[index - 1].origRect.maxY : nil
            let nextOrigTop = index + 1 < validItems.count ? validItems[index + 1].origRect.minY : nil
            let availTopGap = prevOrigBottom.map { max(0, origY - $0) }
            let availBottomGap = nextOrigTop.map { max(0, $0 - (origY + origH)) }
            let padTop = availTopGap.map { min(basePadY, $0 / 2) } ?? basePadY
            let padBottom = availBottomGap.map { min(basePadY, $0 / 2) } ?? basePadY

            let left = max(0, origX - padX)
            let origRight = min(regionSize.width, origX + origW + padX)
            let minWidth = max(1, origRight - left)
            let maxWidth = max(minWidth, regionSize.width - left)

            let slotWidth: CGFloat
            let slotHeight: CGFloat
            var slotFontSize = baseFontSize
            let tightBelow = availBottomGap.map { $0 < origH * 0.5 } ?? false

            if lineText.isEmpty {
                slotWidth = minWidth
                slotHeight = origH + padTop + padBottom
            } else {
                let rawTextWidth = ceil(measureSingleLineWidth(lineText))
                let singleWidth = rawTextWidth + padX * 2 + 4
                slotWidth = min(max(minWidth, singleWidth), maxWidth)
                let contentWidth = max(1, slotWidth - padX * 2)
                if tightBelow, rawTextWidth > contentWidth, baseFontSize > 12 {
                    let ratio = max(0.72, contentWidth / max(1, rawTextWidth))
                    slotFontSize = max(12, floor(baseFontSize * ratio))
                    if rawTextWidth * (slotFontSize / baseFontSize) <= contentWidth + 2 {
                        slotHeight = max(origH + padTop + padBottom, ceil(slotFontSize * 1.35) + 2)
                    } else {
                        let wrappedHeight = ceil(measureWrappedHeight(lineText, contentWidth))
                        slotHeight = max(origH + padTop + padBottom, wrappedHeight + 4)
                    }
                } else {
                    let wrappedHeight = ceil(measureWrappedHeight(lineText, contentWidth))
                    slotHeight = max(origH + padTop + padBottom, wrappedHeight + 4)
                }
            }

            // 严格贴合原日文行，保证原日文上下边全被盖严，同时避免相邻紧贴行产生重叠暗缝或一路往下顶偏
            var top = origY - padTop
            if slotHeight > origH + padTop + padBottom {
                let extra = slotHeight - (origH + padTop + padBottom)
                top = max(0, top - extra / 2)
            }
            if top + slotHeight < origY + origH + padBottom {
                top = (origY + origH + padBottom) - slotHeight
            }
            top = min(top, origY)
            top = max(0, top)

            if let previous = slots.last, top < previous.rect.maxY {
                let maxSafeTop = max(0, origY)
                top = min(previous.rect.maxY, maxSafeTop)
            }

            slots.append(CoverLineSlot(
                rect: CGRect(x: left, y: top, width: slotWidth, height: slotHeight),
                text: lineText,
                horizontalPadding: padX,
                verticalPadding: 1,
                fontSize: slotFontSize
            ))
        }
        return slots
    }

    private static let sentenceEndPunctuation = Set("。！？!?」』）)…")
    private static let clausePunctuation = Set("，、；：—―")
    private static let noLineStartPunctuation = Set("。！？!?，、；：」』）)…—―.")

    private static func splitSingleParagraph(_ paragraph: String, across lines: [OCRResult.DialogueLineLayout]) -> [String] {
        let count = lines.count
        guard count > 1 else { return [paragraph] }
        let chars = Array(paragraph)
        let total = chars.count
        guard total > 0 else { return Array(repeating: "", count: count) }
        // 很短的译文不强行切碎，放到第一行，其余原日文行保持空底遮盖即可
        if total <= 10 {
            return [paragraph] + Array(repeating: "", count: count - 1)
        }

        let weights = lines.map { max(1, $0.weight) }
        let totalWeight = weights.reduce(0, +)
        var result: [String] = []
        result.reserveCapacity(count)

        var cursor = 0
        var cumulativeWeight = 0
        let windowRadius = max(3, min(10, total / max(2, count * 2)))

        for i in 0..<(count - 1) {
            cumulativeWeight += weights[i]
            guard cursor < total else {
                result.append("")
                continue
            }
            let remaining = total - cursor
            if remaining <= 2 {
                result.append(String(chars[cursor..<total]).trimmingCharacters(in: .whitespaces))
                cursor = total
                continue
            }
            let ideal = Int((Double(total) * Double(cumulativeWeight) / Double(totalWeight)).rounded())
            let clampedIdeal = min(max(cursor + 1, ideal), total - 1)
            let searchStart = max(cursor + 1, clampedIdeal - windowRadius)
            let searchEnd = min(total - 1, clampedIdeal + windowRadius)

            var bestCut: Int?
            var bestDistance = Int.max
            var bestTier = 2  // 0 = 句末标点, 1 = 句内停顿标点

            if searchStart <= searchEnd {
                for cut in searchStart...searchEnd {
                    let prevChar = chars[cut - 1]
                    let tier: Int?
                    if sentenceEndPunctuation.contains(prevChar) {
                        tier = 0
                    } else if clausePunctuation.contains(prevChar) {
                        tier = 1
                    } else {
                        tier = nil
                    }
                    guard let tier else { continue }
                    let distance = abs(cut - clampedIdeal)
                    if tier < bestTier || (tier == bestTier && distance < bestDistance) {
                        bestTier = tier
                        bestDistance = distance
                        bestCut = cut
                    }
                }
            }

            var cut = bestCut ?? clampedIdeal
            // 不把句号、逗号、右引号留在下一行开头
            while cut < total, noLineStartPunctuation.contains(chars[cut]) {
                cut += 1
            }
            let piece = String(chars[cursor..<cut]).trimmingCharacters(in: .whitespaces)
            result.append(piece)
            cursor = cut
            while cursor < total, chars[cursor].isWhitespace {
                cursor += 1
            }
        }

        let tail = cursor < total
            ? String(chars[cursor..<total]).trimmingCharacters(in: .whitespaces)
            : ""
        result.append(tail)
        return result
    }

    /// 툴바 드래그로 이동 — delta는 화면 로컬 방향(아래로 끌면 +y)
    static func moved(_ rect: CGRect, by delta: CGSize, within screenSize: CGSize) -> CGRect {
        var result = rect.offsetBy(dx: delta.width, dy: delta.height)
        result.origin.x = min(max(0, result.origin.x), screenSize.width - result.width)
        result.origin.y = min(max(0, result.origin.y), screenSize.height - result.height)
        return result
    }

    /// 오른쪽 아래 손잡이로 크기 조절 — 최소 크기, 화면 끝까지
    static func resized(_ rect: CGRect, by delta: CGSize, within screenSize: CGSize) -> CGRect {
        var result = rect
        result.size.width = min(max(minRegionSize.width, rect.width + delta.width), screenSize.width - rect.minX)
        result.size.height = min(max(minRegionSize.height, rect.height + delta.height), screenSize.height - rect.minY)
        return result
    }
}
