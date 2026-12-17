import Foundation

/// 실시간 번역에서 글자 인식 결과의 흔들림을 걸러 "새로 확정된 자막"만 내보낸다.
/// 영상 위 자막은 프레임마다 인식이 조금씩 달라질 수 있어, 같은 결과가 연속으로 나올 때만 믿는다.
nonisolated struct LiveTextStabilizer {
    enum Event: Equatable, Sendable {
        case show(String)
        case clear
    }

    private let requiredRepeats: Int
    private var candidateKey: String?
    private var repeats = 0
    /// 마지막으로 내보낸 값의 비교 키 — ""은 지운 상태, nil은 아직 아무것도 내보내지 않음
    private var lastEmittedKey: String?

    init(requiredRepeats: Int = 2) {
        self.requiredRepeats = max(1, requiredRepeats)
    }

    /// `acceptImmediately`: the caller already trusts this frame (Luna: a complete exact
    /// record), so one reading is enough. The same text later is still not re-emitted.
    mutating func ingest(_ recognized: String, preservingLineBreaks: Bool = false,
                         acceptImmediately: Bool = false) -> Event? {
        let text = preservingLineBreaks
            ? recognized.components(separatedBy: "\n").map(Self.normalize).joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            : Self.normalize(recognized)
        let key = preservingLineBreaks ? Self.lunaComparisonKey(text) : text
        if key == candidateKey {
            repeats += 1
        } else {
            candidateKey = key
            repeats = 1
        }
        guard repeats >= (acceptImmediately && !text.isEmpty ? 1 : requiredRepeats),
              key != lastEmittedKey else { return nil }
        if text.isEmpty, lastEmittedKey == nil {
            // 처음부터 빈 화면이면 지울 것이 없다
            lastEmittedKey = ""
            return nil
        }
        lastEmittedKey = key
        return text.isEmpty ? .clear : .show(text)
    }

    /// 앞뒤 공백을 없애고 연속 공백·줄바꿈을 한 칸으로 합친다 (두 줄 자막을 한 문장으로)
    static func normalize(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static let ellipsisRunPattern = try! NSRegularExpression(pattern: "[.・•⋯…‥]{2,}")

    /// Luna 预翻译模式下的稳定性比较键：把行尾翻页光标和 Vision 忽多忽少的省略号点数折算一致，
    /// 避免静止画面因「・・・・・・・・」与「・・・・・・・・・・・・」或「』」与「』*」交替抖动而卡死或反复重翻。
    static func lunaComparisonKey(_ text: String) -> String {
        let cleaned = text.components(separatedBy: "\n")
            .map { OCRResult.strippingTrailingCursor(Self.normalize($0)) }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "" }
        return ellipsisRunPattern.stringByReplacingMatches(
            in: cleaned,
            range: NSRange(cleaned.startIndex..., in: cleaned),
            withTemplate: "…"
        )
    }

    static func isEquivalentForLuna(_ lhs: String, _ rhs: String) -> Bool {
        lunaComparisonKey(lhs) == lunaComparisonKey(rhs)
    }
}
