import Foundation

/// 预翻译字幕简繁输出模式。
enum LunaSubtitleScript: String, CaseIterable, Sendable {
    /// 跟随「译文语言」设置：选「中文(繁體)」时自动转繁体，否则保持库内原样
    case followTargetLanguage = "follow"
    /// 始终保持预翻译库原文不变
    case original = "original"
    /// 始终将预翻译译文及中文提示标记转为繁体中文
    case traditional = "traditional"
}

/// 本机离线简转繁工具：先做高频语境/常用词修正，再用系统 ICU `Hans-Hant` 全量转换。
/// 严格只转中文译文与提示标记，不改动未命中段落中的日文原文。
enum ChineseScriptConverter {
    private static let hansToHant = StringTransform(rawValue: "Hans-Hant")

    /// ICU 按字转换容易分歧的高频一对多简繁词与台湾常见用语；用私用区占位符保护已确定词，避免二次误转。
    private static let phraseOverrides: [(from: String, to: String)] = [
        // 标记与高频固定词
        ("［预翻译未命中］", "［預翻譯未命中］"),
        ("［原文前缀］", "［原文前綴］"),
        ("［机翻兜底］", "［機翻兜底］"),
        // 后 → 后 / 後
        ("皇后", "皇后"), ("太后", "太后"), ("王后", "王后"), ("天后", "天后"), ("后宫", "後宮"),
        ("以后", "以後"), ("之后", "之後"), ("然后", "然後"), ("最后", "最後"), ("背后", "背後"),
        ("后面", "後面"), ("后来", "後來"), ("后果", "後果"), ("后悔", "後悔"), ("后退", "後退"),
        ("后续", "後續"), ("后辈", "後輩"), ("午后", "午後"), ("事后", "事後"), ("身后", "身後"),
        ("以后", "以後"), ("先后", "先後"), ("前后", "前後"), ("今后", "今後"), ("随后", "隨後"),
        // 发 → 發 / 髮
        ("头发", "頭髮"), ("长发", "長髮"), ("短发", "短髮"), ("白发", "白髮"), ("黑发", "黑髮"),
        ("金发", "金髮"), ("银发", "銀髮"), ("红发", "紅髮"), ("发丝", "髮絲"), ("发型", "髮型"),
        ("发梢", "髮梢"), ("发夹", "髮夾"), ("理发", "理髮"), ("假发", "假髮"), ("卷发", "捲髮"),
        ("发现", "發現"), ("发生", "發生"), ("发出", "發出"), ("发动", "發動"), ("发觉", "發覺"),
        ("发抖", "發抖"), ("发呆", "發呆"), ("发烧", "發燒"), ("发火", "發火"), ("发展", "發展"),
        // 里 → 里 / 裡
        ("里面", "裡面"), ("这里", "這裡"), ("那里", "那裡"), ("哪里", "哪裡"), ("心里", "心裡"),
        ("手里", "手裡"), ("眼里", "眼裡"), ("嘴里", "嘴裡"), ("梦里", "夢裡"), ("家里", "家裡"),
        ("屋里", "屋裡"), ("怀里", "懷裡"), ("夜里", "夜裡"), ("暗里", "暗裡"), ("平日里", "平日裡"),
        ("公里", "公里"), ("英里", "英里"), ("里程", "里程"),
        // 面 → 面 / 麵
        ("面包", "麵包"), ("面条", "麵條"), ("拉面", "拉麵"), ("面粉", "麵粉"), ("泡面", "泡麵"),
        // 干 → 干 / 乾 / 幹
        ("干什么", "幹什麼"), ("干嘛", "幹嘛"), ("干活", "幹活"), ("干部", "幹部"), ("能干", "能幹"),
        ("干净", "乾淨"), ("干燥", "乾燥"), ("饼干", "餅乾"), ("干杯", "乾杯"), ("干涸", "乾涸"),
        // 复 / 钟 / 准 / 系 / 游 / 历 / 台 / 么 / 范 / 只 / 冲
        ("回复", "回覆"), ("复仇", "復仇"), ("复活", "復活"), ("复杂", "複雜"), ("重复", "重複"),
        ("钟表", "鐘錶"), ("手表", "手錶"), ("表白", "表白"), ("表情", "表情"),
        ("准备", "準備"), ("准确", "準確"), ("标准", "標準"),
        ("关系", "關係"), ("联系", "聯繫"), ("系统", "系統"),
        ("游戏", "遊戲"), ("游泳", "游泳"), ("游览", "遊覽"),
        ("历史", "歷史"), ("日历", "日曆"), ("经历", "經歷"),
        ("怎么", "怎麼"), ("什么", "什麼"), ("那么", "那麼"), ("这么", "這麼"), ("多么", "多麼"),
        ("一只", "一隻"), ("两只", "兩隻"), ("只是", "只是"), ("只有", "只有"), ("只要", "只要"),
        ("软件", "軟體"), ("硬件", "硬體"), ("鼠标", "滑鼠"), ("信息", "資訊"), ("视频", "影片"), ("网络", "網路"),
    ]

    /// 将中文字符串转换为繁体中文。
    nonisolated static func toTraditional(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var working = text
        var tokens: [(placeholder: String, replacement: String)] = []
        var tokenIndex = 0

        for pair in phraseOverrides where working.contains(pair.from) {
            let placeholder = "\u{E000}\(tokenIndex)\u{E001}"
            tokenIndex += 1
            working = working.replacingOccurrences(of: pair.from, with: placeholder)
            tokens.append((placeholder, pair.to))
        }

        var converted = working.applyingTransform(hansToHant, reverse: false) ?? working
        for token in tokens {
            converted = converted.replacingOccurrences(of: token.placeholder, with: token.replacement)
        }
        return converted
    }

    /// 格式化预翻译字幕最终显示文本：
    /// - 命中译文：全部转为繁体；
    /// - 未命中段（`［预翻译未命中］\n<日文>`）：仅转标记，原样保留日文；
    /// - 原文前缀段（`［原文前缀］\n<日文>`）：仅转标记，原样保留日文；
    /// - 机翻兜底段（`［机翻兜底］\n<中文>`）：标记与译文一并转繁体。
    nonisolated static func formatLunaDisplayText(_ text: String, traditional: Bool) -> String {
        guard traditional, !text.isEmpty else { return text }
        let missPrefix = "［预翻译未命中］\n"
        let origPrefix = "［原文前缀］\n"
        let fallbackPrefix = "［机翻兜底］\n"

        return text.components(separatedBy: "\n\n").map { segment in
            if segment.hasPrefix(missPrefix) {
                return "［預翻譯未命中］\n" + String(segment.dropFirst(missPrefix.count))
            }
            if segment.hasPrefix(origPrefix) {
                return "［原文前綴］\n" + String(segment.dropFirst(origPrefix.count))
            }
            if segment.hasPrefix(fallbackPrefix) {
                return "［機翻兜底］\n" + toTraditional(String(segment.dropFirst(fallbackPrefix.count)))
            }
            return toTraditional(segment)
        }.joined(separator: "\n\n")
    }
}
