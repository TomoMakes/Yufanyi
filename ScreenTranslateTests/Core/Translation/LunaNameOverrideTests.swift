import Foundation
import Testing
@testable import ScreenTranslate

/// 主角改名自动识别、单格学习、手动对照与防误伤正反测试用例。
@Suite struct LunaNameOverrideTests {
    private let miss = "［预翻译未命中］"

    private let baseRows: [(String, String)] = [
        ("「アリス、こっちに来て。」", "「爱丽丝，过来这边。」"),
        ("「アリス、おはようございます！」", "「爱丽丝，早上好！」"),
        ("「アリスならきっと大丈夫だよ。」", "「如果是爱丽丝的话一定没问题的。」"),
        ("「アリス、また会えたね。」", "「亚莉丝，又见面了呢。」"),
        ("「アリス！」", "「爱丽丝！」"),
        ("「アリス、アリス、起きて！」", "「爱丽丝、爱丽丝，快醒醒！」"),
        ("「星野市香さん、こちらへどうぞ。」", "「星野市香小姐，请往这边走。」"),
        ("「市香、ありがとう。」", "「市香，谢谢你。」"),
        ("「星野さん、お疲れ様でした。」", "「星野小姐，辛苦了。」"),
        ("「[name]、準備はいい？」", "「[name]，准备好了吗？」"),
        ("「今日はいい天気だね。」", "「今天天气真好呢。」"),
        ("「赤い花が綺麗に咲いている。」", "「红色的花开得很漂亮。」"),
        ("「赤い月が綺麗に光っている。」", "「红色的月亮照得很漂亮。」"),
        ("「別の話題にしようか。」", "「换个话题吧。」"),
        ("「そろそろ出発する時間だ。」", "「差不多该出发了。」"),
    ]

    private func makeProvider(
        extra: [(String, String)] = [],
        overrides: [LunaPretranslationProvider.NameOverride] = [],
        ignored: Set<String> = []
    ) throws -> LunaPretranslationProvider {
        LunaPretranslationProvider(
            path: try LunaTestDatabase.make(baseRows + extra),
            nameOverrides: overrides,
            ignoredNameSuggestions: ignored
        )
    }

    // MARK: - 1. 已确认对照：精准命中、多译名替换、姓+名长词优先、AUTO 秒出

    @Test func resolvedOverrideMatchesAndReplacesMultipleTranslationNames() throws {
        let override = LunaPretranslationProvider.NameOverride(
            customName: "美咲",
            originalName: "アリス",
            originalTranslationName: "爱丽丝, 亚莉丝",
            customTranslationName: "美咲"
        )
        let p = try makeProvider(overrides: [override])

        #expect(try p.translate(text: "「美咲、こっちに来て。」", lineAlternates: [:]) == "「美咲，过来这边。」")
        #expect(try p.translate(text: "「美咲、また会えたね。」", lineAlternates: [:]) == "「美咲，又见面了呢。」")
        #expect(try p.translate(text: "「美咲！」", lineAlternates: [:]) == "「美咲！」")
        #expect(try p.translate(text: "「美咲、美咲、起きて！」", lineAlternates: [:]) == "「美咲、美咲，快醒醒！」")
        // AUTO 秒出通道也能命中改名句
        #expect(p.isCompleteExactHit("「美咲、こっちに来て。」"))
    }

    @Test func familyAndGivenNamesWorkTogetherAndSupportPlaceholderDB() throws {
        let overrides = [
            LunaPretranslationProvider.NameOverride(
                customName: "白石",
                originalName: "星野",
                originalTranslationName: "星野",
                customTranslationName: "白石"
            ),
            LunaPretranslationProvider.NameOverride(
                customName: "結衣",
                originalName: "市香",
                originalTranslationName: "市香",
                customTranslationName: "结衣"
            ),
            LunaPretranslationProvider.NameOverride(
                customName: "さくら",
                originalName: "[name]",
                originalTranslationName: "[name]",
                customTranslationName: "小樱"
            ),
        ]
        let p = try makeProvider(overrides: overrides)

        #expect(try p.translate(text: "「白石結衣さん、こちらへどうぞ。」", lineAlternates: [:]) == "「白石结衣小姐，请往这边走。」")
        #expect(try p.translate(text: "「結衣、ありがとう。」", lineAlternates: [:]) == "「结衣，谢谢你。」")
        #expect(try p.translate(text: "「白石さん、お疲れ様でした。」", lineAlternates: [:]) == "「白石小姐，辛苦了。」")
        #expect(try p.translate(text: "「さくら、準備はいい？」", lineAlternates: [:]) == "「小樱，准备好了吗？」")
    }

    // MARK: - 2. 防误伤反例：原样优先 + 单字新名不走模糊猜词

    @Test func exactOriginalLineWinsEvenWhenCustomNameIsACommonWord() throws {
        // 玩家给女主起名叫「花」，普通台词「赤い花が綺麗に咲いている。」原样就在库里，绝不能被改坏
        let override = LunaPretranslationProvider.NameOverride(
            customName: "花",
            originalName: "月",
            originalTranslationName: "月",
            customTranslationName: "花"
        )
        let p = try makeProvider(overrides: [override])

        #expect(try p.translate(text: "「赤い花が綺麗に咲いている。」", lineAlternates: [:]) == "「红色的花开得很漂亮。」")
        // 而确实改名且原样不在库里的句子，严格对上时仍可命中
        #expect(try p.translate(text: "「赤い花が綺麗に光っている。」", lineAlternates: [:]) == "「红色的花亮照得很漂亮。」"
            || (try p.translate(text: "「赤い花が綺麗に光っている。」", lineAlternates: [:])) == "「红色的花照得很漂亮。」")
    }

    @Test func singleCharCustomNameBlocksFuzzyGuessing() throws {
        let override = LunaPretranslationProvider.NameOverride(
            customName: "花",
            originalName: "アリス",
            originalTranslationName: "爱丽丝",
            customTranslationName: "花"
        )
        let p = try makeProvider(
            extra: [("「アリス、今日の放課後に図書館で一緒に勉強しようよ。」", "「爱丽丝，今天放学后一起在图书馆学习吧。」")],
            overrides: [override]
        )
        // 单字新名若还叠加了其他 OCR 错字（需要靠 fuzzy），宁可不配也不乱猜
        let distorted = "「花、今日の放課後に図書舘で一緒に勉強しようよ！」"
        #expect(try p.translate(text: distorted, lineAlternates: [:]).hasPrefix(miss))
    }

    // MARK: - 3. 只填 1 格自动学习原名与译文名（正例 + 反例）

    @Test func singleFieldCustomNameAutoLearnsOnFirstSubstantialLine() throws {
        let pending = LunaPretranslationProvider.NameOverride(customName: "美咲")
        let p = try makeProvider(overrides: [pending])
        var learned: [LunaPretranslationProvider.NameOverride] = []
        p.onAutoLearnedOverride = { learned.append($0) }

        // 第一句是超短句「美咲！」：上下文不够，不能乱学
        #expect(try p.translate(text: "「美咲！」", lineAlternates: [:]).hasPrefix(miss))
        #expect(learned.isEmpty)

        // 遇到第一句有足够上下文的台词：当场锁定原名 アリス、推断出原中文名 爱丽丝、汉字名自动填 美咲
        let hit = try p.translate(text: "「美咲、おはようございます！」", lineAlternates: [:])
        #expect(hit == "「美咲，早上好！」")
        #expect(learned.count == 1)
        #expect(learned.first?.originalName == "アリス")
        #expect(learned.first?.originalTranslationName == "爱丽丝")
        #expect(learned.first?.customTranslationName == "美咲")

        // 锁定之后，连超短句「美咲！」也能立刻命中
        #expect(try p.translate(text: "「美咲！」", lineAlternates: [:]) == "「美咲！」")
    }

    @Test func singleFieldAutoLearnRefusesAmbiguousDatabaseSkeleton() throws {
        let pending = LunaPretranslationProvider.NameOverride(customName: "美咲")
        let p = try makeProvider(
            extra: [
                ("「健太、それ取ってくれる？」", "「健太，能帮我拿一下那个吗？」"),
                ("「蓮司、それ取ってくれる？」", "「莲司，能帮我拿一下那个吗？」"),
            ],
            overrides: [pending]
        )
        var learned: [LunaPretranslationProvider.NameOverride] = []
        p.onAutoLearnedOverride = { learned.append($0) }

        // 库里有两个不同的人名都能填进同一骨架：必须拒绝猜测
        #expect(try p.translate(text: "「美咲、それ取ってくれる？」", lineAlternates: [:]).hasPrefix(miss))
        #expect(learned.isEmpty)
    }

    // MARK: - 4. 零配置全自动检测与防误报

    @Test func zeroConfigDetectsRenameAfterTwoDistinctLinesAndInfersChineseName() throws {
        let p = try makeProvider()
        var suggestions: [LunaPretranslationProvider.NameSuggestion] = []
        p.onNameSuggestion = { suggestions.append($0) }

        // 第 1 句未命中：只累积证据，不弹打扰
        #expect(try p.translate(text: "「美咲、こっちに来て。」", lineAlternates: [:]).hasPrefix(miss))
        #expect(suggestions.isEmpty)

        // 重复同一句也不算第二条独立证据
        #expect(try p.translate(text: "「美咲、こっちに来て。」", lineAlternates: [:]).hasPrefix(miss))
        #expect(suggestions.isEmpty)

        // 第 2 句不同台词同样是 アリス → 美咲：触发一键确认建议
        #expect(try p.translate(text: "「美咲、おはようございます！」", lineAlternates: [:]).hasPrefix(miss))
        #expect(suggestions.count == 1)
        #expect(suggestions.first?.originalName == "アリス")
        #expect(suggestions.first?.customName == "美咲")
        #expect(suggestions.first?.originalTranslationName == "爱丽丝")
        #expect(suggestions.first?.customTranslationName == "美咲")

        // 已经提示过的不再重复弹
        #expect(try p.translate(text: "「美咲ならきっと大丈夫だよ。」", lineAlternates: [:]).hasPrefix(miss))
        #expect(suggestions.count == 1)
    }

    @Test func ignoredSuggestionNeverTriggersAgain() throws {
        let ignoredKey = LunaPretranslationProvider.suggestionKey(original: "アリス", custom: "美咲")
        let p = try makeProvider(ignored: [ignoredKey])
        var suggestions: [LunaPretranslationProvider.NameSuggestion] = []
        p.onNameSuggestion = { suggestions.append($0) }

        _ = try p.translate(text: "「美咲、こっちに来て。」", lineAlternates: [:])
        _ = try p.translate(text: "「美咲、おはようございます！」", lineAlternates: [:])
        _ = try p.translate(text: "「美咲ならきっと大丈夫だよ。」", lineAlternates: [:])
        #expect(suggestions.isEmpty)
    }

    // MARK: - 5. 搜索样例与库持久化向后兼容

    @Test func searchSamplesReturnsMatchingRows() throws {
        let path = try LunaTestDatabase.make(baseRows)
        let samples = LunaPretranslationProvider.searchSamples(at: path, query: "アリス", limit: 3)
        #expect(samples.count == 3)
        #expect(samples.allSatisfy { $0.source.contains("アリス") })
    }

    @MainActor
    @Test func libraryStoreDecodesLegacyJSONAndPersistsNameOverrides() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("LunaNameStoreTest-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbPath = try LunaTestDatabase.make(baseRows)
        let suiteName = "LunaNameStoreTest-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // 模拟老版本保存的 JSON（没有 nameOverrides 和 ignoredNameSuggestions 字段）
        let copiedFile = "legacy.sqlite"
        try FileManager.default.copyItem(
            at: URL(fileURLWithPath: dbPath),
            to: tempDir.appendingPathComponent(copiedFile)
        )
        let legacyJSON = #"[{"id":"lib-1","name":"旧库","fileName":"legacy.sqlite"}]"#.data(using: .utf8)!
        defaults.set(legacyJSON, forKey: LunaLibraryStore.listKey)
        defaults.set("lib-1", forKey: LunaLibraryStore.activeKey)

        let store = LunaLibraryStore(directory: tempDir, defaults: defaults)
        #expect(store.libraries.count == 1)
        #expect(store.libraries[0].nameOverrides.isEmpty)
        #expect(store.libraries[0].ignoredNameSuggestions.isEmpty)

        let override = LunaPretranslationProvider.NameOverride(
            customName: "美咲",
            originalName: "アリス",
            originalTranslationName: "爱丽丝",
            customTranslationName: "美咲"
        )
        store.upsertNameOverride(for: "lib-1", override)
        store.ignoreNameSuggestion(for: "lib-1", original: "星野", custom: "佐藤")

        // 重新加载验证持久化
        let reloaded = LunaLibraryStore(directory: tempDir, defaults: defaults)
        #expect(reloaded.libraries[0].nameOverrides.count == 1)
        #expect(reloaded.libraries[0].nameOverrides[0].customName == "美咲")
        #expect(reloaded.libraries[0].ignoredNameSuggestions.count == 1)
    }

    // MARK: - 6. 单字原名（如「雛 → 雏」）自动推断 + 方案 B 假名改中文字幕正反测试

    @Test func singleCharProtagonistAutoInfersChineseNameAndSupportsKanaCustomSubtitle() throws {
        let hinaRows: [(String, String)] = [
            ("「雛？大丈夫か？またぼんやりしてるけど」", "「雏？没事吧？又在发呆了」"),
            ("「……雛、起きてるか？」", "「……雏，还醒着吗？」"),
            ("「おやすみ、雛……」", "「晚安，雏……」"),
            ("「雛、もう昼飯食べ終わったか？」", "「雏，午饭吃完了吗？」"),
        ]
        // 方案 B 典型场景：游戏里只能输假名「ユキ」，用户在「改字幕名」单框填了「小雪」（原中文名留空由后台自动推断）
        let pendingKana = LunaPretranslationProvider.NameOverride(
            customName: "ユキ",
            customTranslationName: "小雪"
        )
        let p = try makeProvider(extra: hinaRows, overrides: [pendingKana])
        var learned: [LunaPretranslationProvider.NameOverride] = []
        p.onAutoLearnedOverride = { learned.append($0) }

        let hit = try p.translate(text: "「ユキ？大丈夫か？またぼんやりしてるけど」", lineAlternates: [:])
        #expect(hit == "「小雪？没事吧？又在发呆了」")
        #expect(learned.count == 1)
        #expect(learned.first?.originalName == "雛")
        #expect(learned.first?.originalTranslationName == "雏")
        #expect(learned.first?.customTranslationName == "小雪")

        // 旧记录（originalTranslationName 为空）在用户在方案 B 单框填入「小雪」后也能实时动态推断出「雏」并替换
        let legacyResolved = LunaPretranslationProvider.NameOverride(
            customName: "ユキ",
            originalName: "雛",
            originalTranslationName: "",
            customTranslationName: "小雪"
        )
        let p2 = try makeProvider(extra: hinaRows, overrides: [legacyResolved])
        #expect(try p2.translate(text: "「……ユキ、起きてるか？」", lineAlternates: [:]) == "「……小雪，还醒着吗？」")
    }

    @Test func singleCharInferenceRejectsCharacterCommonInBackgroundLines() throws {
        // 反例：含原名「葵」的句子在译文中省略了称呼，仅共现了普通单字「茶」（无重复双字词，且背景句也出现「茶」）
        let noisyRows: [(String, String)] = [
            ("「葵、緑茶にする？冷たいのもあるよ。」", "「来杯绿茶吗？冰镇款很清爽。」"),
            ("「葵、紅茶がいい？砂糖も入れようか。」", "「或者红茶更好？加点方糖吧。」"),
            ("「葵、麦茶もあるけどどっちにする？」", "「至于麦茶你想选哪一种呢？」"),
            ("「食後の熱いお茶はやっぱり最高だね。」", "「饭后喝口热茶果然最舒服。」"),
        ]
        let pending = LunaPretranslationProvider.NameOverride(
            customName: "ユキ",
            customTranslationName: "小雪"
        )
        let p = try makeProvider(extra: noisyRows, overrides: [pending])
        var learned: [LunaPretranslationProvider.NameOverride] = []
        p.onAutoLearnedOverride = { learned.append($0) }

        let hit = try p.translate(text: "「ユキ、緑茶にする？冷たいのもあるよ。」", lineAlternates: [:])
        // 绝不能把背景里也出现的普通单字「茶」误当成主角原中文名替换成「来杯绿小雪吗？」
        #expect(hit == "「来杯绿茶吗？冰镇款很清爽。」")
        #expect(learned.first?.originalName == "葵")
        #expect(learned.first?.originalTranslationName == "")
    }
}
