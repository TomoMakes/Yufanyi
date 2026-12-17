import Foundation
import Testing
@testable import ScreenTranslate

/// 覆盖 2026-12-15 新增的三项更新正反用例：
/// 1. 长篇资料/报纸分页：前半页、中间页、最后一页命中 + 防逐字显示与歧义反例；
/// 2. 片假名 ウ/ヴ 叠丢引号、长句形近字叠丢弯引号 + 歧义反例；
/// 3. 预翻译字幕转繁体（只转译文与提示标记，绝不动日文原文）。
@Suite struct LunaExtraRulesAndScriptTests {
    private let miss = "［预翻译未命中］"

    // MARK: - 1. 长篇资料/报纸分页（前半页、中间页、最后一页）

    private let newspaperPage1 = "午前九時、都内の旧美術館において貴重な油絵が忽然と姿を消した。"
    private let newspaperPage2 = "現場の鍵は内側から施錠されており、警備員の目撃証言も一切残っていない。"
    private let newspaperPage3 = "警察は内部事情に詳しい人物による計画的な犯行とみて捜査を続けている。"

    @Test func longDocumentFirstMiddleAndLastPagesAllMatch() throws {
        let fullArticle = newspaperPage1 + newspaperPage2 + newspaperPage3
        let expected = "上午九点，市内旧美术馆的珍贵油画突然消失。现场门锁从内反锁，也没有任何保安目击证词。警方怀疑是熟悉内部情况者所为，正继续调查。"
        let p = LunaPretranslationProvider(path: try LunaTestDatabase.make([(fullArticle, expected)]))

        // 第一页、中间页、最后一页均能命中
        #expect(try p.translate(text: newspaperPage1, lineAlternates: [:]) == expected)
        #expect(try p.translate(text: newspaperPage2, lineAlternates: [:]) == expected)
        #expect(try p.translate(text: newspaperPage3, lineAlternates: [:]) == expected)

        // 第一页和中间页不走 AUTO 秒出通道，必须等文字稳定，防止逐字蹦字抢跑
        #expect(!p.isCompleteExactHit(newspaperPage1))
        #expect(!p.isCompleteExactHit(newspaperPage2))
    }

    @Test func longDocumentRuleDoesNotFireOnUnclosedTypewriterDialogueOrIncompleteSentence() throws {
        let longDialogue = "「昨日の夜、図書館の奥にある古い資料室で不思議な手紙を見つけたんだ。封筒には見覚えのない紋章が押されていて、どうしても気になって仕方がないんだよ。」"
        let p = LunaPretranslationProvider(path: try LunaTestDatabase.make([(longDialogue, "长对话译文")]))

        // 普通台词逐字显示到第一句句号但引号尚未闭合：绝对不能提前触发
        let halfTypedQuoted = "「昨日の夜、図書館の奥にある古い資料室で不思議な手紙を見つけたんだ。"
        #expect(try p.translate(text: halfTypedQuoted, lineAlternates: [:]).hasPrefix(miss))

        // 报纸第一页停在句中还没有句号：不能触发
        let fullArticle = newspaperPage1 + newspaperPage2 + newspaperPage3
        let p2 = LunaPretranslationProvider(path: try LunaTestDatabase.make([(fullArticle, "报纸译文")]))
        let midSentence = "午前九時、都内の旧美術館において貴重な油絵が忽然と姿を消"
        #expect(try p2.translate(text: midSentence, lineAlternates: [:]).hasPrefix(miss))
    }

    @Test func longDocumentPageBlocksWhenTwoRecordsShareSamePageText() throws {
        let articleA = newspaperPage1 + "第一份档案的后续内容非常长，记录了完全不同的线索与调查结果。"
        let articleB = newspaperPage1 + "第二份档案的后续内容也很长，记录了另一条完全不同的支线情报。"
        let p = LunaPretranslationProvider(path: try LunaTestDatabase.make([
            (articleA, "档案A译文"),
            (articleB, "档案B译文"),
        ]))

        // 两篇长资料共用同一段开头：必须拦截，绝不乱配
        #expect(try p.translate(text: newspaperPage1, lineAlternates: [:]).hasPrefix(miss))
    }

    // MARK: - 2. 长句识别小修：ウ/ヴ 叠丢引号 + 形近字叠丢弯引号

    @Test func katakanaUvuSwapWithDroppedQuoteMatchesEvenWithoutLookAlikeToggle() throws {
        let rows: [(String, String)] = [
            ("更にどうやらここには通常とは別の“ハイ＆ロウ”が存在しているらしい。", "而且看来这里还存在一种与平常不同的“高低牌”。"),
        ]
        // 形近字开关关闭（默认状态）也能命中 ウ/ヴ + 丢一个直引号
        let p = LunaPretranslationProvider(path: try LunaTestDatabase.make(rows), lookAlikeEnabled: false)
        let misread = "更にどうやらここには通常とは別のハイ&ロヴ\"が存在しているらしい。"
        #expect(try p.translate(text: misread, lineAlternates: [:]) == "而且看来这里还存在一种与平常不同的“高低牌”。")
    }

    @Test func longLineLookAlikeWithDroppedCurlyQuoteMatchesWhenLookAlikeEnabled() throws {
        let rows: [(String, String)] = [
            ("「更にどうやらここには通常とは別のハイ＆ロウが存在しているらしい。」", "「而且看来这里还存在一种与平常不同的高低牌。」"),
        ]
        let p = LunaPretranslationProvider(path: try LunaTestDatabase.make(rows), lookAlikeEnabled: true)
        // 丢了开头「，同时 ウ 读成了 ヴ
        let misread = "更にどうやらここには通常とは別のハイ＆ロヴが存在しているらしい。」"
        #expect(try p.translate(text: misread, lineAlternates: [:]) == "「而且看来这里还存在一种与平常不同的高低牌。」")
    }

    @Test func katakanaUvuSwapWithDroppedQuoteBlocksAmbiguity() throws {
        let rows: [(String, String)] = [
            ("更にどうやらここには通常とは別の“ヴイ＆ロウ”が存在しているらしい。", "译文A"),
            ("更にどうやらここには通常とは別の“ウイ＆ロヴ”が存在しているらしい。", "译文B"),
        ]
        let p = LunaPretranslationProvider(path: try LunaTestDatabase.make(rows), lookAlikeEnabled: false)
        // 换第一个 ヴ→ウ 会撞到译文B，换第二个 ヴ→ウ 会撞到译文A：存在冲突必须拦截
        let misread = "更にどうやらここには通常とは別のヴイ&ロヴ\"が存在しているらしい。"
        #expect(try p.translate(text: misread, lineAlternates: [:]).hasPrefix(miss))
    }

    // MARK: - 3. 预翻译字幕转繁体

    @Test func chineseScriptConverterHandlesContextWordsAndPreservesJapanese() {
        // 常见语境词准确性（皇后 ≠ 皇後、头发 → 頭髮、里面 → 裡面、以后 → 以後、软件 → 軟體）
        let converted = ChineseScriptConverter.toTraditional("皇后以后会把长发盘起来，放在软件里面。")
        #expect(converted.contains("皇后"))
        #expect(converted.contains("以後"))
        #expect(converted.contains("長髮"))
        #expect(converted.contains("軟體"))
        #expect(converted.contains("裡面"))

        // 未命中段：只转标记，日文原文绝对不动（如「黒崎」「気」等日文汉字不被篡改）
        let missed = "［预翻译未命中］\n「黒崎さん、気をつけてください。」"
        let formattedMiss = ChineseScriptConverter.formatLunaDisplayText(missed, traditional: true)
        #expect(formattedMiss == "［預翻譯未命中］\n「黒崎さん、気をつけてください。」")

        // 原文前缀 + 命中译文混排：前缀标记转繁、日文人名不动、中文译文转繁
        let mixed = "［原文前缀］\n黒崎\n\n「以后这里就拜托你了。」"
        let formattedMixed = ChineseScriptConverter.formatLunaDisplayText(mixed, traditional: true)
        #expect(formattedMixed == "［原文前綴］\n黒崎\n\n「以後這裡就拜託你了。」")

        // 机翻兜底：标记与中文译文一并转繁
        let fallback = "［机翻兜底］\n头发里面藏着钥匙。"
        let formattedFallback = ChineseScriptConverter.formatLunaDisplayText(fallback, traditional: true)
        #expect(formattedFallback == "［機翻兜底］\n頭髮裡面藏著鑰匙。")

        // 关闭繁体时原样返回
        #expect(ChineseScriptConverter.formatLunaDisplayText(mixed, traditional: false) == mixed)
    }

    // MARK: - 4. 2026-12-17 NVL 整页汇总防劫持、跨段长对白拆分与分段映射

    @Test func nvlWholePageSummaryRowNeverHijacksIndividualParagraphsOrDuplicatesText() throws {
        let s1 = "「澪」"
        let s2 = "すぐ後ろでいつもと変わらぬ声がした。"
        let s3 = "本当に、いつもと変わらぬ優しい声だった。"
        let s4 = "学校であった事とか、今日の晩御飯とか、そういう他愛のない会話の始まりそうな、いつもの声だ。"
        let s5 = "それなのに、"
        let pageSummary = s1 + s2 + s3 + s4 + s5
        let rows: [(String, String)] = [
            (s1, "「澪」"),
            (s2, "紧在身后，响起了和平时一样的声音。"),
            (s3, "真的是和平时一样温柔的声音。"),
            (s4, "像是要开始聊学校里发生的事啦、今天晚饭吃什么啦，那种无关紧要的闲聊一样的、平常的声音。"),
            (s5, "可明明如此，"),
            (pageSummary, "「澪」紧在身后，响起了和平时一样的声音。真的是和平时一样温柔的声音。像是要开始聊学校里发生的事啦、今天晚饭吃什么啦，那种无关紧要的闲聊一样的、平常的声音。可明明如此，"),
        ]
        let p = LunaPretranslationProvider(path: try LunaTestDatabase.make(rows))

        // 即使第 2、3 句不小心被粘在同一段，也必须先拆成各自单句命中，绝不能被整页汇总记录劫持导致全页重复
        let mergedMiddle = "「環」\n\n\(s2)\n\(s3)\n\n\(s4)\n\n\(s5)"
        let detailed = try p.translateDetailed(text: mergedMiddle, lineAlternates: [:])
        #expect(!detailed.output.contains("「澪」"))
        #expect(detailed.output.components(separatedBy: "像是要开始聊").count == 2)
        #expect(detailed.paragraphOutputs?.count == 4)
        #expect(detailed.paragraphOutputs?[1] == "紧在身后，响起了和平时一样的声音。\n\n真的是和平时一样温柔的声音。")
    }

    @Test func openQuoteNVLMultiParagraphSplitsWithoutShatteringUnmatchedTypewriter() throws {
        let p1 = "「極秘の訓練を受けた工作員やら諜報員でもない限り、感情を完璧に隠す事は出来ないんです。"
        let p2 = "だから、あなたの知っている１４歳までの隼くんは間違いなく本当の隼くんです。心の内に何かを隠して偽った姿ではありません」"
        let rows: [(String, String)] = [
            (p1, "「除非是接受过绝密训练的特工或情报人员，否则人是没办法完美隐藏感情的。"),
            (p2, "所以，你认识的那个到14岁为止的隼，毫无疑问是真正的隼。并不是把什么藏在心里伪装出来的样子」"),
            ("「昨日の夜、図書館の奥にある古い資料室で不思議な手紙を見つけたんだ。封筒には見覚えのない紋章が押されていて、どうしても気になって仕方がないんだよ。」", "完整长对话"),
        ]
        let p = LunaPretranslationProvider(path: try LunaTestDatabase.make(rows))

        // 正例：两段跨行对白粘在一段里且第二段漏了一个「偽」字，拆分后两段都能命中
        let combined = "「極秘の訓練を受けた工作員やら諜報員でもない限り、感情を完璧\nに隠す事は出来ないんです。\nだから、あなたの知っている14歳までの隼くんは間違いなく本当\nの隼くんです。心の内に何かを隠してった姿ではありません」"
        let hit = try p.translate(text: combined, lineAlternates: [:])
        #expect(!hit.contains(miss))
        #expect(hit.contains("绝密训练的特工"))
        #expect(hit.contains("真正的隼"))

        // 反例：普通未闭合长句打字到第二行，两行都不在库里单独成条时，绝不拆碎成多个未命中段
        let halfTyped = "「昨日の夜、図書館の奥にある古い資料室で不思議な手紙を見つけたんだ。\n封筒には見覚えのない紋章が"
        let out = try p.translate(text: halfTyped, lineAlternates: [:])
        #expect(out == "\(miss)\n\(halfTyped)")
    }
}
