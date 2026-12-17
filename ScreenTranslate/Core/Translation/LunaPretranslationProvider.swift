import Foundation
import SQLite3

/// Read-only LunaTranslator SQLite reader for ScreenTranslate Live Translate.
/// Layout-aware paragraph matching: exact, dialogue-only exact, conservative fuzzy.
/// It does not call any machine-translation provider.
final class LunaPretranslationProvider: TranslationProvider {
    let name = "Luna 预翻译"
    let requiresAPIKey = false

    struct NameOverride: Codable, Equatable, Identifiable, Sendable {
        var id: String
        var customName: String
        var originalName: String
        var originalTranslationName: String
        var customTranslationName: String

        init(
            id: String = UUID().uuidString,
            customName: String,
            originalName: String = "",
            originalTranslationName: String = "",
            customTranslationName: String = ""
        ) {
            self.id = id
            self.customName = customName
            self.originalName = originalName
            self.originalTranslationName = originalTranslationName
            self.customTranslationName = customTranslationName
        }
    }

    struct NameSuggestion: Equatable, Sendable {
        let originalName: String
        let customName: String
        let originalTranslationName: String
        let customTranslationName: String
        let sampleSource: String
        let sampleTranslation: String
    }

    nonisolated static func suggestionKey(original: String, custom: String) -> String {
        normalized(original) + "\u{2192}" + normalized(custom)
    }

    private let databasePath: String
    private struct Entry {
        let key: String
        let strictKey: String
        let id: Int64
        let strictLength: Int
        let translation: String
    }
    private var rows: [Entry]?
    private var exact: [String: String] = [:]
    private var ambiguousExact = Set<String>()
    private var looseExact: [String: String] = [:]
    private var ambiguousLoose = Set<String>()
    private var looseAmbiguousRows: [String: [(id: Int64, translation: String)]] = [:]
    private var anchors: [String: [Int]] = [:]
    private var repairIndex: [String: [Int]] = [:]
    private var exactPositions: [String: [Int64]] = [:]
    private var loosePositions: [String: [Int64]] = [:]
    /// 2026-11-14: translations of every record sharing a key once trailing punctuation is dropped
    private var stemIndex: [String: Set<String>] = [:]
    /// Row indices by loose-key length (short-line one-edit rule)
    private var lengthBuckets: [Int: [Int]] = [:]
    /// Long multi-page document/newspaper entries (>= 55 letters) with precomputed compact text
    private var longDocRows: [(index: Int, compact: String)] = []
    private let contextEnabled: Bool
    /// Settings, default off: try swapping one look-alike character (see lookAlikeMatch)
    private let lookAlikeEnabled: Bool
    private var lastExactID: Int64?
    private var reliableRun = 0
    private var consecutiveMisses = 0
    private var contextUsed = false
    private let contextWindow: Int64 = 8

    /// Protagonist rename state (protected by `nameLock` because `isCompleteExactHit` runs on
    /// MainActor while `translate` runs on a background Task).
    private let nameLock = NSLock()
    private var storedNameOverrides: [NameOverride] = []
    private var ignoredSuggestions: Set<String> = []
    private var emittedSuggestions: Set<String> = []
    private var renameEvidence: [String: Set<String>] = [:]
    var onNameSuggestion: (@Sendable (NameSuggestion) -> Void)?
    var onAutoLearnedOverride: (@Sendable (NameOverride) -> Void)?

    func resetContext() {
        lastExactID = nil
        reliableRun = 0
        consecutiveMisses = 0
    }

    init(
        path: String,
        contextEnabled: Bool = true,
        lookAlikeEnabled: Bool = false,
        nameOverrides: [NameOverride] = [],
        ignoredNameSuggestions: Set<String> = []
    ) {
        databasePath = path
        self.contextEnabled = contextEnabled
        self.lookAlikeEnabled = lookAlikeEnabled
        self.storedNameOverrides = nameOverrides
        self.ignoredSuggestions = ignoredNameSuggestions
    }

    func updateNameOverrides(_ overrides: [NameOverride]) {
        nameLock.lock()
        storedNameOverrides = overrides
        nameLock.unlock()
    }

    func ignoreNameSuggestion(original: String, custom: String) {
        let key = Self.suggestionKey(original: original, custom: custom)
        nameLock.lock()
        ignoredSuggestions.insert(key)
        emittedSuggestions.insert(key)
        nameLock.unlock()
    }

    private func snapshotNameOverrides() -> [NameOverride] {
        nameLock.lock()
        let copy = storedNameOverrides
        nameLock.unlock()
        return copy
    }

    func translate(text: String, from source: Locale.Language?, to target: Locale.Language) async throws -> String {
        try translate(text: text, lineAlternates: [:])
    }

    /// `lineAlternates`: Vision's lower-ranked readings keyed by a line of `text`
    /// (OCRResult.dialogueAlternates). Synchronous so the per-call state below
    /// cannot interleave with another call.
    /// `isRescue`: a second reading of the same frame (another image treatment). A miss
    /// here must not count towards the consecutive misses that reset the context.
    ///
    /// Returns "" when nothing matched and the text holds no Japanese at all (2026-11-14):
    /// a symbol-only line read as letters (「！？」 → TLI), a status HUD overlay, a desktop.
    /// There is nothing to translate, so it is neither shown nor counted as a miss.
    struct DetailedTranslation: Equatable, Sendable {
        var output: String
        /// 与 OCR 输入段落（按空行 `\n\n` 切分）一一对应的各段译文；整屏直接命中单条整页记录时为 nil。
        var paragraphOutputs: [String]?
    }

    func translate(text: String, lineAlternates: [String: [String]], isRescue: Bool = false) throws -> String {
        try translateDetailed(text: text, lineAlternates: lineAlternates, isRescue: isRescue).output
    }

    func translateDetailed(text: String, lineAlternates: [String: [String]], isRescue: Bool = false) throws -> DetailedTranslation {
        if rows == nil { try loadDatabase() }
        self.lineAlternates = lineAlternates
        defer { self.lineAlternates = [:] }
        contextUsed = false
        // A complete database record wins even when OCR wrapped it or inserted a large gap.
        if let translation = exact[Self.normalized(text)] {
            return DetailedTranslation(output: renderMatch(text, translation), paragraphOutputs: nil)
        }
        let paragraphs = text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\\n[ \\t]*\\n(?:[ \\t]*\\n)*", with: "\u{2029}", options: .regularExpression)
            .components(separatedBy: "\u{2029}")
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let paragraphCompacts: [String] = paragraphs.count > 1
            ? paragraphs.map { Self.suffixCompactKey(Self.looseKey(Self.normalized($0))) }
            : []
        var perParagraph: [String] = []
        perParagraph.reserveCapacity(paragraphs.count)
        for (index, paragraph) in paragraphs.enumerated() {
            let siblings: [String] = paragraphs.count > 1
                ? paragraphCompacts.enumerated().compactMap { offset, compact in
                    offset != index && Self.letterCount(compact) >= 6 ? compact : nil
                }
                : []
            let segments = translateParagraph(paragraph, siblingParagraphCompacts: siblings)
                .filter { !Self.isForeignMiss($0) }
            perParagraph.append(segments.joined(separator: "\n\n"))
        }
        let output = perParagraph.filter { !$0.isEmpty }.joined(separator: "\n\n")
        if output.contains("［预翻译未命中］"), !isRescue {
            consecutiveMisses += 1
            if consecutiveMisses >= 2 { resetContext() }
            observeUnmatchedSegments(in: output)
        }
        return DetailedTranslation(
            output: output,
            paragraphOutputs: paragraphs.count > 1 ? perParagraph : nil
        )
    }

    private static let missPrefix = "［预翻译未命中］\n"

    nonisolated static func hasJapanese(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3041...0x3096, 0x30A1...0x30FA, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0x3005: return true
            default: return false
            }
        }
    }

    /// An unmatched segment without a single kana or kanji.
    private static func isForeignMiss(_ segment: String) -> Bool {
        segment.hasPrefix(missPrefix) && !hasJapanese(String(segment.dropFirst(missPrefix.count)))
    }

    /// Live shortcut (2026-11-06): on AUTO a short line can leave the screen before two
    /// identical frames (~0.6 s apart) confirm it, so it is never shown. A frame whose whole
    /// text is one complete deterministic record - ends with a closing quote or sentence-final
    /// mark (or a closing quote whose opening quote was dropped by OCR), and matches an
    /// unambiguous database record without fuzzy/context guesswork - may be shown at once.
    /// A half-typed turn lacks its closing mark or has an unclosed opening quote and keeps
    /// waiting. Never loads the database (the first translation does), so it cannot block a frame.
    func isCompleteExactHit(_ text: String, lineAlternates: [String: [String]] = [:]) -> Bool {
        if isCompleteExactHitCore(text, lineAlternates: lineAlternates) { return true }
        guard let rewritten = rewriteWithResolvedOverrides(text) else { return false }
        return isCompleteExactHitCore(rewritten.text, lineAlternates: [:])
    }

    private func isCompleteExactHitCore(_ text: String, lineAlternates: [String: [String]]) -> Bool {
        guard rows != nil else { return false }
        let key = Self.normalized(text)
        guard let last = key.last, "」』）)。！？!?…".contains(last),
              key.unicodeScalars.contains(where: { CharacterSet.letters.contains($0) }) else { return false }
        if queryVariants(text).contains(where: { ambiguousExact.contains($0) }) { return false }
        if Self.balanced(key) {
            if exactMatch(text) != nil
                || longVowelMatch(text) != nil
                || emDashFoldedMatch(text) != nil
                || ellipsisSokuonMatch(text) != nil
                || smallKanaMatch(text) != nil
                || leadingSymbolMatch(text) != nil
                || leadingDashMatch(text) != nil
                || dashDroppedMatch(text) != nil
                || droppedStraightQuoteMatch(text) != nil
                || quotedPhraseMatch(text) != nil
                || angleBracketMatch(text) != nil
                || (last != "…" && tailMatch(text) != nil)
                || translateSeparatedPrefix(text) != nil {
                return true
            }
            if !lineAlternates.isEmpty {
                self.lineAlternates = lineAlternates
                defer { self.lineAlternates = [:] }
                if alternateMatch(text) != nil { return true }
            }
            return false
        }
        guard "」』）".contains(last), !Self.hasUnclosedOpening(key) else { return false }
        return leadingSymbolMatch(text) != nil || edgeQuoteMatch(text) != nil || angleBracketMatch(text) != nil
    }

    private func exactMatch(_ text: String, allowContext: Bool = false) -> String? {
        for query in queryVariants(text) {
            if ambiguousExact.contains(query) { return nil }
            if let translation = exact[query], !translation.isEmpty { return translation }
        }
        // Relaxed punctuation must not turn a truncated/open turn into a complete record.
        var closings: [Character] = []
        for c in text {
            if let close = [Character("「"): Character("」"), "『": "』", "（": "）", "(": ")"][c] { closings.append(close) }
            else if closings.last == c { closings.removeLast() }
        }
        guard closings.isEmpty else { return nil }
        for query in queryVariants(text).map(Self.looseKey) {
            if ambiguousLoose.contains(query) {
                if allowContext, let candidates = looseAmbiguousRows[query], let hit = contextResolve(candidates) {
                    return hit
                }
                continue
            }
            if let translation = looseExact[query] { return translation }
        }
        return nil
    }

    private func translateParagraph(_ text: String, siblingParagraphCompacts: [String] = []) -> [String] {
        if let translation = lookup(text) { return [renderMatch(text, translation)] }
        if let translation = lookupWithNameOverrides(text) { return [renderMatch(text, translation)] }
        if let separated = translateSeparatedPrefix(text) { return separated }
        let units = Self.dialogueUnits(text)
        if units.count > 1 {
            let resolved = resolveUnits(units)
            let anyMatched = resolved.contains { !$0.hasPrefix(Self.missPrefix) }
            if anyMatched { return resolved }
            if let docHit = longDocumentFallback(text, excludingSiblings: siblingParagraphCompacts) {
                return [renderMatch(text, docHit)]
            }
            return resolved
        }

        let single = matchOrOriginal(text, allowLongDocument: true, excludingSiblings: siblingParagraphCompacts)
        if single.hasPrefix(Self.missPrefix) {
            // NVL 跨段长对白（引号跨多行未闭合）万一没插空行时，按句末行再拆一次；仅当至少有一段命中才采用
            let openUnits = Self.openQuoteSentenceUnits(text)
            if openUnits.count > 1 {
                let resolved = resolveUnits(openUnits)
                if resolved.contains(where: { !$0.hasPrefix(Self.missPrefix) }) {
                    return resolved
                }
            }
        }
        return [single]
    }

    private func resolveUnits(_ units: [String]) -> [String] {
        // Resolve spans, not individual OCR lines. Longest exact records are preferred;
        // unmatched spans are retained and cannot cancel translations of other spans.
        var output: [String] = []
        var pending: [String] = []
        func flush() {
            guard !pending.isEmpty else { return }
            output.append(matchOrOriginal(pending.joined(separator: "\n"), allowLongDocument: false))
            pending.removeAll()
        }
        var start = 0
        while start < units.count {
            var matchedEnd: Int?
            for end in stride(from: units.count, through: start + 1, by: -1) {
                if let translation = exactMatch(units[start..<end].joined(separator: "\n")) {
                    flush()
                    output.append(renderMatch(units[start..<end].joined(separator: "\n"), translation))
                    matchedEnd = end
                    break
                }
            }
            if let end = matchedEnd {
                start = end
            } else {
                pending.append(units[start])
                // Only a closed quotation turn is an unconditional textual boundary.
                // Unquoted sentence endings alone may belong to one multi-sentence record.
                if Self.isClosedTurn(units[start]) { flush() }
                start += 1
            }
        }
        flush()
        return output
    }

    private func longDocumentFallback(_ text: String, excludingSiblings siblings: [String]) -> String? {
        if let hit = longSuffixMatch(text, excludingSiblings: siblings) { return hit }
        return longDocumentPageMatch(text, excludingSiblings: siblings)
    }

    /// A separate short first line can be a speaker or narrative, even when the
    /// following record has no quotation marks. Translate only a complete, exact
    /// suffix and keep the first line visible; never guess that it is a name.
    private func translateSeparatedPrefix(_ text: String) -> [String]? {
        guard !ambiguousExact.contains(Self.normalized(text)),
              let newline = text.firstIndex(of: "\n") else { return nil }
        let prefix = String(text[..<newline]).precomposedStringWithCompatibilityMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let hiraganaRuby = prefix.count <= 8
            && prefix.range(of: "^[\\p{Hiragana}ー]+$", options: .regularExpression) != nil
        let nonHiraganaName = prefix.count <= 10
            && prefix.range(of: "^[\\p{Han}\\p{Katakana}A-Za-z0-9ー・]+$", options: .regularExpression) != nil
        guard !prefix.isEmpty,
              hiraganaRuby || nonHiraganaName
                || (prefix.count <= 4 && prefix.range(of: "^[\\p{L}\\p{N}ー・]+$", options: .regularExpression) != nil)
        else { return nil }
        let body = String(text[text.index(after: newline)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        let bodyKey = Self.normalized(body)
        let bodyLetters = bodyKey.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
        guard bodyLetters >= 8, !ambiguousExact.contains(bodyKey) else { return nil }
        let translation: String?
        if let hit = exact[bodyKey] {
            translation = hit
        } else if !hiraganaRuby, let last = bodyKey.last, "」』）)".contains(last) {
            translation = exactMatch(body) ?? leadingSymbolMatch(body) ?? dashDroppedMatch(body) ?? edgeQuoteMatch(body)
        } else {
            translation = nil
        }
        guard let translation else { return nil }

        let prefixKey = Self.normalized(prefix)
        let leading: String
        if ambiguousExact.contains(prefixKey) {
            leading = "［预翻译未命中］\n" + prefix
        } else if let known = exact[prefixKey] {
            leading = renderMatch(prefix, known)
        } else {
            leading = "［原文前缀］\n" + prefix
        }
        return [leading, renderMatch(body, translation)]
    }

    private func matchOrOriginal(_ text: String, allowLongDocument: Bool = true,
                                 excludingSiblings siblings: [String] = []) -> String {
        if queryVariants(text).contains(where: { ambiguousExact.contains($0) }) {
            return "［预翻译未命中］\n" + text
        }
        if let translation = lookup(text) { return renderMatch(text, translation) }
        if let translation = lookupWithNameOverrides(text) { return renderMatch(text, translation) }
        if let (reading, translation) = alternateMatch(text) { return renderMatch(reading, translation) }
        if let translation = splitMatch(text) { return translation }
        if allowLongDocument, let translation = longDocumentFallback(text, excludingSiblings: siblings) {
            return renderMatch(text, translation)
        }
        return "［预翻译未命中］\n" + text
    }

    private var lineAlternates: [String: [String]] = [:]

    // Real screenshot 2026-11-06: Vision's language correction dropped the rare kanji
    // in 薔子 (やっぱり子さん) although its second candidate was right; 314 records of the
    // 天秤 database contain 薔. After a miss only, swap one OCR line for one of Vision's
    // own lower-ranked readings and accept an exact (strict/loose) record. Guards:
    // the reading restores or replaces characters (never shorter, at most 2 edits),
    // the line stands as a whole line, the turn has 8+ letters, an ambiguous record
    // blocks, and all accepted readings must agree on one translation. No fuzzy layer.
    private func alternateMatch(_ text: String) -> (String, String)? {
        guard !lineAlternates.isEmpty,
              Self.normalized(text).unicodeScalars.filter({ CharacterSet.letters.contains($0) }).count >= 5
        else { return nil }
        var hits: [String: String] = [:]
        for (line, readings) in lineAlternates {
            guard let range = Self.wholeLineRange(of: line, in: text) else { continue }
            let primary = Self.normalized(line)
            guard !primary.isEmpty else { continue }
            for reading in readings {
                let key = Self.normalized(reading)
                guard key != primary, key.count >= primary.count,
                      Self.editDistanceWithin(primary, key, limit: 2) != nil else { continue }
                let candidate = text.replacingCharacters(in: range, with: reading)
                if queryVariants(candidate).contains(where: { ambiguousExact.contains($0) }) { return nil }
                if let translation = exactMatch(candidate) ?? emDashFoldedMatch(candidate) { hits[translation] = candidate }
            }
        }
        guard hits.count == 1, let hit = hits.first else { return nil }
        return (hit.value, hit.key)
    }

    /// The only occurrence of `line` in `text`, bounded by line breaks, spaces or the ends.
    private static func wholeLineRange(of line: String, in text: String) -> Range<String.Index>? {
        guard !line.isEmpty else { return nil }
        var found: Range<String.Index>?
        var searchStart = text.startIndex
        while let range = text.range(of: line, range: searchStart..<text.endIndex) {
            let before = range.lowerBound == text.startIndex ? nil : text[text.index(before: range.lowerBound)]
            let after = range.upperBound == text.endIndex ? nil : text[range.upperBound]
            if (before == nil || before!.isWhitespace) && (after == nil || after!.isWhitespace) {
                guard found == nil else { return nil }
                found = range
            }
            searchStart = text.index(after: range.lowerBound)
        }
        return found
    }

    /// Layout already supplies blank lines. Single line breaks are merely possible
    /// boundaries, and breaks inside an open quotation always remain part of one unit.
    private static func dialogueUnits(_ text: String) -> [String] {
        // Split only complete turns from the start of a line. Embedded phrases
        // followed by narrative text are never promoted to independent turns.
        let pattern = "^([\\p{Han}\\p{Katakana}A-Za-z・]{0,12}[「『(（].*?[」』)）])[ \\t　]*(?=[\\p{Han}\\p{Katakana}A-Za-z・]{0,12}[「『(（])"
        var preparedLines: [String] = []
        for line in text.components(separatedBy: "\n") {
            var rest = line
            while let range = rest.range(of: pattern, options: .regularExpression) {
                preparedLines.append(String(rest[range]))
                rest = String(rest[range.upperBound...])
            }
            preparedLines.append(rest)
        }
        let prepared = preparedLines.joined(separator: "\n")
        var units: [String] = []
        var current: [String] = []
        var stack: [Character] = []
        for line in prepared.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            current.append(trimmed)
            for character in trimmed {
                if character == "「" { stack.append("」") }
                else if character == "『" { stack.append("』") }
                else if character == "（" { stack.append("）") }
                else if character == "(" { stack.append(")") }
                else if stack.last == character { stack.removeLast() }
            }
            // Keep incomplete unquoted sentences with the following wrapped line too.
            if stack.isEmpty, let last = trimmed.last, "。！？.!?」』)）".contains(last) {
                units.append(current.joined(separator: "\n"))
                current.removeAll()
            }
        }
        if !current.isEmpty { units.append(current.joined(separator: "\n")) }
        return units
    }

    /// 跨多段共用一对引号时，忽略外层未闭合引号，按「行尾句末标点」把视觉行切成独立句段（仅作为整段未命中时的兜底）。
    private static func openQuoteSentenceUnits(_ text: String) -> [String] {
        var units: [String] = []
        var current: [String] = []
        for line in text.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            current.append(trimmed)
            if let last = trimmed.last, "。！？.!?」』)）".contains(last) {
                units.append(current.joined(separator: "\n"))
                current.removeAll()
            }
        }
        if !current.isEmpty { units.append(current.joined(separator: "\n")) }
        return units
    }

    private static func isClosedTurn(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed.contains("「") && trimmed.last == "」")
            || (trimmed.contains("『") && trimmed.last == "』")
            || (trimmed.contains("（") && trimmed.last == "）")
            || (trimmed.contains("(") && trimmed.last == ")")
    }

    // Real screenshots 2026-11-09: long turns misread by two characters (貴方のことは →
    // 貴方の5点は; 空木 → 塾米 under ruby) stayed unmatched, because score >= 0.97 allows
    // a second error only from 67 characters. Extra rule, tried only after the original
    // one fails: both texts 34+ characters and of equal length (misread characters only -
    // an extra short line such as a name or menu word must not be swallowed), the best
    // record within 2 edits, and no record with a different translation within
    // `twoEditRivalLimit` edits.
    static let twoEditMinimumLength = 34
    static let twoEditRivalLimit = 4

    private func fuzzyMatch(_ text: String) -> String? {
        guard let rows, !Self.hasUnclosedOpening(text) else { return nil }
        var scores: [String: Double] = [:]
        // Per translation: the smallest distance and whether that record is long enough.
        var nearest: [String: (distance: Int, long: Bool)] = [:]
        for strictQuery in queryVariants(text) where strictQuery.count >= 28 {
            let query = Self.looseKey(strictQuery)
            let queryLength = strictQuery.count
            for (index, votes) in candidateRows(for: query) where votes >= 2 {
                let key = rows[index].key
                let maxLength = max(rows[index].strictLength, queryLength)
                guard Double(min(rows[index].strictLength, queryLength)) / Double(maxLength) >= 0.90 else { continue }
                // Score near misses as well, so a just-below-threshold rival still blocks
                // an ambiguous result. No unbounded substring/containment acceptance.
                let limit = max(1, Int(Double(maxLength) * 0.10))
                let searchLimit = query.count >= Self.twoEditMinimumLength ? max(limit, Self.twoEditRivalLimit) : limit
                let rawDistance = Self.editDistanceWithin(query, key, limit: searchLimit)
                let foldedDistance: Int? = {
                    guard (rawDistance ?? Int.max) > 1, query.contains("…"), key.contains("…") else { return nil }
                    let fq = Self.ellipsisSokuonKey(query), fk = Self.ellipsisSokuonKey(key)
                    guard fq != query || fk != key else { return nil }
                    return Self.editDistanceWithin(fq, fk, limit: searchLimit)
                }()
                let useFolded = foldedDistance != nil && (rawDistance == nil || foldedDistance! < rawDistance!)
                guard let distance = useFolded ? foldedDistance : rawDistance else { continue }
                let translation = rows[index].translation
                let long = query.count >= Self.twoEditMinimumLength
                    && (useFolded ? Self.ellipsisSokuonKey(key).count == Self.ellipsisSokuonKey(query).count
                        : rows[index].key.count == query.count)
                if let old = nearest[translation], old.distance <= distance {} else {
                    nearest[translation] = (distance, long)
                }
                guard distance <= limit else { continue }
                let score = 1.0 - Double(distance) / Double(maxLength)
                scores[translation] = max(scores[translation] ?? 0, score)
            }
        }
        let ranked = scores.sorted { $0.value > $1.value }
        if let best = ranked.first, best.value >= 0.97,
           best.value - (ranked.dropFirst().first?.value ?? 0) >= 0.02 {
            return best.key
        }
        let byDistance = nearest.sorted { $0.value.distance < $1.value.distance }
        guard let best = byDistance.first, best.value.long, best.value.distance <= 2,
              byDistance.dropFirst().allSatisfy({ $0.value.distance > Self.twoEditRivalLimit })
        else { return nil }
        return best.key
    }

    private func lookup(_ text: String, repairingQuotes: Bool = true) -> String? {
        if queryVariants(text).contains(where: { ambiguousExact.contains($0) }) { return nil }
        if let hit = exactMatch(text, allowContext: true) { return hit }
        if let hit = longVowelMatch(text) { return hit }
        if let hit = emDashFoldedMatch(text) { return hit }
        if let hit = ellipsisSokuonMatch(text) { return hit }
        if let hit = smallKanaMatch(text) { return hit }
        if let hit = leadingSymbolMatch(text) { return hit }
        if let hit = leadingDashMatch(text) { return hit }
        if let hit = dashDroppedMatch(text) { return hit }
        if let hit = droppedStraightQuoteMatch(text) { return hit }
        if let hit = quotedPhraseMatch(text) { return hit }
        if let hit = angleBracketMatch(text) { return hit }
        if let hit = tailMatch(text) { return hit }
        if let hit = lookAlikeMatch(text) { return hit }
        if let hit = statusOverlayPrefixMatch(text) { return hit }
        // A missing final quote is not permission to match an unrelated unquoted record.
        // Only restore one closing delimiter when the entire long body is an exact record.
        if !Self.balanced(text) {
            for query in queryVariants(text) where query.count >= 28 {
                if let first = query.first, let close = Self.quotePairs[first],
                   Self.balanced(query + String(close)), let hit = exact[query + String(close)] { return hit }
            }
            if let hit = edgeQuoteMatch(text) { return hit }
            if repairingQuotes {
                let repaired = Set(Self.quoteRepairs(text).compactMap { lookup($0, repairingQuotes: false) })
                if let hit = Self.single(repaired) { return hit }
            }
            if let hit = droppedShortTailMatch(text) { return hit }
            if !Self.hasUnclosedOpening(text), let hit = fuzzyMatch(text) { return hit }
            for query in queryVariants(text) where query.count >= 28 {
                if let first = query.first, let close = Self.quotePairs[first],
                   let last = query.last, "。！？!?".contains(last),
                   Self.balanced(query + String(close)),
                   let hit = fuzzyMatch(query + String(close)) { return hit }
            }
            return nil
        }
        let repaired = repairMatch(text)
        if repaired.blocked { return nil }
        if let hit = repaired.translation { return hit }
        if let hit = fuzzyMatch(text) { return hit }
        if let hit = oneEditMatch(text) { return hit }
        return droppedShortTailMatch(text)
    }

    // MARK: - 2026-11-14 rules (Money Parasite / DistortedCode / 闇色の魔珠 feedback)

    private static func letterCount(_ text: String) -> Int {
        text.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
    }

    private static let runFoldPattern = try! NSRegularExpression(pattern: "[…‥.。・·⋯]+|[—―─–-]+|\\s+")

    /// Translations that differ only in how long an ellipsis or dash run is
    /// (「……诶？」 / 「…………诶？」) are the same line for matching purposes.
    private static func foldedTranslation(_ translation: String) -> String {
        runFoldPattern.stringByReplacingMatches(in: translation, range: NSRange(translation.startIndex..., in: translation),
                                                withTemplate: "…")
    }

    /// The one translation all candidates agree on (run lengths aside), else nil.
    private static func single(_ translations: Set<String>) -> String? {
        guard let first = translations.min() else { return nil }
        return Set(translations.map(foldedTranslation)).count == 1 ? first : nil
    }

    // Trailing punctuation is where the thin outlined font of Money Parasite fails most:
    // the closing quote is lost (「相手の気持ちを、汲み取る…… for …？」), dots turn into
    // 「！」 (（そう、だったんだ……） read as …!!）), a final ――。 becomes ー. Records are
    // indexed by their loose key minus the trailing punctuation run; a query treated the
    // same way must have 4+ letters and every record sharing the stem must agree on one
    // translation, so 「え……」/「え？」/「え！」 stay unmatched.
    // The run is everything after the last letter or digit, plus a final ー/一 (a dash
    // remnant): it also covers a click-wait icon read as a symbol (本当にそんな事が？*).
    private static func stemKey(_ loose: String) -> String {
        var end = loose.endIndex
        while end > loose.startIndex {
            let character = loose[loose.index(before: end)]
            let wordLike = character.unicodeScalars.contains {
                CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0)
            }
            guard !wordLike || character == "ー" || character == "一" else { break }
            end = loose.index(before: end)
        }
        return String(loose[..<end])
    }

    private func tailMatch(_ text: String) -> String? {
        for query in queryVariants(text) {
            // Vision often reads a hollow period `。` after a dash (`すると───。`) as `o` (`すると一 o`).
            var adjusted = query
            if let last = adjusted.last, last == "o" || last == "°",
               adjusted.count >= 2,
               "―─—–ー一-".contains(adjusted[adjusted.index(adjusted.endIndex, offsetBy: -2)]) {
                adjusted.removeLast()
                adjusted.append("。")
            }
            let loose = Self.looseKey(adjusted)
            let stem = Self.stemKey(loose)
            let letters = Self.letterCount(stem)
            let tail = loose.dropFirst(stem.count)
            let shortDashNarration = letters == 3
                && !stem.contains(where: { "「」『』()（）".contains($0) })
                && tail.contains(where: { "―─—–ー一-".contains($0) })
                && !tail.contains(where: { "!?！？".contains($0) })
            guard letters >= 4 || shortDashNarration,
                  let translations = stemIndex[stem] else { continue }
            return Self.single(translations)
        }
        return nil
    }

    // The opening 「 of that font is read as I / 1 / T or dropped (「嫌ですが？」 → 1嫌ですが？」,
    // 「！」 → I！」), a closing 」 as 1 / I. Restore the missing delimiter and accept an
    // exact (strict/loose) record only. A bare prepend needs 4+ letters so the tail of a
    // wrapped turn (ね」) is not promoted to a record of its own.
    private static let quoteLookAlikes = Set("IlT1|[]iJ")
    private static let openers: [Character: Character] = ["」": "「", "』": "『", ")": "(", "）": "（"]

    private func edgeQuoteMatch(_ text: String) -> String? {
        let key = Self.normalized(text)
        let chars = Array(key)
        guard chars.count >= 2, !Self.balanced(key) else { return nil }
        var candidates: [String] = []
        if let open = Self.openers[chars[chars.count - 1]], !Self.hasUnclosedOpening(key) {
            if Self.letterCount(key) >= 4 { candidates.append(String(open) + key) }
            if Self.quoteLookAlikes.contains(chars[0]) { candidates.append(String(open) + String(chars.dropFirst())) }
        }
        if let close = Self.quotePairs[chars[0]], Self.quoteLookAlikes.contains(chars[chars.count - 1]) {
            candidates.append(String(chars.dropLast()) + String(close))
        }
        var translations = Set<String>()
        for candidate in candidates where Self.balanced(candidate) {
            if ambiguousExact.contains(candidate) { return nil }
            if let translation = exact[candidate] { translations.insert(translation); continue }
            let loose = Self.looseKey(candidate)
            if ambiguousLoose.contains(loose) { return nil }
            if let translation = looseExact[loose] { translations.insert(translation) }
        }
        if let hit = Self.single(translations) { return hit }
        // Vision sometimes drops the entire opening `「……───` on a low-contrast background,
        // leaving `body」` (6+ letters) with no plain `「body」` in the database.
        if let open = Self.openers[chars[chars.count - 1]], open == "「" || open == "『",
           !Self.hasUnclosedOpening(key), Self.letterCount(key) >= 6 {
            let plain = String(open) + key
            let loosePlain = Self.looseKey(plain)
            if !ambiguousExact.contains(plain), !ambiguousLoose.contains(loosePlain),
               exact[plain] == nil, looseExact[loosePlain] == nil,
               let candidates = leadingSymbolIndex[Self.looseKey(key)],
               let hit = Self.single(candidates) {
                return hit
            }
        }
        return nil
    }

    /// 『スリーカード」 / 「『かがみ』 read as 「「かがみ』: make the quote types pair up, once
    /// by trusting the openers and once by trusting the closers. The caller runs the
    /// normal lookup on each and requires them to agree.
    private static func quoteRepairs(_ text: String) -> [String] {
        let closers = Set(quotePairs.values)
        var forward = Array(text), stack: [Character] = [], changed = false
        for index in forward.indices {
            let c = forward[index]
            if let close = quotePairs[c] { stack.append(close) }
            else if closers.contains(c), let expected = stack.popLast(), expected != c {
                forward[index] = expected
                changed = true
            }
        }
        var results: [String] = []
        if changed, balanced(String(forward)) { results.append(String(forward)) }
        var backward = Array(text)
        stack = []
        changed = false
        for index in backward.indices.reversed() {
            let c = backward[index]
            if let open = openers[c] { stack.append(open) }
            else if quotePairs[c] != nil, let expected = stack.popLast(), expected != c {
                backward[index] = expected
                changed = true
            }
        }
        if changed, balanced(String(backward)), !results.contains(String(backward)) { results.append(String(backward)) }
        return results
    }

    // One line on screen can be two or three consecutive records (Money Parasite 1371/1372:
    // ……でも、彼も理解しているだろう。 + 私のあの態度を見れば。; 1727/1728 split inside a
    // quote: 「え…… + えっ、もうこんな時間なのっ！？」). After everything else fails, cut the
    // text into pieces that are each an exact (strict/loose) record and sit next to each
    // other in the database, in order. Every valid cut must give the same result.
    private func piece(_ key: String) -> (translation: String, ids: [Int64])? {
        if ambiguousExact.contains(key) { return nil }
        if let translation = exact[key], let ids = exactPositions[key] { return (translation, ids) }
        let loose = Self.looseKey(key)
        if ambiguousLoose.contains(loose) { return nil }
        if let translation = looseExact[loose], let ids = loosePositions[loose] { return (translation, ids) }
        if loose.contains("一") || loose.contains("ー") || loose.contains("=") {
            let folded = Self.emDashFoldedKey(loose)
            if folded != loose, !ambiguousExact.contains(folded), !ambiguousLoose.contains(folded),
               var translations = emDashFoldedIndex[folded], let ids = emDashFoldedPositions[folded] {
                if let plain = exact[folded] { translations.insert(plain) }
                if let plain = looseExact[folded] { translations.insert(plain) }
                if let hit = Self.single(translations) { return (hit, ids) }
            }
        }
        if !angleBracketIndex.isEmpty, key.contains(where: { "〈〉《》≪≫<>＜＞く）)".contains($0) }) {
            let (translations, ids) = resolveAngleBracketPiece(loose)
            if let hit = Self.single(translations), !ids.isEmpty { return (hit, ids) }
        }
        return nil
    }

    private static func follows(_ first: [Int64], _ second: [Int64]) -> Bool {
        let next = Set(second)
        return first.contains { next.contains($0 + 1) }
    }

    private func splitMatch(_ text: String) -> String? {
        for query in queryVariants(text) {
            let chars = Array(query)
            guard chars.count >= 6, chars.count <= 240, Self.letterCount(query) >= 8 else { continue }
            var results = Set<String>()
            for cut in 2...(chars.count - 2) {
                guard let left = piece(String(chars[..<cut])) else { continue }
                let rest = Array(chars[cut...])
                if let right = piece(String(rest)), Self.follows(left.ids, right.ids) {
                    results.insert(left.translation + right.translation)
                    continue
                }
                guard rest.count >= 4 else { continue }
                for second in 2...(rest.count - 2) {
                    guard let middle = piece(String(rest[..<second])), Self.follows(left.ids, middle.ids),
                          let right = piece(String(rest[second...])), Self.follows(middle.ids, right.ids) else { continue }
                    results.insert(left.translation + middle.translation + right.translation)
                }
            }
            if results.count == 1 { return results.first }
            if results.count > 1 { return nil }
        }
        return nil
    }

    // Opt-in with the look-alike setting (default off): a line of 10+ characters with one
    // character misread, dropped or added (元気 → 完気, 十萌 → 十前, 親近感 → 親感) is too
    // short for the fuzzy layer. Accept the only record within one edit when no record
    // with another translation lies within two.
    static let oneEditMinimumLength = 10

    private func oneEditMatch(_ text: String) -> String? {
        guard lookAlikeEnabled, let rows, Self.balanced(text) else { return nil }
        for strictQuery in queryVariants(text) {
            let query = Self.looseKey(strictQuery)
            let count = query.count
            guard count >= Self.oneEditMinimumLength, Self.letterCount(query) >= 8 else { continue }
            var nearest: [String: (distance: Int, translation: String)] = [:]
            for length in (count - 2)...(count + 2) {
                for index in lengthBuckets[length] ?? [] {
                    guard let distance = Self.editDistanceWithin(query, rows[index].key, limit: 2) else { continue }
                    let folded = Self.foldedTranslation(rows[index].translation)
                    if let old = nearest[folded], old.distance <= distance { continue }
                    nearest[folded] = (distance, rows[index].translation)
                }
            }
            guard nearest.count == 1, let only = nearest.first?.value, only.distance <= 1 else { continue }
            return only.translation
        }
        return nil
    }

    private static let quotePairs: [Character: Character] = ["「": "」", "『": "』", "（": "）", "(": ")"]

    // Real screenshots 2026-11-06 (0036): Vision reads a word-final long vowel after
    // kanji as the kanji 一 (鷺澤ー！ → 鷺澤一！). Only retry the exact layer, and only
    // when every retried form agrees on one translation.
    private static let finalVowelPattern = try! NSRegularExpression(
        pattern: "(?<=[\\p{Han}\\p{Hiragana}\\p{Katakana}])一(?=[!?」』….、。]|$)")

    private func longVowelMatch(_ text: String) -> String? {
        let key = Self.normalized(text)
        let range = NSRange(key.startIndex..., in: key)
        guard Self.finalVowelPattern.firstMatch(in: key, range: range) != nil else { return nil }
        let variant = Self.finalVowelPattern.stringByReplacingMatches(in: key, range: range, withTemplate: "ー")
        guard variant != key else { return nil }
        return exactMatch(variant)
    }

    // Real screenshots 2026-11-06 (0022, 0028) & 2026-11-18 (色ドリ撫子 16167 / 17583):
    // an opening 「……─── is split off and misread (「……」」「．」」, …・・・」断る」,
    // ・…・・・・・」ーでも」) or lost. Records that start with a quote plus an
    // ellipsis/dash run are indexed by the remaining body, closing quote included.
    private static let leadingRunCharacters = Set(".・•⋯…‥―─—–-")
    private var leadingSymbolIndex: [String: Set<String>] = [:]
    /// Subset of `leadingSymbolIndex` whose leading run contains a dash (`「……───でも」`),
    /// so a query with a dash remnant (`・…・・・・・」ーでも」`) prefers it over `「……でも」`.
    private var leadingDashSymbolIndex: [String: Set<String>] = [:]

    private static func leadingSymbolBody(ofRecord key: String) -> (body: String, hasDash: Bool)? {
        let chars = Array(key)
        guard chars.count > 2, chars[0] == "「" || chars[0] == "『" else { return nil }
        var end = 1
        var hasDash = false
        while end < chars.count && leadingRunCharacters.contains(chars[end]) {
            if "―─—–-".contains(chars[end]) { hasDash = true }
            end += 1
        }
        guard end > 1 else { return nil }
        return (looseKey(String(chars[end...])), hasDash)
    }

    private func leadingSymbolMatch(_ text: String) -> String? {
        for candidate in queryVariants(text) where candidate.last == "」" || candidate.last == "』" {
            if let hit = matchLeadingSymbol(candidate, treatKanjiOneAsDash: false) { return hit }
            if let hit = matchLeadingSymbol(candidate, treatKanjiOneAsDash: true) { return hit }
        }
        return nil
    }

    private func matchLeadingSymbol(_ key: String, treatKanjiOneAsDash: Bool) -> String? {
        guard let firstLetter = key.firstIndex(where: {
            $0 != "ー" && !(treatKanjiOneAsDash && $0 == "一")
                && $0.unicodeScalars.contains { CharacterSet.letters.contains($0) }
        }), firstLetter > key.startIndex else { return nil }
        let prefix = key[..<firstLetter]
        let runCount = prefix.filter { Self.leadingRunCharacters.contains($0) }.count
        // Only treat kanji `一` (misread from `—`/`─`) as a dash when preceded by 2+ run symbols.
        if treatKanjiOneAsDash && (!prefix.contains("一") || runCount < 2) { return nil }
        // Vision sometimes reads the opening 「 before ……─── as a vertical stroke (！/!/I/1).
        let prefixRest: Substring = if runCount >= 3, let first = prefix.first,
            Self.quoteLookAlikes.contains(first) || "！!".contains(first) {
            prefix.dropFirst()
        } else {
            prefix
        }
        guard runCount >= 1,
              prefixRest.allSatisfy({
                  Self.leadingRunCharacters.contains($0)
                      || "「」『』。、".contains($0)
                      || (runCount >= 2 && ($0 == "ー" || (treatKanjiOneAsDash && $0 == "一")))
              }) else { return nil }
        let body = String(key[firstLetter...])
        let strongRun = runCount >= 3 || (treatKanjiOneAsDash && runCount >= 2)
        let hasDash = prefix.contains(where: { "―─—–-ー".contains($0) || (treatKanjiOneAsDash && $0 == "一") })
        guard let close = body.last, close == "」" || close == "』",
              Self.letterCount(body) >= (strongRun ? 2 : 6),
              Self.balanced((close == "」" ? "「" : "『") + body) else { return nil }
        let looseBody = Self.looseKey(body)
        let translation: String
        if hasDash, let dashed = leadingDashSymbolIndex[looseBody], let hit = Self.single(dashed) {
            translation = hit
        } else if let all = leadingSymbolIndex[looseBody], let hit = Self.single(all) {
            translation = hit
        } else {
            return nil
        }
        // Only a weak prefix (1-2 stray dots) competes with the plain no-symbol record;
        // an explicit 3+ dot/dash run (`……───`) cannot be the plain line (`「断る」`).
        if !strongRun {
            let open: Character = close == "」" ? "「" : "『"
            if let plain = exact[String(open) + body], plain != translation { return nil }
            if ambiguousExact.contains(String(open) + body) { return nil }
        }
        return translation
    }

    // Real play 2026-11-18 (色ドリ撫子, records 49545 / 52782 / 53189): a narration line
    // starting with ─── has the leading dash run dropped or read as a single `-`
    // (───彼だからだ。 → -彼だからだ。, ───あれから一年。 → あれから一年。, ───『空舟櫂』。 → 『空舟櫂』。).
    // Too short for dashDroppedMatch (8+ letters) and unquoted for leadingSymbolMatch.
    // Index records starting with a dash run by their loose body; accept only balanced
    // bodies of 4+ letters (or 3+ inside 『…』) when every competing record agrees.
    private static let leadingDashCharacters = Set("―─—–-")
    private var leadingDashIndex: [String: Set<String>] = [:]

    private static func leadingDashBody(ofRecord key: String) -> String? {
        var index = key.startIndex
        while index < key.endIndex && "―─—–".contains(key[index]) {
            index = key.index(after: index)
        }
        guard index > key.startIndex, index < key.endIndex else { return nil }
        return looseKey(String(key[index...]))
    }

    private func leadingDashMatch(_ text: String) -> String? {
        let key = Self.normalized(text)
        if let hit = matchLeadingDash(key, allowKanjiOneOrLongVowel: false) { return hit }
        return matchLeadingDash(key, allowKanjiOneOrLongVowel: true)
    }

    private func matchLeadingDash(_ key: String, allowKanjiOneOrLongVowel: Bool) -> String? {
        var index = key.startIndex
        while index < key.endIndex
            && (Self.leadingDashCharacters.contains(key[index])
                || (allowKanjiOneOrLongVowel && "一ー".contains(key[index]))) {
            index = key.index(after: index)
        }
        guard !allowKanjiOneOrLongVowel || index > key.startIndex, index < key.endIndex else { return nil }
        let body = String(key[index...])
        if allowKanjiOneOrLongVowel {
            // Only strip a leading kanji `一` / `ー` when it precedes a digit/date or ASCII/quote,
            // so real words like `一日中` are never stripped into `日中`.
            guard let first = body.first, first.isNumber || "『「(".contains(first) else { return nil }
        }
        guard Self.balanced(body) else { return nil }
        let letters = Self.letterCount(body)
        let alnum = body.unicodeScalars.filter {
            CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0)
        }.count
        let titleQuoted = body.first == "『" && (body.last == "』" || body.hasSuffix("』。"))
        guard letters >= 4 || (letters >= 2 && alnum >= 4) || (titleQuoted && letters >= 3) else { return nil }
        let looseBody = Self.looseKey(body)
        guard var translations = leadingDashIndex[looseBody] else { return nil }
        if ambiguousExact.contains(body) || ambiguousLoose.contains(looseBody) { return nil }
        if let plain = exact[body] { translations.insert(plain) }
        if let plain = looseExact[looseBody] { translations.insert(plain) }
        return Self.single(translations)
    }

    // Real play 2026-11-09 (色ドリ撫子, record 52154): Vision dropped a line-final ───
    // entirely (和綴じ本に───アウラはない。 read as 和綴じ本に / アウラはない。). The turn is
    // too short for the fuzzy layer and one length off for the repair layer. Records
    // containing a dash run are indexed by their dash-free text; a query (dashes also
    // removed) must have 8+ letters and every competing record - dashed or plain -
    // must agree on one translation.
    private static let dashRunPattern = try! NSRegularExpression(pattern: "[―─—–]+|[ー一-]{2,}")
    private var dashlessIndex: [String: Set<String>] = [:]
    /// 2026-11-15: the same index on loose keys. 「あの女性と僕は……───他人みたいなものだ」 was read
    /// with seven dots AND without the dash run; the strict index above only forgives the
    /// lost dashes, the loose key only the dot count. Same guards: 8+ letters, one translation.
    private var looseDashlessIndex: [String: Set<String>] = [:]

    private static func dashlessKey(_ key: String) -> String {
        dashRunPattern.stringByReplacingMatches(in: key, range: NSRange(key.startIndex..., in: key), withTemplate: "")
    }

    private func dashDroppedMatch(_ text: String) -> String? {
        for query in queryVariants(text) {
            let key = Self.dashlessKey(query)
            guard key.unicodeScalars.filter({ CharacterSet.letters.contains($0) }).count >= 8,
                  var translations = dashlessIndex[key] else { continue }
            if ambiguousExact.contains(key) { return nil }
            if let plain = exact[key] { translations.insert(plain) }
            return translations.count == 1 ? translations.first : nil
        }
        for query in queryVariants(text) {
            let key = Self.dashlessKey(Self.looseKey(query))
            let letters = key.unicodeScalars.filter({ CharacterSet.letters.contains($0) }).count
            // 2026-11-20 (色ドリ撫子 55706): a short closed quote ending with ……─── read
            // without the dash (`「この国.......」`). Allow 3+ letters only when balanced,
            // ending in `…」`/`…』`, and no competing plain record exists.
            let shortQuotedEllipsis = letters >= 3 && Self.balanced(key)
                && (key.hasSuffix("…」") || key.hasSuffix("…』"))
            guard (letters >= 8 || shortQuotedEllipsis),
                  var translations = looseDashlessIndex[key] else { continue }
            if ambiguousExact.contains(key) || ambiguousLoose.contains(key) { return nil }
            if let plain = exact[key] { translations.insert(plain) }
            if let plain = looseExact[key] { translations.insert(plain) }
            return Self.single(translations)
        }
        return nil
    }

    // 2026-11-20 (色ドリ撫子 55138 / 56213 / 56355): Vision frequently reads `……っ` before
    // punctuation as `……•` (absorbed into `…`) or `……つ`. Index records with `…[っつ]` folded
    // to `…` before punctuation; require balanced quotes, 6+ letters, and zero competing
    // plain records with a different translation.
    private static let ellipsisSokuonPattern = try! NSRegularExpression(pattern: "…[っつ](?=[、。」』）)！？!?]|$)")
    private static let ellipsisPeriodBeforeBangPattern = try! NSRegularExpression(pattern: "…。(?=[！？!?])")
    private var ellipsisSokuonIndex: [String: Set<String>] = [:]

    private static func ellipsisSokuonKey(_ loose: String) -> String {
        guard loose.contains("…") else { return loose }
        return ellipsisSokuonPattern.stringByReplacingMatches(
            in: loose, range: NSRange(loose.startIndex..., in: loose), withTemplate: "…")
    }

    private func ellipsisSokuonMatch(_ text: String) -> String? {
        guard Self.balanced(text) else { return nil }
        for query in queryVariants(text) {
            let loose = Self.looseKey(query)
            guard loose.contains("…"), Self.letterCount(loose) >= 3 else { continue }
            var folded = Self.ellipsisSokuonKey(loose)
            if folded.contains("….") || folded.contains("…。") {
                folded = Self.ellipsisPeriodBeforeBangPattern.stringByReplacingMatches(
                    in: folded, range: NSRange(folded.startIndex..., in: folded), withTemplate: "…")
            }
            guard var translations = ellipsisSokuonIndex[folded] else { continue }
            if ambiguousExact.contains(folded) || ambiguousLoose.contains(folded) { return nil }
            if let plain = exact[folded] { translations.insert(plain) }
            if let plain = looseExact[folded] { translations.insert(plain) }
            if let hit = Self.single(translations) { return hit }
        }
        return nil
    }

    // 2026-11-14 / 2026-11-20 (Money Parasite #53/#54): Vision drops one of a pair of
    // curly/straight quotes (`“ハイ＆ロウ”` -> `ハイ&ロウ"`), leaving an odd number of `"`.
    // Index records containing `"` by their quote-free loose key; accept long lines (10+
    // letters) with an odd `"` count only when every candidate agrees on one translation.
    private var straightQuoteLessIndex: [String: Set<String>] = [:]

    // 2026-11-20 (sins of KALEIDO): Vision reads small kana as full-size (はぁ→はあ, なぁ→なあ),
    // `〝...〟` with single `―` as `...ー、` or `"..ーミ`, and `〈...〉`/`《...》` as `<...)` / `く...>`.
    private static let smallKanaMap: [Character: Character] = [
        "ぁ": "あ", "ぃ": "い", "ぅ": "う", "ぇ": "え", "ぉ": "お",
        "ゃ": "や", "ゅ": "ゆ", "ょ": "よ", "っ": "つ",
    ]
    private var smallKanaIndex: [String: Set<String>] = [:]
    private var strictSmallKanaIndex: [String: Set<String>] = [:]
    /// 2026-11-25 (sins of KALEIDO): Vision frequently reads double em-dash `——` as a single
    /// kanji `一` or prolonged vowel `ー` (`「一下手くそ」`, `「確保ー！！」`, `一翌朝。`, `（一知りたい）`,
    /// `目の前の存在一捜査官の姿をした作品ーをじっと見据えた。`). Index records containing `―` with
    /// all dash-like single characters folded to `―`.
    private var emDashFoldedIndex: [String: Set<String>] = [:]
    private var emDashFoldedPositions: [String: [Int64]] = [:]
    private var emDashEllipsisSokuonIndex: [String: Set<String>] = [:]
    private var quotedBodyIndex: [String: Set<String>] = [:]
    private var quotedCompactIndex: [String: Set<String>] = [:]
    private var quotedCompactRows: [(compact: String, translation: String)] = []
    private var angleBracketIndex: [String: Set<String>] = [:]
    private var angleBracketPositions: [String: [Int64]] = [:]
    private var emDashAngleBracketIndex: [String: Set<String>] = [:]
    private var emDashAngleBracketPositions: [String: [Int64]] = [:]

    private static func smallKanaFolded(_ key: String) -> String {
        guard key.contains(where: { smallKanaMap[$0] != nil }) else { return key }
        return String(key.map { smallKanaMap[$0] ?? $0 })
    }

    private static func dashToBarKey(_ key: String) -> String {
        guard key.rangeOfCharacter(from: dashCharacters) != nil else { return key }
        return String(key.map { "―─—–ー-".contains($0) ? "―" : $0 })
    }

    private static let emDashFoldableCharacters = CharacterSet(charactersIn: "―─—–ー一-=")

    private static func emDashFoldedKey(_ key: String) -> String {
        guard key.rangeOfCharacter(from: emDashFoldableCharacters) != nil else { return key }
        return String(key.map { "―─—–ー一-=".contains($0) ? "―" : $0 })
    }

    private func emDashFoldedMatch(_ text: String) -> String? {
        guard !emDashFoldedIndex.isEmpty, Self.balanced(text) else { return nil }
        for query in queryVariants(text) {
            let loose = Self.looseKey(query)
            guard loose.contains("一") || loose.contains("ー") || loose.contains("=") else { continue }
            let folded = Self.emDashFoldedKey(loose)
            if folded != loose, var translations = emDashFoldedIndex[folded] {
                if ambiguousExact.contains(folded) || ambiguousLoose.contains(folded) { return nil }
                if let plain = exact[folded] { translations.insert(plain) }
                if let plain = looseExact[folded] { translations.insert(plain) }
                if let hit = Self.single(translations) { return hit }
            }
            if loose.contains("…"), Self.letterCount(loose) >= 6 {
                let sokuonFolded = Self.ellipsisSokuonKey(folded)
                if sokuonFolded != folded, var translations = emDashEllipsisSokuonIndex[sokuonFolded] {
                    if ambiguousExact.contains(sokuonFolded) || ambiguousLoose.contains(sokuonFolded) { return nil }
                    if let sokuon = ellipsisSokuonIndex[sokuonFolded] { translations.formUnion(sokuon) }
                    if let plain = exact[sokuonFolded] { translations.insert(plain) }
                    if let plain = looseExact[sokuonFolded] { translations.insert(plain) }
                    if let hit = Self.single(translations) { return hit }
                }
            }
        }
        return nil
    }

    /// 2026-11-23 (sins of KALEIDO): Vision reads `〝…〟` quotes around terms as
    /// `、`, `:`, `：`, `"`, `「`, or `ミ` (or drops them). Strip those noise tokens
    /// while preserving an outer opening `「` at index 0.
    private static func quotedCompactKey(_ loose: String) -> String {
        let folded = smallKanaFolded(dashToBarKey(loose))
        var result = ""
        result.reserveCapacity(folded.count)
        for (idx, ch) in folded.enumerated() {
            if ch == "\"" || ch == "、" || ch == "," || ch == ":" || ch == "：" { continue }
            if ch == "「" && idx > 0 { continue }
            result.append(ch)
        }
        return result
    }

    private static func miDropVariants(_ compact: String) -> [String] {
        let chars = Array(compact)
        let miIndices = chars.indices.filter { chars[$0] == "ミ" }
        guard !miIndices.isEmpty, miIndices.count <= 4 else { return [] }
        var variants: [String] = []
        // Drop 1 `ミ`
        for idx in miIndices {
            var copy = chars
            copy.remove(at: idx)
            variants.append(String(copy))
        }
        // Drop 2 `ミ` (e.g. both `〝` and `〟` misread as `ミ`)
        if miIndices.count >= 2 {
            for a in 0..<miIndices.count {
                for b in (a + 1)..<miIndices.count {
                    var copy = chars
                    copy.remove(at: miIndices[b])
                    copy.remove(at: miIndices[a])
                    variants.append(String(copy))
                }
            }
        }
        return variants
    }

    private static func angleBracketKey(_ loose: String) -> String {
        String(loose.map {
            switch $0 {
            case "〈", "《", "≪": "<"
            case "〉", "》", "≫": ">"
            default: $0
            }
        })
    }

    private func smallKanaMatch(_ text: String) -> String? {
        guard Self.balanced(text) else { return nil }
        for query in queryVariants(text) {
            let strictFolded = Self.smallKanaFolded(query)
            if Self.letterCount(query) >= 4 || strictFolded.contains("..."),
               var translations = strictSmallKanaIndex[strictFolded],
               !ambiguousExact.contains(strictFolded) {
                if let plain = exact[strictFolded] { translations.insert(plain) }
                if let hit = Self.single(translations) { return hit }
            }
            guard Self.letterCount(query) >= 4 else { continue }
            let folded = Self.smallKanaFolded(Self.ellipsisSokuonKey(Self.looseKey(query)))
            guard var translations = smallKanaIndex[folded] else { continue }
            if ambiguousExact.contains(folded) || ambiguousLoose.contains(folded) { return nil }
            if let sokuon = ellipsisSokuonIndex[folded] { translations.formUnion(sokuon) }
            if let plain = exact[folded] { translations.insert(plain) }
            if let plain = looseExact[folded] { translations.insert(plain) }
            if let hit = Self.single(translations) { return hit }
        }
        return nil
    }

    private func quotedPhraseMatch(_ text: String) -> String? {
        guard !quotedBodyIndex.isEmpty else { return nil }
        for query in queryVariants(text) where Self.letterCount(query) >= 6 {
            let loose = Self.looseKey(query)
            if Self.balanced(query) && Self.letterCount(query) >= 10 {
                var forms = [loose]
                // 〝X―〟 read as Xー、 (opening quote dropped, closing quote read as `、`).
                if loose.contains("ー、") || loose.contains("―、") {
                    forms.append(loose.replacingOccurrences(of: "([ー―])、", with: "$1", options: .regularExpression))
                }
                // `"X―ミ...` when `"` is odd and `〟` became `ミ` right after `ー`/`―`.
                if loose.filter({ $0 == "\"" }).count % 2 == 1 {
                    forms.append(loose.replacingOccurrences(of: "(?<=[ー―])ミ(?=[…、。」』)])", with: "", options: .regularExpression))
                }
                for form in forms {
                    let key = Self.smallKanaFolded(Self.dashToBarKey(form.replacingOccurrences(of: "\"", with: "")))
                    guard var translations = quotedBodyIndex[key] else { continue }
                    if ambiguousExact.contains(key) || ambiguousLoose.contains(key) { return nil }
                    if let plain = exact[key] { translations.insert(plain) }
                    if let plain = looseExact[key] { translations.insert(plain) }
                    if let hit = Self.single(translations) { return hit }
                }
            }

            // General `〝…〟` misread: `〝`/`〟` turned into `、`, `:`, `：`, `"`, inner `「`, or `ミ`.
            let hasQuoteNoise = loose.contains(where: { "、,:：\"ミ「".contains($0) })
            guard hasQuoteNoise else { continue }
            let compact = Self.quotedCompactKey(loose)
            guard Self.letterCount(compact) >= 6 else { continue }
            var compactCandidates = [compact]
            if compact.contains("ミ") {
                compactCandidates.append(contentsOf: Self.miDropVariants(compact))
            }
            var hits = Set<String>()
            for candidate in compactCandidates {
                if let translations = quotedCompactIndex[candidate] {
                    hits.formUnion(translations)
                }
            }
            if let hit = Self.single(hits) { return hit }

            // Long quoted lines (>= 16 letters) that also have 1-2 OCR char errors (e.g. 愚→患, 瘴気→気).
            if Self.letterCount(compact) >= 16, !quotedCompactRows.isEmpty {
                var fuzzyHits = Set<String>()
                for candidate in compactCandidates {
                    let targetLen = candidate.count
                    for row in quotedCompactRows {
                        if abs(row.compact.count - targetLen) > 2 { continue }
                        if Self.editDistanceWithin(candidate, row.compact, limit: 2) != nil {
                            fuzzyHits.insert(row.translation)
                            if fuzzyHits.count > 1 { break }
                        }
                    }
                    if fuzzyHits.count > 1 { break }
                }
                if let hit = Self.single(fuzzyHits) { return hit }
            }
        }
        return nil
    }

    private static func angleBracketForms(for loose: String) -> [String] {
        let base = angleBracketKey(loose)
        let repaired = repairedAngleBrackets(base)
        var forms = [repaired]
        if base.contains(">") {
            for variant in unmatchedAngleKuVariants(repaired) where !forms.contains(variant) {
                forms.append(variant)
            }
        }
        return forms
    }

    private func resolveAngleBracketPiece(_ loose: String) -> (Set<String>, [Int64]) {
        var translations = Set<String>()
        var ids: [Int64] = []
        let tryEmDash = loose.contains("一") || loose.contains("ー") || loose.contains("=")
        for form in Self.angleBracketForms(for: loose) where Self.balanced(form) {
            if ambiguousExact.contains(form) || ambiguousLoose.contains(form) { return ([], []) }
            if let hit = angleBracketIndex[form], let rowIDs = angleBracketPositions[form] {
                translations.formUnion(hit)
                ids.append(contentsOf: rowIDs)
                if let plain = exact[form] { translations.insert(plain) }
                if let plain = looseExact[form] { translations.insert(plain) }
                continue
            }
            if tryEmDash {
                let folded = Self.emDashFoldedKey(form)
                if ambiguousExact.contains(folded) || ambiguousLoose.contains(folded) { return ([], []) }
                if let hit = emDashAngleBracketIndex[folded], let rowIDs = emDashAngleBracketPositions[folded] {
                    translations.formUnion(hit)
                    ids.append(contentsOf: rowIDs)
                    if let plain = exact[folded] { translations.insert(plain) }
                    if let plain = looseExact[folded] { translations.insert(plain) }
                }
            }
        }
        return (translations, ids)
    }

    private func angleBracketMatch(_ text: String) -> String? {
        guard !angleBracketIndex.isEmpty,
              text.contains(where: { "〈〉《》≪≫<>＜＞く）)".contains($0) }) else { return nil }
        for query in queryVariants(text) {
            let loose = Self.looseKey(query)
            let forms = Self.angleBracketForms(for: loose)
            var translations = Set<String>()
            var emDashTranslations = Set<String>()
            let tryEmDash = loose.contains("一") || loose.contains("ー") || loose.contains("=")
            for form in forms {
                var candidates = [form]
                if !Self.balanced(form) {
                    candidates.append(contentsOf: Self.quoteRepairs(form))
                }
                for candidate in candidates where Self.balanced(candidate) {
                    if ambiguousExact.contains(candidate) || ambiguousLoose.contains(candidate) { return nil }
                    if let hit = angleBracketIndex[candidate] { translations.formUnion(hit) }
                    if let plain = exact[candidate] { translations.insert(plain) }
                    if let plain = looseExact[candidate] { translations.insert(plain) }
                    if tryEmDash {
                        let folded = Self.emDashFoldedKey(candidate)
                        if !ambiguousExact.contains(folded), !ambiguousLoose.contains(folded) {
                            if let hit = emDashAngleBracketIndex[folded] { emDashTranslations.formUnion(hit) }
                            if let plain = exact[folded] { emDashTranslations.insert(plain) }
                            if let plain = looseExact[folded] { emDashTranslations.insert(plain) }
                        }
                    }
                }
            }
            if let hit = Self.single(translations) { return hit }
            if translations.isEmpty, let hit = Self.single(emDashTranslations) { return hit }
        }
        return nil
    }

    /// 2026-11-23 (SWEET CLOWN): `≪…≫` is consistently read as `く…>` even after particles
    /// (`場所はく白樫>`, `のく女王様>`). When an unmatched `>` remains, try replacing a preceding
    /// `く` (within 20 chars and after the previous delimiter) with `<`.
    private static func unmatchedAngleKuVariants(_ input: String) -> [String] {
        let chars = Array(input)
        var unmatchedClosers: [Int] = []
        var openCount = 0
        for (i, c) in chars.enumerated() {
            if c == "<" { openCount += 1 }
            else if c == ">" {
                if openCount > 0 { openCount -= 1 }
                else { unmatchedClosers.append(i) }
            }
        }
        guard !unmatchedClosers.isEmpty, unmatchedClosers.count <= 3 else { return [] }
        var choicesPerCloser: [[Int]] = []
        for closer in unmatchedClosers {
            var options: [Int] = []
            let lowerBound = max(0, closer - 20)
            var idx = closer - 1
            while idx >= lowerBound {
                let c = chars[idx]
                if "<>。！？!?".contains(c) { break }
                if c == "く" { options.append(idx) }
                idx -= 1
            }
            guard !options.isEmpty else { return [] }
            choicesPerCloser.append(Array(options.prefix(3)))
        }
        var results: [String] = []
        func build(_ step: Int, _ picked: [Int]) {
            guard results.count < 16 else { return }
            if step == choicesPerCloser.count {
                var copy = chars
                for pos in picked { copy[pos] = "<" }
                results.append(String(copy))
                return
            }
            for pos in choicesPerCloser[step] {
                if let prev = picked.last, pos <= prev { continue }
                build(step + 1, picked + [pos])
            }
        }
        build(0, [])
        return results
    }

    /// 2026-11-23 (月影の鎖): Vision OCR occasionally drops a trailing wrapped line that only
    /// has 1-2 characters (e.g. `た。`, `る。`, `す」`). Accept a unique prefix match for long
    /// stabilized turns (>= 16 letters) missing only 1-2 trailing characters + closing punctuation.
    private func droppedShortTailMatch(_ text: String) -> String? {
        guard let rows else { return nil }
        let trailingPunct = CharacterSet(charactersIn: "。」』）)！？!?…―")
        for query in queryVariants(text) {
            let loose = Self.looseKey(query)
            guard Self.letterCount(loose) >= 16 else { continue }
            if let last = loose.last, "。」』）！？!?".contains(last) { continue }
            let queryNoComma = loose.replacingOccurrences(of: "、", with: "")
            let candidates = candidateRows(for: loose)
            guard !candidates.isEmpty else { continue }
            var hits = Set<String>()
            for (index, _) in candidates.prefix(40) {
                var rowKey = rows[index].key
                if rowKey.hasPrefix("―") && !loose.hasPrefix("―") {
                    rowKey = String(rowKey.drop(while: { $0 == "―" }))
                }
                let matchedSuffix: Substring?
                if rowKey.hasPrefix(loose) {
                    matchedSuffix = rowKey.dropFirst(loose.count)
                } else {
                    let rowNoComma = rowKey.replacingOccurrences(of: "、", with: "")
                    if rowNoComma.hasPrefix(queryNoComma) {
                        matchedSuffix = rowNoComma.dropFirst(queryNoComma.count)
                    } else {
                        matchedSuffix = nil
                    }
                }
                guard let suffix = matchedSuffix, !suffix.isEmpty else { continue }
                let trimmed = String(suffix).trimmingCharacters(in: trailingPunct)
                guard !trimmed.isEmpty, trimmed.count <= 2 else { continue }
                hits.insert(rows[index].translation)
                if hits.count > 1 { return nil }
            }
            if let hit = Self.single(hits) { return hit }
        }
        return nil
    }

    /// 2026-11-23: a floating status overlay bar at the bottom of the window
    /// can overlap the bottom line of dialogue. Strip the overlay tail and accept a unique prefix match
    /// when the remaining dialogue is substantial (>= 15 Japanese letters).
    private func statusOverlayPrefixMatch(_ text: String) -> String? {
        guard let rows else { return nil }
        let lower = text.lowercased()
        let hudTokens = ["docked", "v-sync", "fps", "fifo", "mvk", "handheld"]
        guard hudTokens.filter({ lower.contains($0) }).count >= 2 else { return nil }

        let lines = text.components(separatedBy: .newlines)
        var keptLines: [String] = []
        for line in lines {
            let lineLower = line.lowercased()
            if hudTokens.contains(where: { lineLower.contains($0) }) {
                break
            }
            keptLines.append(line)
        }
        let cleaned = keptLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        let loose = Self.looseKey(Self.normalized(cleaned))
        guard Self.letterCount(loose) >= 15 else { return nil }
        let compactPrefix = Self.quotedCompactKey(loose)

        let candidates = candidateRows(for: loose)
        guard !candidates.isEmpty else { return nil }
        var hits = Set<String>()
        for (index, _) in candidates.prefix(60) {
            let rowKey = rows[index].key
            if rowKey.hasPrefix(loose) || Self.quotedCompactKey(rowKey).hasPrefix(compactPrefix) {
                hits.insert(rows[index].translation)
                if hits.count > 1 { return nil }
            }
        }
        return Self.single(hits)
    }

    /// 2026-11-25 (sins of KALEIDO): long newspaper articles / redacted documents are stored
    /// as one multi-sentence database row while the game displays 1-2 complete sentences at a time.
    /// Accept a unique suffix match for long complete queries (>= 20 letters, ending in sentence-final
    /// punctuation or `■`). Suffixes never fire on typewriter text (which reveals prefixes).
    private static let redactedRunPattern = try! NSRegularExpression(pattern: "■+")

    private static func suffixCompactKey(_ loose: String) -> String {
        let compact = quotedCompactKey(loose)
        guard compact.contains("■") else { return compact }
        return redactedRunPattern.stringByReplacingMatches(
            in: compact, range: NSRange(compact.startIndex..., in: compact), withTemplate: "■")
    }

    private func longSuffixMatch(_ text: String, excludingSiblings siblings: [String] = []) -> String? {
        guard let rows else { return nil }
        for query in queryVariants(text) {
            let loose = Self.looseKey(query)
            guard let last = loose.last, "。！？!?」』）)■".contains(last) else { continue }
            let queryCompact = Self.suffixCompactKey(loose)
            guard Self.letterCount(queryCompact) >= 20 else { continue }
            let candidates = candidateRows(for: loose)
            guard !candidates.isEmpty else { continue }
            var hits = Set<String>()
            for (index, _) in candidates.prefix(60) {
                let rowCompact = Self.suffixCompactKey(rows[index].key)
                if rowCompact.count > queryCompact.count, rowCompact.hasSuffix(queryCompact) {
                    // NVL 整页汇总记录会同时包含同屏其他段落：绝不能在一段里把整页重复塞进来
                    if siblings.contains(where: { rowCompact.contains($0) }) { continue }
                    hits.insert(rows[index].translation)
                    if hits.count > 1 { return nil }
                }
            }
            if let hit = Self.single(hits) { return hit }
        }
        return nil
    }

    /// 2026-12-15: 长篇资料/报纸在库里几百字合成一条、游戏里分多页显示时，支持前半页与中间页。
    /// 仅在引号配对完整、以完整句末标点结尾、有效文字 >= 20、目标库记录为长文档（>= 55 有效字且明显更长）、
    /// 且全库只有唯一译文包含当前页时命中；且不接入 isCompleteExactHit，确保不误伤普通台词逐字蹦字。
    /// 2026-12-17: 跳过同时包含同屏其他段落的 NVL 整页汇总记录，避免单段匹配整页导致重复爆炸与剧透。
    private func longDocumentPageMatch(_ text: String, excludingSiblings siblings: [String] = []) -> String? {
        guard let rows, !longDocRows.isEmpty, Self.balanced(text) else { return nil }
        for query in queryVariants(text) {
            guard Self.balanced(query) else { continue }
            let loose = Self.looseKey(query)
            guard let last = loose.last, "。！？!?」』）)■".contains(last) else { continue }
            let queryCompact = Self.suffixCompactKey(loose)
            guard Self.letterCount(queryCompact) >= 20 else { continue }

            var hits = Set<String>()
            for entry in longDocRows {
                guard entry.compact.count >= queryCompact.count + 15 else { continue }
                guard entry.compact.contains(queryCompact) else { continue }
                if siblings.contains(where: { entry.compact.contains($0) }) { continue }
                hits.insert(rows[entry.index].translation)
                if hits.count > 1 { return nil }
            }
            if let hit = Self.single(hits) { return hit }
        }
        return nil
    }

    private static func repairedAngleBrackets(_ input: String) -> String {
        var chars = Array(input)
        // Step 1: an unmatched `)` (no open `(`) closing an open `<` becomes `>`.
        var parenDepth = 0
        var hasOpenAngle = false
        for i in chars.indices {
            switch chars[i] {
            case "(": parenDepth += 1
            case ")":
                if parenDepth > 0 { parenDepth -= 1 }
                else if hasOpenAngle { chars[i] = ">"; hasOpenAngle = false }
            case "<": hasOpenAngle = true
            case ">": hasOpenAngle = false
            default: break
            }
        }
        // Step 2: `く` at a delimiter boundary (`start`, `『`, `「`, `、`, `>`) followed by `>` or
        // unmatched `)` (before any `<`, `「`, `『`) is a misread `<` (`く美術館の人になりたい>`).
        parenDepth = 0
        for i in chars.indices {
            if chars[i] == "(" { parenDepth += 1; continue }
            if chars[i] == ")" && parenDepth > 0 { parenDepth -= 1; continue }
            guard chars[i] == "く" else { continue }
            let atBoundary = i == 0 || "『「、>".contains(chars[i - 1])
            guard atBoundary else { continue }
            var depth = parenDepth
            var foundCloser: Int?
            for j in (i + 1)..<chars.count {
                let c = chars[j]
                if c == "(" { depth += 1 }
                else if c == ")" {
                    if depth > 0 { depth -= 1 }
                    else { foundCloser = j; break }
                } else if c == ">" {
                    foundCloser = j; break
                } else if "<「『".contains(c) {
                    break
                }
            }
            if let closer = foundCloser {
                chars[i] = "<"
                if chars[closer] == ")" { chars[closer] = ">" }
            }
        }
        return String(chars)
    }

    private func droppedStraightQuoteMatch(_ text: String) -> String? {
        guard Self.balanced(text) else { return nil }
        for query in queryVariants(text) {
            guard query.filter({ $0 == "\"" }).count % 2 == 1,
                  Self.letterCount(query) >= 10 else { continue }
            let stripped = Self.looseKey(query).replacingOccurrences(of: "\"", with: "")
            if var translations = straightQuoteLessIndex[stripped] {
                if ambiguousExact.contains(stripped) || ambiguousLoose.contains(stripped) { return nil }
                if let plain = exact[stripped] { translations.insert(plain) }
                if let plain = looseExact[stripped] { translations.insert(plain) }
                if let hit = Self.single(translations) { return hit }
            }
            // 长句同时出现「丢一个引号 + 片假名 ウ/ヴ 误读」（如 “ハイ＆ロウ” → ハイ＆ロヴ"）
            if Self.letterCount(query) >= 12, stripped.contains("ヴ") || stripped.contains("ウ") {
                let chars = Array(stripped)
                var swappedHits = Set<String>()
                var blocked = false
                for idx in chars.indices {
                    let alt: Character
                    if chars[idx] == "ヴ" { alt = "ウ" }
                    else if chars[idx] == "ウ" { alt = "ヴ" }
                    else { continue }
                    var copy = chars
                    copy[idx] = alt
                    let cand = String(copy)
                    if ambiguousExact.contains(cand) || ambiguousLoose.contains(cand) {
                        blocked = true
                        break
                    }
                    if var translations = straightQuoteLessIndex[cand] {
                        if let plain = exact[cand] { translations.insert(plain) }
                        if let plain = looseExact[cand] { translations.insert(plain) }
                        guard let one = Self.single(translations) else { blocked = true; break }
                        swappedHits.insert(one)
                    }
                }
                if !blocked, let hit = Self.single(swappedHits) { return hit }
            }
        }
        return nil
    }

    // 2026-11-09, opt-in (Settings, default off): OCR reads one character of a line as a
    // look-alike (仁科 → 化科, っつーか → つつーか, 鳥 → 島). Short lines get no fuzzy
    // matching, so swap one such character back and accept an exact (strict/loose) record
    // only when every accepted swap agrees on one translation and none is ambiguous.
    // Another record can sit exactly one look-alike away from the misread one and the
    // swap may land on it - a small chance of the wrong line, hence off by default.
    private static let lookAlikeGroups = [
        "仁化", "鳥島", "末未", "土士", "千干", "人入", "己已巳", "日曰", "屑層", "澄登", "柘拓",
        "っつ", "ゃや", "ゅゆ", "ょよ", "ぁあ", "ぃい", "ぅう", "ぇえ", "ぉお",
        "ッツ", "ャヤ", "ュユ", "ョヨ", "ァア", "ィイ", "ゥウヴ", "ェエ", "ォオ", "ヶケ",
        "ー一", "カ力", "ロ口", "エ工", "ニ二", "ハ八", "タ夕", "ト卜", "ヘへ", "ベべ", "ペぺ", "リり",
        "ばぱ", "びぴ", "ぶぷ", "べぺ", "ぼぽ", "バパ", "ビピ", "ブプ", "ベペ", "ボポ",
        "十+＋",
    ]
    private static let lookAlikes: [Character: [Character]] = {
        var map: [Character: Set<Character>] = [:]
        for group in lookAlikeGroups {
            for c in group { map[c, default: []].formUnion(group.filter { $0 != c }) }
        }
        return map.mapValues { Array($0).sorted() }
    }()

    private func lookAlikeMatch(_ text: String) -> String? {
        guard lookAlikeEnabled,
              Self.normalized(text).unicodeScalars.filter({ CharacterSet.letters.contains($0) }).count >= 2
        else { return nil }
        let characters = Array(text)
        var translations = Set<String>()
        for (index, character) in characters.enumerated() {
            guard let alternatives = Self.lookAlikes[character] else { continue }
            for alternative in alternatives {
                var swapped = characters
                swapped[index] = alternative
                // Whole text only: query variants that strip a name-like first line would let
                // a swap inside a known first line (話に入る → 話に人る) turn it into a "name".
                let key = Self.normalized(String(swapped))
                // Relaxed punctuation only for a closed turn, as in exactMatch.
                let loose = Self.balanced(key) ? Self.looseKey(key) : nil
                if ambiguousExact.contains(key) || loose.map(ambiguousLoose.contains) == true { return nil }
                if let translation = exact[key] ?? loose.flatMap({ looseExact[$0] }), !translation.isEmpty {
                    translations.insert(translation)
                } else if let loose {
                    let letters = Self.letterCount(loose)
                    if letters >= 8 {
                        let dashless = Self.dashlessKey(loose)
                        if var candidates = looseDashlessIndex[dashless] {
                            if ambiguousExact.contains(dashless) || ambiguousLoose.contains(dashless) { return nil }
                            if let plain = exact[dashless] { candidates.insert(plain) }
                            if let plain = looseExact[dashless] { candidates.insert(plain) }
                            guard let hit = Self.single(candidates) else { return nil }
                            translations.insert(hit)
                        }
                    }
                    if letters >= 10, key.filter({ $0 == "\"" }).count % 2 == 1 {
                        let stripped = loose.replacingOccurrences(of: "\"", with: "")
                        if var candidates = straightQuoteLessIndex[stripped] {
                            if ambiguousExact.contains(stripped) || ambiguousLoose.contains(stripped) { return nil }
                            if let plain = exact[stripped] { candidates.insert(plain) }
                            if let plain = looseExact[stripped] { candidates.insert(plain) }
                            guard let hit = Self.single(candidates) else { return nil }
                            translations.insert(hit)
                        }
                    }
                } else if Self.letterCount(key) >= 12, let hit = edgeQuoteMatch(String(swapped)) {
                    // 长句在形近字之外同时丢了一个开/闭弯引号（如 「…ウ…」 → …ヴ…」）
                    translations.insert(hit)
                }
                if translations.count > 1 { return nil }
            }
        }
        return translations.first
    }

    private static func hasUnclosedOpening(_ text: String) -> Bool {
        var stack: [Character] = []
        for c in text {
            if let close = quotePairs[c] { stack.append(close) }
            else if stack.last == c { stack.removeLast() }
        }
        return !stack.isEmpty
    }

    private static func balanced(_ text: String) -> Bool {
        var stack: [Character] = []
        for c in text {
            if let close = quotePairs[c] { stack.append(close) }
            else if quotePairs.values.contains(c) {
                guard stack.last == c else { return false }
                stack.removeLast()
            }
        }
        return stack.isEmpty
    }

    private static func katakana(_ c: Character) -> Bool {
        c.unicodeScalars.count == 1 && c.unicodeScalars.first.map { (0x30A1...0x30FA).contains($0.value) } == true
    }

    // Keep quote types and all body punctuation. Only leading ellipsis and internal
    // katakana vowel marks share an index; candidates still face collision checks.
    private static let repairMarks = CharacterSet(charactersIn: "ー一―—")
    private static let internalVowelPattern = try! NSRegularExpression(pattern: "(?<=[ァ-ヺ])[ー一―—](?=[ァ-ヺ])")

    private static func needsRepairIndex(_ input: String) -> Bool {
        var start = input.startIndex
        if start < input.endIndex, quotePairs[input[start]] != nil { start = input.index(after: start) }
        if start < input.endIndex && ".・•⋯…‥".contains(input[start]) { return true }
        guard input.rangeOfCharacter(from: repairMarks) != nil else { return false }
        return internalVowelPattern.firstMatch(in: input, range: NSRange(input.startIndex..., in: input)) != nil
    }

    private static func repairKey(_ input: String) -> String? {
        guard balanced(input) else { return nil }
        var chars = Array(input)
        var start = 0
        if let first = chars.first, quotePairs[first] != nil { start = 1 }
        var end = start
        while end < chars.count && ".・•⋯…‥".contains(chars[end]) { end += 1 }
        chars.removeSubrange(start..<end)
        let letters = chars.filter { $0.unicodeScalars.contains { CharacterSet.letters.contains($0) } }.count
        guard letters >= 3 else { return nil }
        if chars.count >= 3 {
            for i in 1..<(chars.count - 1) where "一―—ー".contains(chars[i]) {
                if katakana(chars[i - 1]) && katakana(chars[i + 1]) { chars[i] = "ー" }
            }
        }
        return String(chars)
    }

    private static func repairDistance(_ input: String, _ source: String) -> Int? {
        func body(_ s: String) -> [Character] {
            var chars = Array(s)
            let start = chars.first.map { quotePairs[$0] != nil ? 1 : 0 } ?? 0
            var end = start
            while end < chars.count && ".・•⋯…‥".contains(chars[end]) { end += 1 }
            chars.removeSubrange(start..<end)
            return chars
        }
        let a = body(input), b = body(source)
        guard a.count == b.count else { return nil }
        let distance = zip(a, b).filter { $0 != $1 }.count
        return distance <= 2 ? distance : nil
    }

    private func contextResolve(_ candidates: [(id: Int64, translation: String)]) -> String? {
        guard contextEnabled, reliableRun >= 2, !contextUsed, let anchor = lastExactID else { return nil }
        let nearby = candidates.filter { $0.id > anchor && $0.id <= anchor + contextWindow }
        let values = Set(nearby.map(\.translation))
        guard values.count == 1, let hit = values.first else { return nil }
        contextUsed = true
        reliableRun = 0 // A recovery cannot seed a chain of speculative matches.
        return hit
    }

    private func repairMatch(_ text: String) -> (translation: String?, blocked: Bool) {
        guard let rows else { return (nil, false) }
        var candidates: [Int64: String] = [:]
        for query in queryVariants(text) {
            guard let key = Self.repairKey(query) else { continue }
            // Unchanged counterparts need no second full index. Reuse the exact map
            // so a bare sentence still competes with its ellipsis-prefixed variant.
            if key != query, Self.repairDistance(query, key) != nil {
                if ambiguousExact.contains(key) { return (nil, true) }
                if let translation = exact[key] {
                    for id in exactPositions[key] ?? [] { candidates[id] = translation }
                }
            }
            for index in repairIndex[key] ?? [] {
                let row = rows[index]
                guard row.strictKey != query, Self.repairDistance(query, row.strictKey) != nil else { continue }
                candidates[row.id] = row.translation
            }
        }
        guard !candidates.isEmpty else { return (nil, false) }
        let translations = Set(candidates.values)
        if translations.count == 1 { return (translations.first, false) }
        // Context never resolves arbitrary fuzzy ties. It only narrows these exact-body,
        // known-symbol candidates after two consecutive exact anchors, once per frame.
        if let hit = contextResolve(candidates.map { ($0.key, $0.value) }) {
            return (hit, false)
        }
        return (nil, true)
    }

    private func renderMatch(_ text: String, _ translation: String) -> String {
        let normalized = Self.normalized(text)
        let substantial = normalized.filter { $0.unicodeScalars.contains { CharacterSet.letters.contains($0) } }.count >= 8
        if exact[normalized] == translation {
            guard let positions = exactPositions[normalized], positions.count == 1 else {
                resetContext()
                return translation
            }
            let id = positions[0]
            guard substantial else {
                if let anchor = lastExactID, id < anchor || id > anchor + contextWindow { resetContext() }
                return translation
            }
            if id != lastExactID {
                reliableRun = lastExactID.map { id > $0 && id <= $0 + contextWindow ? reliableRun + 1 : 1 } ?? 1
                lastExactID = id
            }
            consecutiveMisses = 0
            return translation
        }
        // The whole text, first line included, is one record minus its dashes
        // (もちろんそれは───『彼』のせいだ。 wrapped where the dash was lost): no prefix.
        if dashlessIndex[Self.dashlessKey(normalized)] == [translation] { return translation }
        if looseDashlessIndex[Self.dashlessKey(Self.looseKey(normalized))] == [translation] { return translation }
        // A separated prefix may be a speaker or a short narrative. Preserve it
        // whenever matching succeeds only after removing it.
        let layout = text.precomposedStringWithCompatibilityMapping
        if let opening = layout.firstIndex(where: { Self.quotePairs[$0] != nil }) {
            let raw = String(layout[..<opening])
            let prefix = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let dialogue = String(layout[opening...])
            if !prefix.isEmpty, raw.last?.isWhitespace == true,
               !prefix.contains(where: { "「」『』()（）。、！？!?".contains($0) }) {
                // The preserved prefix is not an anchor, but an independently exact
                // dialogue still can be. This also works when every frame has a name.
                return "［原文前缀］\n" + prefix + "\n\n" + renderMatch(dialogue, translation)
            }
        }
        return translation
    }

    private func candidateRows(for query: String) -> [(Int, Int)] {
        let chars = Array(query)
        guard chars.count >= 5 else { return [] }
        var votes: [Int: Int] = [:]
        var visited = Set<String>()
        for offset in 0...(chars.count - 5) {
            let gram = String(chars[offset..<(offset + 5)])
            guard visited.insert(gram).inserted else { continue }
            guard let rowIndices = anchors[gram], rowIndices.count <= 500 else { continue }
            for row in rowIndices { votes[row, default: 0] += 1 }
        }
        return votes.sorted { $0.value > $1.value }
            .map { ($0.key, $0.value) }
    }

    private func loadDatabase() throws {
        guard FileManager.default.fileExists(atPath: databasePath) else {
            throw TranslationError.translationFailed(L10n.lunaFileMissing)
        }
        var handle: OpaquePointer?
        let status = sqlite3_open_v2(databasePath, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
        guard status == SQLITE_OK, let db = handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "unknown"
            if let handle { sqlite3_close(handle) }
            throw TranslationError.translationFailed(L10n.lunaOpenFailed(message))
        }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT source, machineTrans, rowid FROM artificialtrans ORDER BY rowid", -1, &statement, nil) == SQLITE_OK,
              let query = statement else {
            throw TranslationError.translationFailed(L10n.lunaNotStandard)
        }
        defer { sqlite3_finalize(query) }

        var result: [Entry] = []
        var seen: [String: Set<String>] = [:]
        while sqlite3_step(query) == SQLITE_ROW {
            autoreleasepool {
            guard let sourcePtr = sqlite3_column_text(query, 0),
                  let translationPtr = sqlite3_column_text(query, 1) else { return }
            let key = Self.normalized(String(cString: sourcePtr))
            guard !key.isEmpty,
                  let translation = Self.extractTranslation(String(cString: translationPtr)) else { return }
            let id = sqlite3_column_int64(query, 2)
            exactPositions[key, default: []].append(id)
            let loose = Self.looseKey(key)
            loosePositions[loose, default: []].append(id)
            guard !(seen[key]?.contains(translation) ?? false) else { return }
            seen[key, default: []].insert(translation)
            stemIndex[Self.stemKey(loose), default: []].insert(translation)
            lengthBuckets[loose.count, default: []].append(result.count)
            if Self.needsRepairIndex(key), let repair = Self.repairKey(key) { repairIndex[repair, default: []].append(result.count) }
            if let sym = Self.leadingSymbolBody(ofRecord: key) {
                leadingSymbolIndex[sym.body, default: []].insert(translation)
                if sym.hasDash { leadingDashSymbolIndex[sym.body, default: []].insert(translation) }
            }
            if let body = Self.leadingDashBody(ofRecord: key) { leadingDashIndex[body, default: []].insert(translation) }
            let dashless = Self.dashlessKey(key)
            if dashless != key { dashlessIndex[dashless, default: []].insert(translation) }
            let looseDashless = Self.dashlessKey(loose)
            if looseDashless != loose { looseDashlessIndex[looseDashless, default: []].insert(translation) }
            let sokuonFolded = Self.ellipsisSokuonKey(loose)
            if sokuonFolded != loose { ellipsisSokuonIndex[sokuonFolded, default: []].insert(translation) }
            let strictSmall = Self.smallKanaFolded(key)
            if strictSmall != key { strictSmallKanaIndex[strictSmall, default: []].insert(translation) }
            let smallFolded = Self.smallKanaFolded(sokuonFolded)
            if smallFolded != sokuonFolded { smallKanaIndex[smallFolded, default: []].insert(translation) }
            if loose.contains("―") {
                let emFolded = Self.emDashFoldedKey(loose)
                emDashFoldedIndex[emFolded, default: []].insert(translation)
                emDashFoldedPositions[emFolded, default: []].append(id)
                let emSokuon = Self.ellipsisSokuonKey(emFolded)
                if emSokuon != emFolded { emDashEllipsisSokuonIndex[emSokuon, default: []].insert(translation) }
            }
            if loose.contains("\"") {
                let stripped = loose.replacingOccurrences(of: "\"", with: "")
                if !stripped.isEmpty {
                    straightQuoteLessIndex[stripped, default: []].insert(translation)
                    let quotedBody = Self.smallKanaFolded(Self.dashToBarKey(stripped))
                    if !quotedBody.isEmpty { quotedBodyIndex[quotedBody, default: []].insert(translation) }
                    let compact = Self.quotedCompactKey(loose)
                    if !compact.isEmpty {
                        quotedCompactIndex[compact, default: []].insert(translation)
                        if Self.letterCount(compact) >= 16 {
                            quotedCompactRows.append((compact: compact, translation: translation))
                        }
                    }
                }
            }
            if loose.contains(where: { "〈〉《》≪≫<>".contains($0) }) {
                let angle = Self.angleBracketKey(loose)
                angleBracketIndex[angle, default: []].insert(translation)
                angleBracketPositions[angle, default: []].append(id)
                if angle.contains("―") {
                    let foldedAngle = Self.emDashFoldedKey(angle)
                    emDashAngleBracketIndex[foldedAngle, default: []].insert(translation)
                    emDashAngleBracketPositions[foldedAngle, default: []].append(id)
                }
            }
            let rowIndex = result.count
            result.append(Entry(key: loose, strictKey: key, id: id, strictLength: key.count, translation: translation))
            if Self.letterCount(key) >= 55 {
                let compact = Self.suffixCompactKey(loose)
                if Self.letterCount(compact) >= 55 {
                    longDocRows.append((index: rowIndex, compact: compact))
                }
            }
            if let prior = looseExact[loose], prior != translation {
                // 「……え？」 and 「…………え？」 translated with the same run lengths: one line.
                if Self.foldedTranslation(prior) != Self.foldedTranslation(translation) {
                    ambiguousLoose.insert(loose)
                    looseExact.removeValue(forKey: loose)
                }
            } else if !ambiguousLoose.contains(loose) { looseExact[loose] = translation }
            if seen[key]!.count > 1 {
                ambiguousExact.insert(key)
                exact.removeValue(forKey: key)
            } else {
                exact[key] = translation
            }
        }
            }
        guard !result.isEmpty else {
            throw TranslationError.translationFailed(L10n.lunaNoRows)
        }
        for row in result where ambiguousLoose.contains(row.key) {
            looseAmbiguousRows[row.key, default: []].append((row.id, row.translation))
        }
        // Sample a handful of anchors per row, not every 5-gram; avoids large RAM usage.
        for (index, row) in result.enumerated() {
            let chars = Array(row.key)
            guard chars.count >= 18 else { continue }
            let span = chars.count - 5
            let step = max(4, span / 6)
            var position = 0
            var used = Set<String>()
            while position <= span {
                let gram = String(chars[position..<(position + 5)])
                if used.insert(gram).inserted { anchors[gram, default: []].append(index) }
                position += step
            }
            let tail = String(chars[span..<(span + 5)])
            if used.insert(tail).inserted { anchors[tail, default: []].append(index) }
        }
        rows = result
    }

    /// 2026-11-14: curly and prime quotes all become the straight one (the database writes
    /// “ハイ＆ロウ”, Vision reads "ハイ＆ロウ"), the wave dash 〜 becomes the tilde that ～
    /// already maps to, and the Latin middle dot joins the ellipsis family.
    private static let foldedScalars: [UInt32: String] = [
        0x201C: "\"", 0x201D: "\"", 0x201E: "\"", 0x201F: "\"", 0x2033: "\"", 0x301D: "\"", 0x301E: "\"", 0x301F: "\"",
        0x301C: "~", 0x00B7: "・",
        // 2026-11-15: the other round dots Vision may return for 「……」 (‧ ∙ ⋅); ･ is already
        // folded by the compatibility mapping.
        0x2027: "・", 0x2219: "・", 0x22C5: "・",
    ]

    private static func normalized(_ text: String) -> String {
        text.precomposedStringWithCompatibilityMapping.unicodeScalars
            .filter { !CharacterSet.whitespacesAndNewlines.contains($0) && $0.value != 0x200B }
            .map { foldedScalars[$0.value] ?? String($0) }.joined()
    }

    private static let ellipsisCharacters = CharacterSet(charactersIn: ".・•⋯")
    private static let dashCharacters = CharacterSet(charactersIn: "―─—–ー一-")
    private static let ellipsisPattern = try! NSRegularExpression(pattern: "[.・•⋯]{2,}|⋯")
    private static let dashPattern = try! NSRegularExpression(pattern: "[―─—–ー一-]{2,}")
    private static let postEllipsisDashPattern = try! NSRegularExpression(pattern: "(?<=…)[―─—–ー-](?=[っつ」』）)。！？!?]|$)")

    private static func looseKey(_ key: String) -> String {
        var result = key
        // Reuse compiled patterns; Foundation's character-set scan skips absent families.
        if result.rangeOfCharacter(from: ellipsisCharacters) != nil {
            result = ellipsisPattern.stringByReplacingMatches(in: result,
                range: NSRange(result.startIndex..., in: result), withTemplate: "…")
        }
        if result.rangeOfCharacter(from: dashCharacters) != nil {
            result = dashPattern.stringByReplacingMatches(in: result,
                range: NSRange(result.startIndex..., in: result), withTemplate: "―")
            if result.contains("…") {
                result = postEllipsisDashPattern.stringByReplacingMatches(in: result,
                    range: NSRange(result.startIndex..., in: result), withTemplate: "―")
            }
        }
        return result
    }

    private func queryVariants(_ original: String) -> [String] {
        let normalizedInput = Self.normalized(original)
        var candidates: [String] = []
        func add(_ string: String) {
            guard !string.isEmpty, !candidates.contains(string) else { return }
            candidates.append(string)
        }
        func stripQuotes(_ string: String) -> String {
            string.trimmingCharacters(in: CharacterSet(charactersIn: "()（）「」『』\"'。！？,，、 "))
        }
        add(normalizedInput)
        if Self.balanced(normalizedInput) { add(stripQuotes(normalizedInput)) }

        // Preserve layout until deciding whether the speaker label is separated.
        let layout = original.precomposedStringWithCompatibilityMapping
        for opening in ["「", "『", "("] {
            if let range = layout.range(of: opening) {
                let rawPrefix = String(layout[..<range.lowerBound])
                var prefix = Self.normalized(rawPrefix)
                // 2026-11-14: a bracketed name tag in front of the turn ([畑中十萌]「…」,
                // 【澪】「…」). Its fancy lettering is misread freely (【23？】, ［畑中十前】),
                // and a stray closer of the previous line may precede it.
                while let first = prefix.first, ")」』".contains(first) { prefix.removeFirst() }
                let bracketTag = !prefix.isEmpty && prefix.count <= 16
                    && ("[【".contains(prefix.first!) || "]】".contains(prefix.last!))
                    && !prefix.contains(where: { "「『(".contains($0) })
                let separated = rawPrefix.last?.isWhitespace == true
                let namePattern = separated
                    ? "^[\\p{Han}\\p{Katakana}\\p{Hiragana}A-Za-z0-9ー・]*$"
                    : "^[\\p{Han}\\p{Katakana}A-Za-z0-9ー・]*$"
                // Separated labels are ambiguous with narrative lines, even after OCR
                // replaces their only hiragana character. Keep unknown labels short.
                // Consult this provider's own indexes, never shared/global lookup state.
                let hiraganaLabel = separated && prefix.range(of: "[\\p{Hiragana}]", options: .regularExpression) != nil
                let knownPrefix = separated && (exact[prefix] != nil || looseExact[Self.looseKey(prefix)] != nil
                    || ambiguousExact.contains(prefix) || ambiguousLoose.contains(Self.looseKey(prefix)))
                let unsafeLabel = (separated && prefix.count > (hiraganaLabel ? 4 : 10)) || knownPrefix
                // ICU script extensions include punctuation: exclude it explicitly.
                if bracketTag || (prefix.count <= 20 && !unsafeLabel
                    && !prefix.contains(where: { "「」『』()（）。、！？!?".contains($0) })
                    && prefix.range(of: namePattern, options: .regularExpression) != nil) {
                    let dialogue = Self.normalized(String(layout[range.lowerBound...]))
                    // Open turns remain eligible for strict/fuzzy matching only;
                    // exactMatch's balance guard still protects the loose layer.
                    add(dialogue)
                    if Self.balanced(dialogue) { add(stripQuotes(dialogue)) }
                }
            }
        }
        return candidates
    }

    /// Bounded Levenshtein. Exits quickly if the threshold is already exceeded.
    private static func editDistanceWithin(_ a: String, _ b: String, limit: Int) -> Int? {
        let x = Array(a), y = Array(b)
        guard abs(x.count - y.count) <= limit else { return nil }
        if x.isEmpty { return y.count <= limit ? y.count : nil }
        if y.isEmpty { return x.count <= limit ? x.count : nil }
        var previous = Array(0...y.count)
        for i in 1...x.count {
            var next = Array(repeating: limit + 1, count: y.count + 1)
            next[0] = i
            let low = max(1, i - limit)
            let high = min(y.count, i + limit)
            if low > high { return nil }
            var rowMin = limit + 1
            for j in low...high {
                let cost = x[i-1] == y[j-1] ? 0 : 1
                next[j] = min(previous[j] + 1, next[j-1] + 1, previous[j-1] + cost)
                rowMin = min(rowMin, next[j])
            }
            if rowMin > limit { return nil }
            previous = next
        }
        let distance = previous[y.count]
        return distance <= limit ? distance : nil
    }

    private static func extractTranslation(_ raw: String) -> String? {
        guard let data = raw.data(using: .utf8) else { return nil }
        if let object = try? JSONSerialization.jsonObject(with: data) {
            if let dict = object as? [String: Any] {
                for key in ["premt", "rengong", "人工翻译", "人工翻譯", "pretranslation", "translation"] {
                    if let value = dict[key] as? String, !value.isEmpty { return value }
                }
                for key in dict.keys.sorted() {
                    if let value = dict[key] as? String, !value.isEmpty { return value }
                }
                return nil
            }
            if let value = object as? String, !value.isEmpty { return value }
        }
        return raw.isEmpty ? nil : raw
    }

    // MARK: - 主角改名自动识别与替换

    /// 将当前文本中已确认的「自定义主角名」临时替换回「库里默认名」，按名字长度从长到短替换。
    private func rewriteWithResolvedOverrides(_ text: String) -> (text: String, used: [NameOverride], shortestCustomLength: Int)? {
        let overrides = snapshotNameOverrides().filter {
            !Self.normalized($0.customName).isEmpty && !Self.normalized($0.originalName).isEmpty
        }.sorted {
            Self.normalized($0.customName).count > Self.normalized($1.customName).count
        }
        guard !overrides.isEmpty else { return nil }
        var rewritten = text
        var used: [NameOverride] = []
        var shortest = Int.max
        for item in overrides {
            let custom = item.customName.trimmingCharacters(in: .whitespacesAndNewlines)
            let original = item.originalName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !custom.isEmpty, !original.isEmpty, custom != original else { continue }
            if rewritten.contains(custom) {
                rewritten = rewritten.replacingOccurrences(of: custom, with: original)
                used.append(item)
                shortest = min(shortest, Self.normalized(custom).count)
            } else {
                let normCustom = Self.normalized(custom)
                if normCustom != custom, rewritten.contains(normCustom) {
                    rewritten = rewritten.replacingOccurrences(of: normCustom, with: original)
                    used.append(item)
                    shortest = min(shortest, normCustom.count)
                }
            }
        }
        guard !used.isEmpty, rewritten != text else { return nil }
        return (rewritten, used, shortest)
    }

    /// 仅在原样未命中时调用：先用已确认的改名对照查库；若仍未命中，再用「只填了新名字」的条目尝试自动学习原名。
    private func lookupWithNameOverrides(_ text: String) -> String? {
        if let rewritten = rewriteWithResolvedOverrides(text) {
            let hit: String?
            if rewritten.shortestCustomLength <= 1 {
                // 单字新名只走严格/宽松精准查库，不走模糊猜词，防止误配
                hit = strictOnlyLookup(rewritten.text)
            } else {
                hit = lookup(rewritten.text)
            }
            if let hit {
                return applyTranslationOverrides(hit, using: rewritten.used)
            }
        }
        return learnAndMatchPendingOverrides(text)
    }

    private func strictOnlyLookup(_ text: String) -> String? {
        if queryVariants(text).contains(where: { ambiguousExact.contains($0) }) { return nil }
        if let hit = exactMatch(text, allowContext: true) { return hit }
        if let hit = longVowelMatch(text) { return hit }
        if let hit = emDashFoldedMatch(text) { return hit }
        if let hit = ellipsisSokuonMatch(text) { return hit }
        if let hit = smallKanaMatch(text) { return hit }
        if let hit = leadingSymbolMatch(text) { return hit }
        if let hit = leadingDashMatch(text) { return hit }
        if let hit = dashDroppedMatch(text) { return hit }
        if let hit = droppedStraightQuoteMatch(text) { return hit }
        if let hit = quotedPhraseMatch(text) { return hit }
        if let hit = angleBracketMatch(text) { return hit }
        return nil
    }

    /// 仅对通过改名对照命中的译文，按用户配置把默认中文名替换成自定义中文名。
    private func applyTranslationOverrides(_ translation: String, using overrides: [NameOverride]) -> String {
        var pairs: [(from: String, to: String)] = []
        for item in overrides {
            let target = item.customTranslationName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !target.isEmpty else { continue }
            var rawOriginalTrans = item.originalTranslationName.trimmingCharacters(in: .whitespacesAndNewlines)
            if rawOriginalTrans.isEmpty {
                let orig = item.originalName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !orig.isEmpty {
                    rawOriginalTrans = inferTranslationName(for: orig)
                }
            }
            let sources = rawOriginalTrans
                .components(separatedBy: CharacterSet(charactersIn: ",，、;/；"))
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && $0 != target }
            for source in sources {
                pairs.append((source, target))
            }
        }
        guard !pairs.isEmpty else { return translation }
        pairs.sort { $0.from.count > $1.from.count }
        var result = translation
        for pair in pairs {
            result = result.replacingOccurrences(of: pair.from, with: pair.to)
        }
        return result
    }

    /// 处理「只填了新名字、库里原名留空」的条目：遇到第一句有足够上下文的台词时，自动从全库唯一锁定原名并记住。
    private func learnAndMatchPendingOverrides(_ text: String) -> String? {
        guard let rows else { return nil }
        let pending = snapshotNameOverrides().filter {
            !Self.normalized($0.customName).isEmpty && Self.normalized($0.originalName).isEmpty
        }.sorted {
            Self.normalized($0.customName).count > Self.normalized($1.customName).count
        }
        guard !pending.isEmpty else { return nil }

        for item in pending {
            let custom = Self.normalized(item.customName)
            guard !custom.isEmpty else { continue }
            for variant in queryVariants(text) {
                let looseQuery = Self.looseKey(variant)
                guard looseQuery.contains(custom) else { continue }
                let parts = looseQuery.components(separatedBy: custom)
                guard parts.count >= 2 else { continue }
                let contextLetters = parts.reduce(0) { $0 + Self.letterCount($1) }
                guard contextLetters >= 4 else { continue }

                // 用最长固定片段快速筛选候选记录
                let longestPart = parts.max(by: { $0.count < $1.count }) ?? ""
                guard longestPart.count >= 3 else { continue }
                let minLen = max(1, looseQuery.count - custom.count * (parts.count - 1) + (parts.count - 1))
                let maxLen = looseQuery.count + (12 - custom.count) * (parts.count - 1)

                var learnedOriginals = Set<String>()
                var learnedTranslations = Set<String>()
                var sampleTranslation: String?

                for row in rows {
                    let candidateKey = row.key
                    guard candidateKey.count >= minLen, candidateKey.count <= maxLen else { continue }
                    guard candidateKey.contains(longestPart) else { continue }
                    guard let extracted = Self.extractRepeatedPlaceholder(in: candidateKey, parts: parts) else { continue }
                    guard Self.isPlausibleNameSpan(extracted, allowPlaceholderSymbols: true) else { continue }
                    learnedOriginals.insert(extracted)
                    learnedTranslations.insert(Self.foldedTranslation(row.translation))
                    sampleTranslation = row.translation
                    if learnedOriginals.count > 1 || learnedTranslations.count > 1 { break }
                }

                guard learnedOriginals.count == 1,
                      learnedTranslations.count == 1,
                      let originalName = learnedOriginals.first,
                      let matchedTranslation = sampleTranslation else { continue }

                var learned = item
                learned.originalName = originalName
                if learned.originalTranslationName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    learned.originalTranslationName = inferTranslationName(for: originalName)
                }
                if learned.customTranslationName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   !learned.originalTranslationName.isEmpty,
                   Self.isPureHanName(learned.customName) {
                    learned.customTranslationName = learned.customName.trimmingCharacters(in: .whitespacesAndNewlines)
                }

                nameLock.lock()
                if let idx = storedNameOverrides.firstIndex(where: { $0.id == learned.id }) {
                    storedNameOverrides[idx] = learned
                } else {
                    storedNameOverrides.append(learned)
                }
                nameLock.unlock()

                onAutoLearnedOverride?(learned)
                return applyTranslationOverrides(matchedTranslation, using: [learned])
            }
        }
        return nil
    }

    /// 给定由自定义名切分出的固定片段数组 `parts`，检查 `record` 是否恰好是 `parts[0] + X + parts[1] + X + ...`，并返回统一的 `X`。
    private static func extractRepeatedPlaceholder(in record: String, parts: [String]) -> String? {
        guard parts.count >= 2 else { return nil }
        guard record.hasPrefix(parts[0]), record.hasSuffix(parts[parts.count - 1]) else { return nil }
        let recordChars = Array(record)
        let prefixCount = parts[0].count
        let suffixCount = parts[parts.count - 1].count
        guard prefixCount + suffixCount < recordChars.count else { return nil }

        if parts.count == 2 {
            let middle = String(recordChars[prefixCount..<(recordChars.count - suffixCount)])
            return middle.isEmpty ? nil : middle
        }

        // 出现多次：用中间固定段逐步定位，并要求所有空位里的词完全一致
        let innerEnd = recordChars.count - suffixCount
        var cursor = prefixCount
        var placeholder: String?
        let middleParts = parts.dropFirst().dropLast()
        for part in middleParts {
            let partChars = Array(part)
            guard !partChars.isEmpty else { return nil }
            var foundAt: Int?
            let maxStart = innerEnd - partChars.count
            if cursor < maxStart {
                var pos = cursor + 1
                while pos <= maxStart {
                    if Array(recordChars[pos..<(pos + partChars.count)]) == partChars {
                        foundAt = pos
                        break
                    }
                    pos += 1
                }
            }
            guard let hit = foundAt else { return nil }
            let span = String(recordChars[cursor..<hit])
            if let existing = placeholder {
                guard existing == span else { return nil }
            } else {
                guard !span.isEmpty else { return nil }
                placeholder = span
            }
            cursor = hit + partChars.count
        }
        let lastSpan = String(recordChars[cursor..<innerEnd])
        guard let existing = placeholder, existing == lastSpan else { return nil }
        return existing
    }

    /// 零配置自动检测：当句子未命中时，查找库里「其余全一致、唯独一处 1~10 字不同」的唯一匹配并累积证据。
    private func observeUnmatchedSegments(in output: String) {
        guard onNameSuggestion != nil else { return }
        let segments = output.components(separatedBy: "\n\n")
        for segment in segments where segment.hasPrefix(Self.missPrefix) {
            let raw = String(segment.dropFirst(Self.missPrefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            observeSingleUnmatchedLine(raw)
        }
    }

    private func observeSingleUnmatchedLine(_ raw: String) {
        guard let rows, Self.hasJapanese(raw) else { return }
        // 优先使用带完整引号和标点的完整对白（若有说话人前缀则剥掉说话人但保留引号）
        let normalizedRaw = Self.normalized(raw)
        var target = normalizedRaw
        let layout = raw.precomposedStringWithCompatibilityMapping
        if let opening = layout.firstIndex(where: { Self.quotePairs[$0] != nil }) {
            let prefix = String(layout[..<opening]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !prefix.isEmpty, prefix.count <= 16, !prefix.contains(where: { "「」『』()（）。、！？!?".contains($0) }) {
                let dialogue = Self.normalized(String(layout[opening...]))
                if Self.balanced(dialogue), Self.letterCount(dialogue) >= 6 {
                    target = dialogue
                }
            }
        }
        let completeOpenQuoteParagraph = Self.letterCount(target) >= 14
            && target.last.map { "。！？!?".contains($0) } == true
        guard (Self.balanced(target) || completeOpenQuoteParagraph), Self.letterCount(target) >= 6 else { return }
        let query = Self.looseKey(target)
        let qChars = Array(query)
        guard qChars.count >= 6 else { return }

        // 召回候选：长句走 5-gram 锚点索引，中短句走长度分桶
        var candidateIndices = Set<Int>()
        if qChars.count >= 14 {
            let span = qChars.count - 5
            let step = max(2, span / 8)
            var pos = 0
            while pos <= span {
                let gram = String(qChars[pos..<(pos + 5)])
                if let list = anchors[gram] {
                    for idx in list { candidateIndices.insert(idx) }
                }
                pos += step
            }
            let tail = String(qChars[span..<(span + 5)])
            if let list = anchors[tail] {
                for idx in list { candidateIndices.insert(idx) }
            }
        }
        if candidateIndices.isEmpty || qChars.count < 22 {
            let lowLen = max(6, qChars.count - 6)
            let highLen = qChars.count + 6
            for len in lowLen...highLen {
                guard let bucket = lengthBuckets[len] else { continue }
                for idx in bucket {
                    let rowKey = rows[idx].key
                    let rChars = Array(rowKey)
                    guard rChars.count >= 6 else { continue }
                    // 快速过滤：首 3 字或尾 3 字至少有一头对齐
                    let prefixAligned = qChars[0] == rChars[0] && qChars[1] == rChars[1] && qChars[2] == rChars[2]
                    let suffixAligned = qChars[qChars.count - 1] == rChars[rChars.count - 1]
                        && qChars[qChars.count - 2] == rChars[rChars.count - 2]
                        && qChars[qChars.count - 3] == rChars[rChars.count - 3]
                    if prefixAligned || suffixAligned {
                        candidateIndices.insert(idx)
                    }
                }
            }
        }
        guard !candidateIndices.isEmpty else { return }

        var extractedPairs = Set<String>()
        var bestMatch: (original: String, custom: String, row: Entry)?

        for idx in candidateIndices {
            let row = rows[idx]
            let rChars = Array(row.key)
            guard let diff = Self.singleSpanDifference(queryChars: qChars, recordChars: rChars) else { continue }
            guard Self.isPlausibleNameSpan(diff.custom, allowPlaceholderSymbols: false),
                  Self.isPlausibleNameSpan(diff.original, allowPlaceholderSymbols: true) else { continue }
            let pairKey = Self.suggestionKey(original: diff.original, custom: diff.custom)
            extractedPairs.insert(pairKey)
            if extractedPairs.count > 1 { return } // 存在多种解释时放弃，绝不瞎猜
            bestMatch = (diff.original, diff.custom, row)
        }

        guard let match = bestMatch else { return }
        let pairKey = Self.suggestionKey(original: match.original, custom: match.custom)
        let requiredEvidence = (match.original.count >= 2 && match.custom.count >= 2) ? 2 : 3

        var shouldEmit = false
        nameLock.lock()
        let alreadyActive = storedNameOverrides.contains {
            Self.normalized($0.customName) == Self.normalized(match.custom)
                && Self.normalized($0.originalName) == Self.normalized(match.original)
        }
        if !alreadyActive, !ignoredSuggestions.contains(pairKey), !emittedSuggestions.contains(pairKey) {
            renameEvidence[pairKey, default: []].insert(query)
            if (renameEvidence[pairKey]?.count ?? 0) >= requiredEvidence {
                emittedSuggestions.insert(pairKey)
                shouldEmit = true
            }
        }
        nameLock.unlock()

        guard shouldEmit else { return }
        let origTrans = inferTranslationName(for: match.original)
        let customTrans = (!origTrans.isEmpty && Self.isPureHanName(match.custom)) ? match.custom : ""
        let suggestion = NameSuggestion(
            originalName: match.original,
            customName: match.custom,
            originalTranslationName: origTrans,
            customTranslationName: customTrans,
            sampleSource: match.row.strictKey,
            sampleTranslation: match.row.translation
        )
        onNameSuggestion?(suggestion)
    }

    /// 找出两个字符数组唯一的中间差异段；要求公共前后缀覆盖足够多有效字符，排除零散误读。
    private static func singleSpanDifference(queryChars q: [Character], recordChars r: [Character]) -> (original: String, custom: String)? {
        guard q.count >= 6, r.count >= 6 else { return nil }
        let limit = min(q.count, r.count)
        var prefix = 0
        while prefix < limit && q[prefix] == r[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < (limit - prefix) && q[q.count - 1 - suffix] == r[r.count - 1 - suffix] { suffix += 1 }

        let qStart = prefix
        let qEnd = q.count - suffix
        let rStart = prefix
        let rEnd = r.count - suffix
        guard qEnd > qStart, rEnd > rStart else { return nil }

        let customLen = qEnd - qStart
        let originalLen = rEnd - rStart
        guard customLen >= 1, customLen <= 10, originalLen >= 1, originalLen <= 12 else { return nil }

        let commonText = String(q[0..<prefix]) + String(q[qEnd..<q.count])
        let commonLetters = letterCount(commonText)
        let totalLetters = letterCount(String(q))
        guard commonLetters >= 5, totalLetters > 0, Double(commonLetters) / Double(totalLetters) >= 0.55 else { return nil }

        let custom = String(q[qStart..<qEnd])
        let original = String(r[rStart..<rEnd])
        guard custom != original else { return nil }
        return (original, custom)
    }

    private static let forbiddenNameChars = CharacterSet(charactersIn: "「」『』()（）、。，,.！？!?…―─—–-\n\r\t ")

    private static func isPlausibleNameSpan(_ span: String, allowPlaceholderSymbols: Bool) -> Bool {
        guard !span.isEmpty, span.count <= 12 else { return false }
        if span.rangeOfCharacter(from: forbiddenNameChars) != nil { return false }
        if allowPlaceholderSymbols {
            return span.unicodeScalars.contains { CharacterSet.letters.contains($0) || CharacterSet.decimalDigits.contains($0) }
        }
        return span.unicodeScalars.allSatisfy { scalar in
            CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar) || scalar.value == 0x30FC || scalar.value == 0x30FB
        }
    }

    private static func isPureHanName(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 8 else { return false }
        return trimmed.unicodeScalars.allSatisfy { scalar in
            (0x3400...0x4DBF).contains(scalar.value) || (0x4E00...0x9FFF).contains(scalar.value)
        }
    }

    /// 统计含 `originalName` 的记录译文中高共现、且在普通记录中罕见的中文词，自动推断库内默认中文名。
    private func inferTranslationName(for originalName: String) -> String {
        guard let rows, !originalName.isEmpty else { return "" }
        var withName: [String] = []
        var withoutName: [String] = []
        for row in rows {
            if row.strictKey.contains(originalName) {
                if withName.count < 80 { withName.append(row.translation) }
            } else if withoutName.count < 200 {
                withoutName.append(row.translation)
            }
            if withName.count >= 80 && withoutName.count >= 200 { break }
        }
        guard withName.count >= 3 else { return "" }

        var docFreq: [String: Int] = [:]
        for trans in withName {
            let grams = Self.cjkWordGrams(in: trans, minLen: 2, maxLen: 6)
            for gram in grams {
                docFreq[gram, default: 0] += 1
            }
        }

        let minHits = max(3, Int(ceil(Double(withName.count) * 0.60)))
        let candidates = docFreq.filter { $0.value >= minHits }

        var scored: [(word: String, hitRate: Double, bgRate: Double)] = []
        for (word, hits) in candidates {
            let bgHits = withoutName.reduce(0) { $0 + ($1.contains(word) ? 1 : 0) }
            let bgRate = withoutName.isEmpty ? 0 : Double(bgHits) / Double(withoutName.count)
            guard bgRate < 0.12 else { continue }
            let hitRate = Double(hits) / Double(withName.count)
            scored.append((word, hitRate, bgRate))
        }

        if !scored.isEmpty {
            // 优先保留完整词：如果短词被更长且频率相近的词包含（如「爱丽」被「爱丽丝」包含），取更长的词
            let filtered = scored.filter { candidate in
                !scored.contains { other in
                    other.word.count > candidate.word.count
                        && other.word.contains(candidate.word)
                        && other.hitRate >= candidate.hitRate * 0.85
                }
            }
            let pool = filtered.isEmpty ? scored : filtered
            if let best = pool.max(by: { a, b in
                let scoreA = (a.hitRate - a.bgRate) * 10.0 + Double(a.word.count) * 0.15
                let scoreB = (b.hitRate - b.bgRate) * 10.0 + Double(b.word.count) * 0.15
                return scoreA < scoreB
            }) {
                return best.word
            }
        }

        // 单字名兜底（如「雛 → 雏」）：仅在 2~6 字名未检出且存在背景对照句时启用，严控低背景率并排除高频虚词/代词
        guard !withoutName.isEmpty else { return "" }
        var singleFreq: [String: Int] = [:]
        for trans in withName {
            for ch in Self.cjkWordGrams(in: trans, minLen: 1, maxLen: 1) where !Self.commonSingleChineseStopWords.contains(ch) {
                singleFreq[ch, default: 0] += 1
            }
        }
        let singleMinHits = max(3, Int(ceil(Double(withName.count) * 0.65)))
        var singleScored: [(word: String, score: Double)] = []
        for (word, hits) in singleFreq where hits >= singleMinHits {
            let bgHits = withoutName.reduce(0) { $0 + ($1.contains(word) ? 1 : 0) }
            let bgRate = Double(bgHits) / Double(withoutName.count)
            guard bgRate < 0.03 else { continue }
            let hitRate = Double(hits) / Double(withName.count)
            guard hitRate - bgRate >= 0.62 else { continue }
            singleScored.append((word, hitRate - bgRate))
        }
        return singleScored.max(by: { $0.score < $1.score })?.word ?? ""
    }

    private static let commonSingleChineseStopWords: Set<String> = [
        "的", "了", "是", "在", "有", "和", "我", "你", "他", "她", "它",
        "这", "那", "不", "也", "就", "都", "还", "又", "很", "吗", "呢",
        "吧", "啊", "哦", "嗯", "好", "去", "来", "上", "下", "里", "外",
        "大", "小", "多", "少", "人", "说", "看", "想", "要", "会", "能"
    ]

    private static func cjkWordGrams(in text: String, minLen: Int, maxLen: Int) -> Set<String> {
        let chars = Array(text)
        guard chars.count >= minLen else { return [] }
        var result = Set<String>()
        var i = 0
        while i < chars.count {
            guard isNameTokenChar(chars[i]) else { i += 1; continue }
            var end = i
            while end < chars.count && isNameTokenChar(chars[end]) { end += 1 }
            let segLen = end - i
            if segLen >= minLen {
                var start = i
                while start <= end - minLen {
                    let upper = min(maxLen, end - start)
                    var len = minLen
                    while len <= upper {
                        result.insert(String(chars[start..<(start + len)]))
                        len += 1
                    }
                    start += 1
                }
            }
            i = end
        }
        return result
    }

    private static func isNameTokenChar(_ ch: Character) -> Bool {
        ch.unicodeScalars.allSatisfy { scalar in
            (0x3400...0x4DBF).contains(scalar.value)
                || (0x4E00...0x9FFF).contains(scalar.value)
                || (0x0041...0x005A).contains(scalar.value)
                || (0x0061...0x007A).contains(scalar.value)
                || scalar.value == 0x00B7 || scalar.value == 0x30FB
        }
    }

    /// 供设置页「搜库里看看」使用：只读检索包含关键词的前几条原文与译文。
    nonisolated static func searchSamples(at path: String, query: String, limit: Int = 4) -> [(source: String, translation: String)] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, limit > 0 else { return [] }
        var handle: OpaquePointer?
        guard sqlite3_open_v2(path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let db = handle else {
            if let handle { sqlite3_close(handle) }
            return []
        }
        defer { sqlite3_close(db) }
        var statement: OpaquePointer?
        let sql = "SELECT source, machineTrans FROM artificialtrans WHERE source LIKE ? OR machineTrans LIKE ? LIMIT ?"
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let stmt = statement else {
            if let statement { sqlite3_finalize(statement) }
            return []
        }
        defer { sqlite3_finalize(stmt) }
        let pattern = "%\(trimmed)%"
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, pattern, -1, transient)
        sqlite3_bind_text(stmt, 2, pattern, -1, transient)
        sqlite3_bind_int(stmt, 3, Int32(limit))
        var samples: [(source: String, translation: String)] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            guard let srcPtr = sqlite3_column_text(stmt, 0),
                  let transPtr = sqlite3_column_text(stmt, 1),
                  let trans = extractTranslation(String(cString: transPtr)) else { continue }
            samples.append((String(cString: srcPtr), trans))
        }
        return samples
    }
}
