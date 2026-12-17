import Foundation
import Testing
@testable import ScreenTranslate

/// 防崩溃脏数据与极端边界测试集：
/// 覆盖 0.1.4→0.1.5 暴露过的空串编辑距离越界、跨字符串索引切片、组合字符、畸形候选读法与并发调用隐患。
/// 每次发版前必须全量通过，确保无论 Vision OCR 输出多离谱的内容都不会导致实时翻译闪退。
@Suite struct LunaCrashSafetyTests {
    private let baseRows: [(String, String)] = [
        ("「分かりました皇さん。友達に連絡はしません。」", "好的皇先生，我不会联系朋友的。"),
        ("「……え？」", "「……诶？」"),
        ("黄さんの一言によって、私の初カジノが始まった――。", "因为黄先生的一句话，我的初次赌场之行开始了——。"),
        ("あいう――", "短破折号旁白"),
        ("（偶然？偶然だよね…？）", "（偶然？是偶然吧…？）"),
        ("目の前の存在——捜査官の姿をした作品——をじっと見据えた。", "我紧盯着眼前的存在——那件化作搜查官模样的作品。"),
        ("「はい……」", "「好的……」"),
        ("「！」", "「！」"),
    ]

    private func makeProvider(lookAlike: Bool = false) throws -> LunaPretranslationProvider {
        LunaPretranslationProvider(
            path: try LunaTestDatabase.make(baseRows),
            lookAlikeEnabled: lookAlike
        )
    }

    // MARK: - 1. 空串、纯空白、纯符号与控制字符

    @Test func extremeEmptyAndSymbolInputsNeverCrash() throws {
        let inputs: [String] = [
            "",
            " ",
            "   ",
            "　",
            "　　　",
            "\n",
            "\r\n\t\u{000B}\u{000C}",
            "\u{200B}\u{200C}\u{200D}\u{FEFF}",
            "……",
            "…………",
            "...",
            "・・・",
            "———",
            "―――",
            "---",
            "「」",
            "『』",
            "（）",
            "()",
            "「……！」",
            "「――」",
            "！？。、，．",
            "あ",
            "あい",
            "あいう",
            "あいう―",
            "あいう――",
            "あいう一",
            "あいうー",
            "「あいう――」",
            "😊🔥🎉\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}\u{200D}\u{1F466}",
            "か\u{3099}き\u{3099}く\u{3099}――",
            "ｶﾞｷﾞｸﾞｹﾞｺﾞ……",
            "e\u{0301}a\u{0300}o\u{0308}―――",
        ]

        for lookAlike in [false, true] {
            let p = try makeProvider(lookAlike: lookAlike)
            for text in inputs {
                _ = try p.translate(text: text, lineAlternates: [:])
                _ = p.isCompleteExactHit(text)
            }
        }
    }

    // MARK: - 2. 畸形 lineAlternates（空 key、全角空格、组合字符、越界长度）

    @Test func malformedLineAlternatesNeverCrash() throws {
        let malformedAlts: [String: [String]] = [
            "": ["", "あ", "「分かりました皇さん。友達に連絡はしません。」"],
            "　": ["", "　", "あ", "い", "……", "――"],
            "……": ["", "　", "あいう――", "「……え？」"],
            "不存在的行": ["あ", "い", "う"],
            "あいう――": ["", "　", "あいう一", "あいう", "あ\u{3099}い\u{3099}う\u{3099}――"],
            "「分かりました皇さん。友達に連絡はしません」": [
                "",
                "　",
                "「分かりました皇さん。友達に連絡はしません。」",
                String(repeating: "あ", count: 500),
            ],
        ]

        let texts: [String] = [
            "",
            "　",
            "　\n　\n……",
            "　\n「分かりました皇さん。友達に連絡はしません」",
            "あいう――\nあいう――\n……",
            "か\u{3099}き\u{3099}く\u{3099}――\n　",
        ]

        for lookAlike in [false, true] {
            let p = try makeProvider(lookAlike: lookAlike)
            for text in texts {
                _ = try p.translate(text: text, lineAlternates: malformedAlts)
            }
        }
    }

    // MARK: - 3. 超长文本与多行混合文本

    @Test func veryLongAndMultiLineTextsNeverCrash() throws {
        let longJapanese = String(repeating: "目の前の存在——捜査官の姿をした作品——をじっと見据えた。", count: 40)
        let manyLines = (0..<60).map { i in
            i % 3 == 0 ? "　" : (i % 3 == 1 ? "あいう――" : "「分かりました皇さん。友達に連絡はしません。」")
        }.joined(separator: "\n")
        let punctuationFlood = String(repeating: "……――「」！？", count: 300)

        for lookAlike in [false, true] {
            let p = try makeProvider(lookAlike: lookAlike)
            _ = try p.translate(text: longJapanese, lineAlternates: [:])
            _ = try p.translate(text: manyLines, lineAlternates: ["　": ["あ"], "あいう――": ["あいう一"]])
            _ = try p.translate(text: punctuationFlood, lineAlternates: [:])
            _ = p.isCompleteExactHit(longJapanese)
            _ = p.isCompleteExactHit(punctuationFlood)
        }
    }

    // MARK: - 4. 空数据库 / 含异常空行与脏数据的数据库

    @Test func databaseWithDirtyRowsNeverCrashes() throws {
        let dirtyRows: [(String, String)] = [
            ("", ""),
            ("　", "空"),
            ("……", "省略"),
            ("あいう――", "短句"),
            ("か\u{3099}――", "组合浊点"),
            ("「正常台词」", "正常译文"),
        ]
        let p = LunaPretranslationProvider(
            path: try LunaTestDatabase.make(dirtyRows),
            lookAlikeEnabled: true
        )

        #expect(try p.translate(text: "「正常台词」", lineAlternates: [:]) == "正常译文")
        _ = try p.translate(text: "", lineAlternates: ["": ["あ"]])
        _ = try p.translate(text: "　", lineAlternates: ["　": ["あ", ""]])
        _ = try p.translate(text: "あいう一", lineAlternates: [:])
        _ = try p.translate(text: "か\u{3099}一", lineAlternates: [:])
    }

    // MARK: - 5. 多线程并发访问与后台版本读取

    @Test func concurrentTranslateAndVersionCheckNeverCrash() async throws {
        let p = try makeProvider(lookAlike: true)
        let samples: [(String, [String: [String]])] = [
            ("「分かりました皇さん。友達に連絡はしません。」", [:]),
            ("　\n「分かりました皇さん。友達に連絡はしません」", ["　": ["あ", "い"]]),
            ("あいう――", ["あいう――": ["あいう一"]]),
            ("", ["": ["　"]]),
            ("か\u{3099}き\u{3099}く\u{3099}――", [:]),
            ("「……え？」", ["「……え？」": ["「……え?」"]]),
        ]

        try await withThrowingTaskGroup(of: Void.self) { group in
            for worker in 0..<8 {
                group.addTask {
                    for round in 0..<25 {
                        let (text, alts) = samples[(worker + round) % samples.count]
                        _ = try p.translate(text: text, lineAlternates: alts)
                        _ = p.isCompleteExactHit(text)
                        let version = AppVersion.version
                        #expect(!version.isEmpty)
                    }
                }
            }
            try await group.waitForAll()
        }
    }

    // MARK: - 6. 主角改名脏数据与并发热更新

    @Test func malformedNameOverridesAndConcurrentUpdatesNeverCrash() async throws {
        let dirtyOverrides: [LunaPretranslationProvider.NameOverride] = [
            .init(customName: "", originalName: ""),
            .init(customName: "　", originalName: "皇"),
            .init(customName: "……", originalName: "皇"),
            .init(customName: "「」", originalName: "「」"),
            .init(customName: "美咲", originalName: ""),
            .init(customName: "a", originalName: "皇", originalTranslationName: ",,、; ", customTranslationName: ""),
            .init(customName: "ユキ", originalName: "皇", originalTranslationName: "", customTranslationName: "小雪"),
            .init(customName: String(repeating: "あ", count: 80), originalName: "皇"),
            .init(customName: "か\u{3099}", originalName: "皇", originalTranslationName: "皇先生, ", customTranslationName: "花"),
        ]
        let p = LunaPretranslationProvider(
            path: try LunaTestDatabase.make(baseRows),
            lookAlikeEnabled: true,
            nameOverrides: dirtyOverrides
        )
        p.onNameSuggestion = { _ in }
        p.onAutoLearnedOverride = { _ in }

        let inputs = [
            "",
            "　",
            "「分かりました美咲さん。友達に連絡はしません。」",
            "「美咲！」",
            "「……え？」",
            String(repeating: "美咲", count: 50),
            "か\u{3099}さんの一言によって、私の初カジノが始まった――。",
        ]

        try await withThrowingTaskGroup(of: Void.self) { group in
            for worker in 0..<6 {
                group.addTask {
                    for round in 0..<20 {
                        if round % 3 == 0 {
                            p.updateNameOverrides(dirtyOverrides.shuffled())
                        }
                        let text = inputs[(worker + round) % inputs.count]
                        _ = try p.translate(text: text, lineAlternates: [:])
                        _ = p.isCompleteExactHit(text)
                    }
                }
            }
            try await group.waitForAll()
        }
    }
}
