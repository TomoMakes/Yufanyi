import Foundation
import Testing
@testable import ScreenTranslate

/// 2026-11-14 按 Money Parasite / DistortedCode 存下来的未命中画面加的匹配规则。
/// 每条规则一组正例（实际读歪的样子）和反例（有歧义时宁可不配）。
@Suite struct LunaFeedbackRulesTests {
    private let miss = "［预翻译未命中］"

    private let rows: [(String, String)] = [
        ("「相手の気持ちを、汲み取る……？」", "译1"),
        ("（そう、だったんだ……）", "译2"),
        ("黄さんの一言によって、私の初カジノが始まった――。", "译3"),
        ("「嫌ですが？」", "译4"),
        ("「！」", "译5"),
        ("二枚を変えた所で結果は同じだったけれど、役は『スリーカード』。", "译6"),
        ("「『かがみ』……？」", "译7"),
        ("……でも、彼も理解しているだろう。", "译8前。"),
        ("私のあの態度を見れば。", "译8后。"),
        ("「え……", "「译9前……"),
        ("えっ、もうこんな時間なのっ！？」", "译9后！？」"),
        ("（特にあの人との出会いは衝撃的だった……）", "译10"),
        ("「……え？」", "「……诶？」"),
        ("「…………え？」", "「…………诶？」"),
        ("「そう、元気が出たみたいで良かった」", "译12"),
        ("更にどうやらここには通常とは別の“ハイ＆ロウ”が存在しているらしい。", "译13"),
        ("「…………誰ですか」", "译14"),
        ("本当にそんな事が？", "译15"),
        ("「……う～ん、そうきますか」", "译16"),
        ("「君が不安がっていたらその気持ちも観客にバレてしまうだろうからね」", "译17"),
    ]

    private func provider(_ extra: [(String, String)] = [], lookAlike: Bool = false) throws -> LunaPretranslationProvider {
        LunaPretranslationProvider(path: try LunaTestDatabase.make(rows + extra), lookAlikeEnabled: lookAlike)
    }

    private func translate(_ provider: LunaPretranslationProvider, _ text: String) throws -> String {
        try provider.translate(text: text, lineAlternates: [:])
    }

    // MARK: 尾部标点

    @Test func trailingPunctuationMayBeMisreadOrLost() throws {
        let p = try provider()
        #expect(try translate(p, "「相手の気持ちを、汲み取る・・・・・・") == "译1")
        #expect(try translate(p, "（そう、だったんだ…・・・・!!）") == "译2")
        #expect(try translate(p, "黄さんの一言によって、私の初カジノが始まったー") == "译3")
        #expect(try translate(p, "本当にそんな事が？*") == "译15")
    }

    @Test func recordsThatDifferOnlyInTheirEndingStayUnmatched() throws {
        let p = try provider([("「分かりました」", "明白了"), ("「分かりました……！」", "明白了……！")])
        #expect(try translate(p, "「分かりました？").hasPrefix(miss))
        // 原样对得上的不受影响
        #expect(try translate(p, "「分かりました」") == "明白了")
    }

    @Test func aStemOfFewerThanFourLettersIsNotEnough() throws {
        let p = try provider([("「はい……」", "好的……")])
        #expect(try translate(p, "「はい！").hasPrefix(miss))
    }

    // MARK: 引号读歪

    @Test func anOpeningQuoteReadAsALetterIsRestored() throws {
        let p = try provider()
        #expect(try translate(p, "1嫌ですが？」") == "译4")
        #expect(try translate(p, "嫌ですが？」") == "译4")
        #expect(try translate(p, "I！」") == "译5")
        #expect(try translate(p, "「........え？1") == "「……诶？」")
    }

    @Test func theTailOfAWrappedTurnIsNotPromotedToARecord() throws {
        let p = try provider([("「ね」", "呐")])
        #expect(try translate(p, "ね」").hasPrefix(miss))
    }

    @Test func mismatchedQuoteTypesAreRepaired() throws {
        let p = try provider()
        #expect(try translate(p, "二枚を変えた所で結果は同じだったけれど、役は『スリーカード」。") == "译6")
        #expect(try translate(p, "「「かがみ』…・・・・？」") == "译7")
    }

    // MARK: 一行里是相邻的几条记录

    @Test func oneLineMadeOfConsecutiveRecordsIsSplit() throws {
        let p = try provider()
        #expect(try translate(p, "...でも、彼も理解しているだろう。私のあの態度を見れば。") == "译8前。译8后。")
        #expect(try translate(p, "「え…・・・・・えっ、もうこんな時間なのっ！？」") == "「译9前……译9后！？」")
    }

    @Test func recordsThatAreNotNeighboursAreNotJoined() throws {
        let p = try provider()
        // 第 9 条和第 18 条隔得很远
        #expect(try translate(p, "私のあの態度を見れば。本当にそんな事が？").hasPrefix(miss))
        // 顺序反了也不算
        #expect(try translate(p, "私のあの態度を見れば。……でも、彼も理解しているだろう。").contains(miss))
    }

    // MARK: 名牌、符号、噪声

    @Test func aBracketedNameTagIsSetAside() throws {
        let p = try provider()
        #expect(try translate(p, "［畑中十前】（特にあの人との出会いは衝撃的だった...・・・）") == "译10")
        #expect(try translate(p, "）\n［畑中十前】（特にあの人との出会いは衝撃的だった...・・・）") == "译10")
        #expect(try translate(p, "【 23？】「嫌ですが？」") == "译4")
    }

    @Test func textWithoutJapaneseIsNeitherShownNorAMiss() throws {
        let p = try provider()
        #expect(try translate(p, "TLI") == "")
        #expect(try translate(p, "IiI\n\n■II") == "")
        // 台词下面带着窗口状态浮条：只留台词
        #expect(try translate(p, "「君が不安がっていたらその気持ちも観客にバレてしまうだろうから\nね」\n\n- pilinonr\n\nEDe ZQ 5I52 12") == "译17")
        // 有日文但库里没有：照旧标未命中
        #expect(try translate(p, "履歴ロード").hasPrefix(miss))
        // 库里本来就有的纯符号句照常命中
        #expect(try translate(p, "「！」") == "译5")
    }

    @Test func ellipsisLengthAloneDoesNotMakeALineAmbiguous() throws {
        let p = try provider()
        // 「……え？」和「…………え？」译文只差省略号长短，算同一句
        #expect(try translate(p, "「........…え？」") == "「……诶？」")
        #expect(try translate(p, "「…·・・・・・・・・誰ですか」") == "译14")
    }

    @Test func differentTranslationsBehindOneLooseKeyStillBlock() throws {
        let p = try provider([("「うん……」", "嗯……"), ("「うん…………」", "不……")])
        #expect(try translate(p, "「うん・・・」").hasPrefix(miss))
    }

    @Test func curlyQuotesAndWaveDashMatchTheirPlainForms() throws {
        let p = try provider()
        #expect(try translate(p, "更にどうやらここには通常とは別の\"ハイ&ロウ\"が存在しているら\nしい。") == "译13")
        #expect(try translate(p, "「...う〜ん、そうきますか」") == "译16")
    }

    // MARK: 短句错一个字（跟「形近字容错」开关走）

    @Test func oneWrongCharacterInAShortLineNeedsTheSetting() throws {
        #expect(try translate(provider(lookAlike: true), "「そう、完気が出たみたいで良かった」") == "译12")
        #expect(try translate(provider(lookAlike: true), "「そう、気が出たみたいで良かった」") == "译12")
        #expect(try translate(provider(), "「そう、完気が出たみたいで良かった」").hasPrefix(miss))
    }

    @Test func oneEditIsRefusedWhenAnotherLineIsClose() throws {
        let p = try provider([("「今日は元気が出たみたいだね」", "元气"), ("「今日は勇気が出たみたいだね」", "勇气")], lookAlike: true)
        #expect(try translate(p, "「今日は完気が出たみたいだね」").hasPrefix(miss))
    }

    @Test func oneEditNeedsTenCharacters() throws {
        let p = try provider([("「元気です」", "精神")], lookAlike: true)
        #expect(try translate(p, "「完気です」").hasPrefix(miss))
    }

    // MARK: 2026-11-18 色ドリ撫子 反馈

    @Test func leadingDashOnShortNarrationMayBeDroppedOrReadAsHyphen() throws {
        let p = try provider([
            ("───彼だからだ。", "───是因为他。"),
            ("───あれから一年。", "───那之后过了一年。"),
            ("───『空舟櫂』。", "───『空舟棹』。"),
        ])
        #expect(try translate(p, "-彼だからだ。") == "───是因为他。")
        #expect(try translate(p, "あれから一年。") == "───那之后过了一年。")
        #expect(try translate(p, "『空舟櫂』。") == "───『空舟棹』。")
    }

    @Test func leadingDashBlocksWhenCompetingPlainRecordExistsOrTooShort() throws {
        let p = try provider([
            ("───彼だからだ。", "───是因为他。"),
            ("彼だからだ。", "因为是他。"),
            ("───はい。", "───好的。"),
        ])
        // 不带破折号的本句在库里译文不同：直接按本句走，读出 - 时因冲突不猜
        #expect(try translate(p, "彼だからだ。") == "因为是他。")
        #expect(try translate(p, "-彼だからだ。").hasPrefix(miss))
        // 少于 4 字的无书名号短句不放行
        #expect(try translate(p, "はい。").hasPrefix(miss))
    }

    @Test func shortLineUsesVisionAlternateFromFiveLetters() throws {
        let p = try provider([
            ("「君を欺いた女だ」", "「她可是骗了你的女人」"),
            ("「君を待つ」", "「等你」"),
        ])
        let hit = try p.translate(
            text: "「君をいた女だ」",
            lineAlternates: ["「君をいた女だ」": ["「君を欺いた女だ」"]]
        )
        #expect(hit == "「她可是骗了你的女人」")
        // 少于 5 字不走候选替换
        let tooShort = try p.translate(
            text: "「君を待」",
            lineAlternates: ["「君を待」": ["「君を待つ」"]]
        )
        #expect(tooShort.hasPrefix(miss))
    }

    @Test func hiraganaFuriganaPrefixUpToEightCharsStillTranslatesBody() throws {
        let body = "非番の前の日以外は部屋に泊まらないという不文律があり、それに関して今まで諍いめいたものもなかった。"
        let trans = "除了休息日前一天，他从不留我在房间过夜——这是不成文的规矩，至今也没为此闹过什么别扭。"
        let p = try provider([(body, trans)])
        let output = try translate(p, "ふぶんりつ\n非番の前の日以外は部屋に泊まらないという不文律が\nあり、それに関して今まで諍いめいたものもなかった。")
        #expect(output == "［原文前缀］\nふぶんりつ\n\n" + trans)
    }

    @Test func threeLetterNarrationWithDashAndPeriodReadAsO() throws {
        let p = try provider([
            ("すると───。", "于是───。"),
            ("けれど。", "可是。"),
            ("けれど───。", "可是───。"),
        ])
        #expect(try translate(p, "すると一 o") == "于是───。")
        // 有竞争记录（けれど。 vs けれど───。）时仍拦截
        #expect(try translate(p, "けれど一 o").hasPrefix(miss))
        // 带引号的 3 字短句不走这条
        let quoted = try provider([("「すると───。」", "「于是───。」")])
        #expect(try translate(quoted, "「すると一 o").hasPrefix(miss))
    }

    @Test func shortQuotedLineWithGarbledLeadingEllipsisAndDash() throws {
        let p = try provider([
            ("「……───断る」", "「……───不要」"),
            ("「断る」", "「我拒绝」"),
            ("「……───でも」", "「……───可是」"),
            ("「……でも」", "「……可是」"),
            ("「でも」", "「但是」"),
        ])
        // 明确带 3 个以上省略号/破折号前缀的 2 字短句能准确命中，不被无符号原句拦掉
        #expect(try translate(p, "…・・・」断る」") == "「……───不要」")
        #expect(try translate(p, "・…・・・・・」ーでも」") == "「……───可是」")
        // 无符号原句依然走各自精确命中
        #expect(try translate(p, "「断る」") == "「我拒绝」")
        #expect(try translate(p, "「でも」") == "「但是」")
        // 只有 1 个噪声点时不放宽，避免把「断る」误配成「……───断る」
        #expect(try translate(p, "「・断る」").hasPrefix(miss))
        // 1 字超短句或未闭合引号仍不放行
        let unsafe = try provider([("「……え」", "「……诶」"), ("「君……───」", "「你……───」")])
        #expect(try translate(unsafe, "・・え」 ・」").hasPrefix(miss))
        #expect(try translate(unsafe, "「- 「君・......").hasPrefix(miss))
    }

    // MARK: 2026-11-20 色ドリ撫子（11-19 晚反馈）+ Money Parasite 遗留项

    @Test func ellipsisSokuonReadAsBulletOrTsuMatchesSafely() throws {
        let p = try provider([
            ("「……な、何ですか、いきなり……っ」", "「……什、什么啊，突然说这个……」"),
            ("「あ……赤ちゃ……っ、う……っ、あ……ああ……───っ！」", "「啊……宝宝……唔……啊……啊啊……───！」"),
            ("「いや、笑わずには……はぁ、ごめん……っ、うん、素晴らしい画策だと思うよ、お見それした……っ」", "「不，我忍不住笑了……哈，抱歉……嗯，我觉得是很棒的计划，佩服……」"),
            // 竞争反例：有不同译文的无 っ 原句时必须拦截
            ("「じいや……」", "「管家……」"),
            ("「じいや……っ」", "「管家……！」"),
        ])
        #expect(try translate(p, "「・・・・・・・な、何ですか、いきなり・・・・・・•」") == "「……什、什么啊，突然说这个……」")
        #expect(try translate(p, "「あ・・・・・・赤ちゃ・・・・・・・•、う・・・・・・・•、\nあ・・・・・ああ・・・・・・ーっ！」") == "「啊……宝宝……唔……啊……啊啊……───！」")
        #expect(try translate(p, "「いや、笑わずには…・・・・・はあ、ごめん…・・・・・•、うん、\n素晴らしい画策だと思うよ、お見それした・・・・・・つ」") == "「不，我忍不住笑了……哈，抱歉……嗯，我觉得是很棒的计划，佩服……」")
        // 竞争短句各走精确命中，不串句
        #expect(try translate(p, "「じいや……」") == "「管家……」")
    }

    @Test func leadingSymbolAllowsMisreadOpeningQuoteAndPostEllipsisSingleDash() throws {
        let p = try provider([
            ("「……───警察は駄目なんだ」", "「……——警察不行」"),
            ("「なら……───」", "「那就……───」"),
            ("「この国……───」", "「这个国家……───」"),
            // 反例：有竞争的无破折号记录且译文不同时拦住
            ("「あの人……───」", "「那个人……───」"),
            ("「あの人……」", "「那个人……」"),
        ])
        #expect(try translate(p, "！....・・」警察は駄目なんだ」") == "「……——警察不行」")
        #expect(try translate(p, "「なら・・....-」") == "「那就……───」")
        #expect(try translate(p, "「この国.......」") == "「这个国家……───」")
        // 两个译文只在省略号/破折号长度不同时 foldedTranslation 一致可命中；若译文实质不同则拦截
        let conflict = try provider([
            ("「あの人……───」", "「那个人怎么了」"),
            ("「あの人……」", "「那个人吗」"),
        ])
        #expect(try translate(conflict, "「あの人......」") == "「那个人吗」")
    }

    @Test func lookAlikeCombinesWithDroppedQuoteOrDash() throws {
        let p = try provider([
            ("「次は“ハイ&ロウ”で勝負しようか」", "「下一局玩“比大小”吧」"),
            ("「最後は……───ぼろ屑に成り果てて死ぬ」", "「最后……───沦为破布般死去」"),
            ("「……澄蓮さん……！！」", "「……澄莲小姐……！！」"),
        ], lookAlike: true)
        // Money Parasite #53/#54：ウ→ヴ 同时丢了一个弯引号
        #expect(try translate(p, "「次はハイ&ロヴ”で勝負しようか」") == "「下一局玩“比大小”吧」")
        // 色ドリ撫子 #21：屑→層 同时丢破折号
        #expect(try translate(p, "「最後は........ ぼろ層に成り果てて死ぬ」") == "「最后……───沦为破布般死去」")
        // 色ドリ撫子 #28：澄→登
        #expect(try translate(p, "「・・・・・・登蓮さん・・・・・・！！」") == "「……澄莲小姐……！！」")
    }

    @Test func autoShortcutAcceptsDeterministicRuleHitsAndRejectsHalfTypedLines() throws {
        let p = try provider([
            ("「……——大丈夫、悪人ではないわ」", "「……——放心吧，她不是坏人」"),
            ("「君を欺いた女だ」", "「她可是骗了你的女人」"),
            ("彼は走った。", "他跑了。"),
        ])
        // 数据库尚未加载时不走单帧放行
        #expect(!p.isCompleteExactHit("「……——大丈夫、悪人ではないわ」"))
        // 任意一次正常查询后加载完成
        _ = try translate(p, "「……——大丈夫、悪人ではないわ」")

        // AUTO 下常见读法：……—— 被读成一串点，甚至漏掉开引号
        #expect(p.isCompleteExactHit("「………………大丈夫、悪人ではないわ」"))
        #expect(p.isCompleteExactHit("「・・.....大丈夫、悪人ではないわ」"))
        #expect(p.isCompleteExactHit("・・・・・・大丈夫、悪人ではないわ」"))
        // 含短说话人前缀、或借助候选读法命中
        #expect(p.isCompleteExactHit("ツグミ\n「……——大丈夫、悪人ではないわ」"))
        #expect(p.isCompleteExactHit("「君をいた女だ」", lineAlternates: ["「君をいた女だ」": ["「君を欺いた女だ」"]]))
        // 尾部误读（不含省略号半截）也可放行，半截打字或无匹配必须拦截
        #expect(p.isCompleteExactHit("（そう、だったんだ…・・・・!!）"))
        #expect(!p.isCompleteExactHit("「……——大丈夫、悪人"))
        #expect(!p.isCompleteExactHit("「え……"))
        #expect(!p.isCompleteExactHit("ね」"))
        #expect(!p.isCompleteExactHit("彼は走った…"))
    }

    @Test func leadingDashReadAsKanjiOneLongNamePrefixOrDroppedOpeningRunStillMatches() throws {
        let p = try provider([
            ("「……───私が夫を愛しているか？」", "「……───问我爱不爱丈夫？」"),
            ("「……一日中」", "「……一整天」"),
        ])
        // 实机 3 种读法：破折号读成「一」、带 5 字无平假名说话人、整段「……───丢掉
        #expect(try translate(p, "…・」一私が夫を愛しているか？」") == "「……───问我爱不爱丈夫？」")
        #expect(try translate(p, "四木沼薔子\n「………………-私が夫を愛しているか？」") == "［原文前缀］\n四木沼薔子\n\n「……───问我爱不爱丈夫？」")
        #expect(try translate(p, "私が夫を愛しているか？」") == "「……───问我爱不爱丈夫？」")
        #expect(p.isCompleteExactHit("…・」一私が夫を愛しているか？」"))
        #expect(p.isCompleteExactHit("四木沼薔子\n「………………-私が夫を愛しているか？」"))
        #expect(p.isCompleteExactHit("私が夫を愛しているか？」"))
        // 正文原本就以「一」开头时不被误切
        #expect(try translate(p, "「……一日中」") == "「……一整天」")
        // 有竞争的无符号原句时，丢掉整个开头的写法必须拦住
        let conflict = try provider([
            ("「……───私が夫を愛しているか？」", "「……───问我爱不爱丈夫？」"),
            ("「私が夫を愛しているか？」", "「我是否爱着丈夫？」"),
        ])
        #expect(try translate(conflict, "私が夫を愛しているか？」") == "「我是否爱着丈夫？」")
    }

    // MARK: 2026-11-20 sins of KALEIDO 反馈

    @Test func angleBracketsAndMismatchedParensOrKuStillMatch() throws {
        let p = try provider([
            ("『へぇ......すごい。いっぱいあるね。〈お金をたくさんかせぎたい〉、〈背が高くなりたい〉、〈えらくなりたい〉、〈美術館の人になりたい〉......』", "『嘿……好厉害。〈想赚很多钱〉……』"),
            ("『〈はやく大人になりたい〉〈お父さんみたいに頭がいい人になりたい〉、〈お母さんみたいにキレイになりたい〉......』", "『〈想快点长大〉……』"),
            ("「『あなたの《困った》を即解決』......詐欺でも始める気か?」", "「『你的《烦恼》立即解决』……你是打算开始搞诈骗吗?」"),
        ])
        #expect(try translate(p, "『へぇ・・・・・すごい。いっぱいあるね。\n<お金をたくさんかせぎたい）、<背が高くなりたい）、\nくえらくなりたい）、く美術館の人になりたい＞・・・」") == "『嘿……好厉害。〈想赚很多钱〉……』")
        #expect(try translate(p, "『くはやく大人になりたい>\n＜お父さんみたいに頭がいい人になりたい）、\n＜お母さんみたいにキレイになりたい＞…・・』") == "『〈想快点长大〉……』")
        #expect(try translate(p, "「『あなたの＜困った）を即解決』\n…・・・・詐欺でも始める気か？」") == "「『你的《烦恼》立即解决』……你是打算开始搞诈骗吗?」")
    }

    @Test func smallKanaLeadingOneDateAndDoublePrimeQuotesMatchSafely() throws {
        let p = try provider([
            ("「くっ......はぁはぁ......っ。......!?」", "「唔……哈啊哈啊……呼……!?」"),
            ("——9月28日", "——9月28日"),
            ("「〝異端者―グリムナル―〟による犯罪は」", "「\"异端者-格林姆纳尔-\"造成的犯罪」"),
            ("「君たちは唯一政府に存在を許された〝異端者―グリムナル―〟......だろう?組織の名は、ええっと」", "「你们是唯一被政府允许存在的\"异端者-格林姆纳尔-\"……对吧?组织的名字是，呃……」"),
            ("「他の〝異端者―グリムナル―〟のことは化け物扱いしてるクセに。都合いいよなぁ?」", "「明明把其他\"异端者-格林姆纳尔-\"的家伙当怪物看待。真够双标的，对吧?」"),
            ("「一日中」", "「一整天」"),
        ])
        #expect(try translate(p, "「くっ・・・・・・はあはぁ…・つ。…・・！？」") == "「唔……哈啊哈啊……呼……!?」")
        #expect(try translate(p, "一9月28日") == "——9月28日")
        #expect(try translate(p, "「異端者ーグリムナルー、による犯罪は」") == "「\"异端者-格林姆纳尔-\"造成的犯罪」")
        #expect(try translate(p, "「君たちは唯一政府に存在を許された\n\"異端者ーグリムナルーミ..・・だろう？\n組織の名は、ええっと」") == "「你们是唯一被政府允许存在的\"异端者-格林姆纳尔-\"……对吧?组织的名字是，呃……」")
        #expect(try translate(p, "「他の異端者ーグリムナルー、のことは化け物扱い\nしてるクセに。都合いいよなあ？」") == "「明明把其他\"异端者-格林姆纳尔-\"的家伙当怪物看待。真够双标的，对吧?」")

        // 大小假名存在不同译文时必须拦截；正常「一日中」不被剥掉「一」
        let conflict = try provider([
            ("「はぁはぁ……っ」", "「哈啊哈啊……」"),
            ("「はあはぁ……っ」", "「是啊哈啊……」"),
        ])
        #expect(try translate(conflict, "「はあはあ……っ」").hasPrefix(miss))
        #expect(try translate(p, "「一日中」") == "「一整天」")
    }

    // MARK: 2026-11-23 反馈（SWEET CLOWN / 塔巡り / 月影の鎖）

    @Test func doubleAngleBracketsReadAsKuAndGreaterThanMatch() throws {
        let p = try provider([
            ("日付は１０月９日、場所は≪白樫≫。", "日期是10月9日，地点是《白樫》。"),
            ("「俺達をここに招待してくれた≪スイートクラウンさん≫が、橿野さんを≪主賓≫にしたいんだって」", "「把我们邀请到这里的《甜点小丑先生》，想把橿野小姐当成《主宾》」"),
            ("「貴様が≪女王≫で、俺達は≪オフレンダ≫と呼ばれる、貴様に付き従う者という設定らしい」", "「你是《女王》，我们则是被称为《祭品》的随从」"),
        ])
        #expect(try translate(p, "日付は10月9日、場所はく白樫＞。") == "日期是10月9日，地点是《白樫》。")
        #expect(try translate(p, "「俺達をここに招待してくれたくスイートクラウンさ\nん＞が、橿野さんをく主賓＞にしたいんだって」") == "「把我们邀请到这里的《甜点小丑先生》，想把橿野小姐当成《主宾》」")
        #expect(try translate(p, "「貴様がく女王＞で、俺達はくオフレンダ＞と呼ばれ\nる、貴様に付き従う者という設定らしい」") == "「你是《女王》，我们则是被称为《祭品》的随从」")
    }

    @Test func generalDoublePrimeQuotesAndMiMisreadMatchSafely() throws {
        let p = try provider([
            ("「〝赤い夜〟は10日に一度なんですよね。私は次の〝赤い夜〟に確実に見つけたい」", "「“红夜”每十天一次对吧。我想在下一次“红夜”时确实找到」"),
            ("〝リ制プラグ〟の創始者。ユールウッド家当主の一人娘として。", "“里制插头”的创始人。作为尤尔伍德家主的独生女。"),
            ("「じゃあすごくラッキーなんだね。......そしてとんでもなく愚かだ。俺の〝ギフト〟が何か、知った上で手を出すなんて」", "「那你可真幸运啊。……而且愚蠢透顶。明知我的“恩赐”是什么还敢动手」"),
            ("アンブローズさんは懐から〝聖者のナイフ〟を取りだした。", "安布罗斯先生从怀里掏出了“圣者之刃”。"),
        ])
        #expect(try translate(p, "「「赤い夜、は10日に一度なんですよね。\n私は次の「赤い夜、に確実に見つけたい」") == "「“红夜”每十天一次对吧。我想在下一次“红夜”时确实找到」")
        #expect(try translate(p, "ミリ制プラグ、の創始者。\nユールウッド家当主の一人娘として。") == "“里制插头”的创始人。作为尤尔伍德家主的独生女。")
        #expect(try translate(p, "「じゃあすごくラッキーなんだね。\n…・・・・そしてとんでもなく患かだ。\n俺のギフト、が何か、知った上で手を出すなんて」") == "「那你可真幸运啊。……而且愚蠢透顶。明知我的“恩赐”是什么还敢动手」")
        #expect(try translate(p, "アンブローズさんは懐から\n聖者のナイフ：を取りだした。") == "安布罗斯先生从怀里掏出了“圣者之刃”。")
    }

    @Test func droppedShortTailLineMatchesLongUniqueRecordOnly() throws {
        let p = try provider([
            ("すると、そう間を置かずに、後方から声が発せられた。", "于是没过多久，身后就传来了声音。"),
            ("――今、煌びやかな光の中を一人の美しい女性が往く。", "——此刻，一位美丽的女性正穿行在璀璨光芒中。"),
            ("兄の言う『お礼のお菓子』とは、偶に賃金代わりに、お菓子やお漬物などを頂く時もあることを指している。", "哥哥说的“谢礼点心”，是指偶尔会收到点心或腌菜作为酬劳。"),
            // 竞争反例：两个不同结尾的同前缀句子必须拦截
            ("私はそのまま静かに部屋を出て廊下を歩き始めた。", "我走出房间开始走。"),
            ("私はそのまま静かに部屋を出て廊下を歩き続けた。", "我走出房间继续走。"),
        ])
        #expect(try translate(p, "すると、そう間を置かずに、後方から声が発せられ") == "于是没过多久，身后就传来了声音。")
        #expect(try translate(p, "今、煌びやかな光の中を一人の美しい女性が往") == "——此刻，一位美丽的女性正穿行在璀璨光芒中。")
        #expect(try translate(p, "兄の言う『お礼のお菓子』とは、偶に賃金代わりに\nお菓子やお漬物などを頂く時もあることを指してい") == "哥哥说的“谢礼点心”，是指偶尔会收到点心或腌菜作为酬劳。")
        // 竞争反例不能误猜；isCompleteExactHit 不能对缺尾句抢跑
        #expect(try translate(p, "私はそのまま静かに部屋を出て廊下を歩き").hasPrefix(miss))
        #expect(!p.isCompleteExactHit("すると、そう間を置かずに、後方から声が発せられ"))
    }

    @Test func statusOverlayHUDTailStillMatchesUniquePrefix() throws {
        let p = try provider([
            ("「いや、君が早計だったんですよ。もう少し落ち着いた行動をとってくれていれば......ご友人のためとはいえ、焦りすぎましたね」", "「不，是你操之过急了。要是你能冷静一点行动……就算是为了朋友，也太急躁了」"),
            ("「もっとも、僕には君にベッドを貸して自分はソファなどという殊勝さはないので、共寝いただくことになりますが」", "「不过我可没有把床让给你、自己睡沙发的高尚情操，只好请你同床共枕了」"),
        ])
        #expect(try translate(p, "「いや、君が早計だったんですよ。\nもう少し落ち着いた行動をとってくれていれば・・.\nご友人®1：ウ Docked V-Sync HV I MVK I FPS 60 1 FIFO 1%") == "「不，是你操之过急了。要是你能冷静一点行动……就算是为了朋友，也太急躁了」")
        #expect(try translate(p, "「もっとも、僕には君にベッドを貸して自分は\nソファなどという殊勝さはないので、\n「≥ 1x ^| Custom Docked I Custom V-Sync I Custom HV I MVK I FPS 60 1 FIFO 1%） -") == "「不过我可没有把床让给你、自己睡沙发的高尚情操，只好请你同床共枕了」")
    }

    // MARK: 2026-11-25 反馈（塔巡りし因果の魔女_润色版）

    @Test func doubleEmDashReadAsSingleKanjiOneOrLongVowelMatchesSafely() throws {
        let p = try provider([
            ("「——下手くそ」", "「——真是个废物」"),
            ("「確保——!!」", "「控制住——！！」"),
            ("「——精神鑑賞」", "「——精神鉴赏」"),
            ("目の前の存在——捜査官の姿をした作品——をじっと見据えた。", "我死死盯住眼前的存在——那件搜查官模样的作品。"),
            ("——翌朝。", "——第二天早晨。"),
            ("(——知りたい)", "(——想知道)"),
            ("「——3年前」", "「——3年前」"),
            ("『あーまた人通りの多いところに。ちょっと待っててね。警吏に通報——』", "『啊——又挑在人多的地方。稍等一下哦，我这就通知警吏——』"),
            ("「ふーん」", "「嗯哼」"),
            ("「ふ——ん」", "「哼——嗯」"),
        ])
        #expect(try translate(p, "「一下手くそ」") == "「——真是个废物」")
        #expect(try translate(p, "「確保ー！！」") == "「控制住——！！」")
        #expect(try translate(p, "「一精神鑑賞」") == "「——精神鉴赏」")
        #expect(try translate(p, "目の前の存在一捜査官の姿をした作品ーを\nじっと見据えた。") == "我死死盯住眼前的存在——那件搜查官模样的作品。")
        #expect(try translate(p, "一翌朝。") == "——第二天早晨。")
        #expect(try translate(p, "（一知りたい）") == "(——想知道)")
        #expect(try translate(p, "「一3年前」") == "「——3年前」")
        // 结合 Vision 备选读法：警更→警吏 且 一→ー→——
        let altHit = try p.translate(
            text: "『あーまた人通りの多いところに。\nちょっと待っててね。警更に通報一』",
            lineAlternates: [
                "ちょっと待っててね。警更に通報一』": [
                    "ちょっと待っててね。警更に通報ー』",
                    "ちょっと待っててね。警吏に通報一』",
                    "ちょっと待っててね。警吏に通報ー』",
                ]
            ]
        )
        #expect(altHit == "『啊——又挑在人多的地方。稍等一下哦，我这就通知警吏——』")
        // AUTO 模式下单帧放行
        #expect(p.isCompleteExactHit("「一下手くそ」"))
        #expect(p.isCompleteExactHit("「確保ー！！」"))
        #expect(p.isCompleteExactHit("一翌朝。"))
        // 反例：库里本来就有「ふーん」时，精确命中原句，不被「ふ——ん」抢走
        #expect(try translate(p, "「ふーん」") == "「嗯哼」")
    }

    @Test func fourLetterSmallKanaMatchesWhenUnambiguous() throws {
        let p = try provider([
            ("「はぁはぁ......」", "「哈啊、哈啊……」"),
            ("「はぁはぁ......っ」", "「哈啊、哈啊……」"),
        ])
        #expect(try translate(p, "「はあはあ…・・・・」") == "「哈啊、哈啊……」")
    }

    @Test func longCompleteSuffixOfMultiSentenceRecordMatchesSafely() throws {
        let p = try provider([
            ("政府は今月、多元特異事象機動部(略称:ヴィクセン)という新たな組織を設立した。この組織は、国内で発生する魔女関連の事件や、怪異〝赤い夜〟への対応を主目的としている。", "译文A"),
            ("これまでオラティオは他国と同様、軍部の最新鋭武器で〝異端者〟に対抗してきた。しかし、〝異端者〟の逃走や軍部の甚大な被害など、課題も多かった。", "译文B"),
            ("今回組織されたヴィクセンの構成員は全て〝異端者〟。政府によれば厳格な適性試験をクリアした者のみが選抜されているという。「構成員の安全性は確保されている」と政府は強調している。", "译文C"),
            ("本文書は、〝異端者―グリムナル―〟の発芽プロセスとその条件に関する■■■■■【失敗事例】発芽プロセスで精神崩壊に至った対象者は多数を占める。魔女の力は人間の認知限界を超越。特に〝呪蝕〟は、精神構造を根底から歪曲させる■■■■■■■", "译文D"),
            // 竞争反例：两条不同译文的记录以相同长尾句结尾时必须拦截
            ("昨日の会議では多くの意見が出た。この問題については今後も慎重に検討を続けていく必要がある。", "冲突译1"),
            ("今日の発表では新しい方針が示された。この問題については今後も慎重に検討を続けていく必要がある。", "冲突译2"),
        ])
        #expect(try translate(p, "この組織は、国内で発生する魔女関連の事件や、\n怪異「赤い夜、への対応を主目的としている。") == "译文A")
        #expect(try translate(p, "しかし、異端者、の逃走や軍部の甚大な被害など、\n課題も多かった。") == "译文B")
        #expect(try translate(p, "選抜されているという。\n「構成員の安全性は確保されている」と政府は強調している。") == "译文C")
        #expect(try translate(p, "発芽プロセスで精神崩壊に至った対象者は多数を占める。\n魔女の力は人間の認知限界を超越。特に\"呪蝕、は、精神構造を\n根底から歪曲させる■") == "译文D")
        // 竞争反例必须拦截，且不参与 isCompleteExactHit 抢跑
        #expect(try translate(p, "この問題については今後も慎重に検討を続けていく必要がある。").hasPrefix(miss))
        #expect(!p.isCompleteExactHit("しかし、異端者、の逃走や軍部の甚大な被害など、課題も多かった。"))
    }

    @Test func blankAlternateLineDoesNotCrash() throws {
        let p = try provider([
            ("「分かりました皇さん。友達に連絡はしません。」", "好的皇先生，我不会联系朋友的。"),
        ])
        // Vision 若对某行输出纯空白/全角空格并附带短候选读法，normalized 后 primary 为空，
        // 不能在 editDistanceWithin 中触发 1...0 越界闪退
        let result = try p.translate(
            text: "　\n「分かりました皇さん。友達に連絡はしません」",
            lineAlternates: ["　": ["あ", "い"]]
        )
        #expect(!result.isEmpty)
    }

    // MARK: 2026-12-08 反馈（SWEET CLOWN / Blackish House 实机）

    @Test func strictDotCountSmallKanaShortEllipsisSokuonAndContextLooseDisambiguation() throws {
        // 1) 「……っ」与「…………っ」译文不同：严格点数一致（6 点）时仍可命中，点号不一致或有同名行仍拦截
        let p = try provider([
            ("「……っ」", "「……呃」"),
            ("「…………っ」", "「…………唔」"),
            ("「！！待って……っ！！」", "「！！等等……！！」"),
            ("（襲われる……っ！）", "（要被打了……！）"),
            ("「キミ、何言ってんの？そんなの見付けられたら――……っ」", "「你在说什么啊？要是能找到那种办法——……唔」"),
        ])
        #expect(try translate(p, "「......つ」") == "「……呃」")
        #expect(try translate(p, "「…・・・・・つ」").hasPrefix(miss))
        #expect(try translate(p, "「！！待って・・・・・・！！」") == "「！！等等……！！」")
        #expect(try translate(p, "（襲われる・・・・・・。！）") == "（要被打了……！）")
        #expect(try translate(p, "「キミ、何言ってんの？そんなの見付けられたら一\n・…・・・つ」") == "「你在说什么啊？要是能找到那种办法——……唔」")

        // 反例：若库里同时存在无促音的不同译文句，精确匹配的无促音句优先（不被促音句抢走），
        // 且若无促音句本身存在多种冲突译文导致歧义时必须拦截
        let exactPlainWins = try provider([
            ("「！！待って……っ！！」", "「！！等等……！！」"),
            ("「！！待って……！！」", "「！！住手……！！」"),
        ])
        #expect(try translate(exactPlainWins, "「！！待って・・・・・・！！」") == "「！！住手……！！」")

        let sokuonConflict = try provider([
            ("「！！待って……っ！！」", "「！！等等……！！」"),
            ("「！！待って……！！」", "「！！住手……！！」"),
            ("「！！待って…………！！」", "「！！快停下……！！」"),
        ])
        #expect(try translate(sokuonConflict, "「！！待って・・・・・・！！」").hasPrefix(miss))

        // 2) 省略号长度碰撞时，无连续锚点必须拦截；连续两条锚点后可用上下文窗口（8 行内）消歧
        var ctxRows: [(String, String)] = [
            ("场景一甲句测试文本。", "甲1"),
            ("场景一乙句测试文本。", "乙1"),
            ("「…………うるさい」", "「…………吵死了」"),
        ]
        for i in 1...10 {
            ctxRows.append(("隔断场景填充句第\(i)条。", "隔\(i)"))
        }
        ctxRows.append(("「……うるさい」", "「……烦死了」"))
        let ctxProvider = try provider(ctxRows)
        #expect(try translate(ctxProvider, "「…・・・・うるさい」").hasPrefix(miss))
        #expect(try translate(ctxProvider, "场景一甲句测试文本。") == "甲1")
        #expect(try translate(ctxProvider, "场景一乙句测试文本。") == "乙1")
        #expect(try translate(ctxProvider, "「…・・・・うるさい」") == "「…………吵死了」")
    }

    @Test func emDashEqualsAngleBracketsSplitAndWrappedClosingQuoteMatchSafely() throws {
        let p = try provider([
            ("――彼女に≪スイートクラウン≫になって欲しいと願ってしまうから。", "——就会忍不住希望她变成≪甜心小丑≫。"),
            ("――全てが彼を生み出した≪創造主≫の手のひらの上。", "——一切都在创造出他的≪创造主≫掌心里。"),
            ("――姉弟。", "——姐弟。"),
            ("だが、それは使えなかった。", "但是，那个不能用。"),
            ("だって彼が求めているのは私ではない。", "因为他想要的并不是我。"),
            ("……≪スイートクラウン≫なのだから。", "……是≪甜心小丑≫啊。"),
            ("「誠丞が事実をねじ曲げて柘榴に吹き込んだことを怒っているんだ！俺は何も悪くないから喧嘩じゃない！！」", "「我是在气诚丞歪曲事实跟柘榴乱说！我什么都没做错，所以不是吵架！！」"),
        ])
        #expect(try translate(p, "一彼女にくスイートクラウン＞になって欲しいと願っ\nてしまうから。") == "——就会忍不住希望她变成≪甜心小丑≫。")
        #expect(try translate(p, "＝全てが彼を生み出したく創造主＞の手のひらの上。") == "——一切都在创造出他的≪创造主≫掌心里。")
        #expect(try translate(p, "一姉弟。だが、それは使えなかった。") == "——姐弟。但是，那个不能用。")
        #expect(try translate(p, "だって彼が求めているのは私ではない。・・・・・・＜スイー\nトクラウン＞なのだから。") == "因为他想要的并不是我。……是≪甜心小丑≫啊。")
        // 尾引号独立折行被漏 + 1 个形近字误读（柘→拓）
        #expect(try translate(p, "「誠丞が事実をねじ曲げて拓榴に吹き込んだことを怒っ\nているんだ！俺は何も悪くないから喧嘩じゃない！！") == "「我是在气诚丞歪曲事实跟柘榴乱说！我什么都没做错，所以不是吵架！！」")

        // 反例：不相邻的拼接必须拦截；未闭合的半截打字句必须拦截
        #expect(try translate(p, "――姉弟。だって彼が求めているのは私ではない。").contains(miss))
        #expect(try translate(p, "「誠丞が事実をねじ曲げて拓榴に吹き込んだことを").hasPrefix(miss))
        #expect(!p.isCompleteExactHit("「誠丞が事実をねじ曲げて拓榴に吹き込んだことを怒っているんだ！俺は何も悪くないから喧嘩じゃない！！"))
    }
}
