import Foundation

/// 앱 전체 UI 문자열의 영어/한국어 로컬라이제이션.
/// UserDefaults에서 직접 읽어 nonisolated 컨텍스트(Error enum 등)에서도 안전하게 사용.
nonisolated enum L10n {
    private static var lang: String {
        UserDefaults.standard.string(forKey: "com.screentranslate.appLanguage") ?? defaultLanguage
    }

    /// 没选过界面语言时：系统是繁体中文（台湾、香港、澳门）就用繁体，其他一律简体（2026-11-09 定）
    static var defaultLanguage: String { defaultLanguage(for: Locale.preferredLanguages) }

    static func defaultLanguage(for preferred: [String]) -> String {
        guard let first = preferred.first?.lowercased() else { return "zh-Hans" }
        let traditional = ["zh-hant", "zh-tw", "zh-hk", "zh-mo"]
        return traditional.contains { first.hasPrefix($0) } ? "zh-Hant" : "zh-Hans"
    }

    /// tw：繁体（台湾用语），由简体经 OpenCC s2twp 转换后人工修订
    private static func s(_ en: String, ko: String, zh: String, tw: String) -> String {
        switch lang {
        case "zh-Hans": zh
        case "zh-Hant": tw
        case "ko": ko
        default: en
        }
    }

    // MARK: - Menu Bar

    static var translate: String { s("Screen Translate", ko: "화면 캡처 번역", zh: "截图翻译", tw: "截圖翻譯") }
    static var recentTranslations: String { s("Recent Translations", ko: "최근 번역", zh: "最近翻译", tw: "最近翻譯") }
    static var noHistory: String { s("No history", ko: "히스토리 없음", zh: "暂无记录", tw: "暫無記錄") }
    static var showAll: String { s("Show All...", ko: "모두 보기...", zh: "查看全部…", tw: "檢視全部…") }
    static var aboutApp: String { s("About 预翻译 for Mac", ko: "预翻译 for Mac 정보", zh: "关于 预翻译 for Mac", tw: "關於 预翻译 for Mac") }
    static var settingsMenu: String { s("Settings...", ko: "설정...", zh: "设置…", tw: "設定…") }
    static var settingsWindowTitle: String { s("Settings", ko: "설정", zh: "设置", tw: "設定") }
    static var checkForUpdates: String { s("Check for Updates...", ko: "업데이트 확인...", zh: "检查更新…", tw: "檢查更新…") }
    static var quit: String { s("Quit", ko: "종료", zh: "退出", tw: "結束") }

    // MARK: - Popup

    static var recognizing: String { s("Recognizing...", ko: "인식 중...", zh: "正在识别…", tw: "正在識別…") }
    static var translating: String { s("Translating...", ko: "번역 중...", zh: "正在翻译…", tw: "正在翻譯…") }
    static var showOriginal: String { s("Show Original", ko: "원문 보기", zh: "显示原文", tw: "顯示原文") }
    static var copied: String { s("Copied", ko: "복사됨", zh: "已复制", tw: "已複製") }
    static var copy: String { s("Copy", ko: "복사", zh: "复制", tw: "複製") }
    static var close: String { s("Close", ko: "닫기", zh: "关闭", tw: "關閉") }
    static var lowConfidence: String { s("Low recognition confidence", ko: "인식 정확도가 낮습니다", zh: "文字识别可信度较低", tw: "文字識別可信度較低") }
    static var translationSuperseded: String { s("Cancelled because another translation started.", ko: "다른 번역이 시작되어 취소되었습니다.", zh: "已取消：另一项翻译已开始。", tw: "已取消：另一項翻譯已開始。") }
    static var translationTimedOut: String { s("Translation timed out. Please try again.", ko: "번역 응답이 없어 시간이 초과되었습니다. 다시 시도해주세요.", zh: "翻译超时，请重试。", tw: "翻譯逾時，請重試。") }
    static var apiKeySaveFailed: String { s("Couldn't save the API key to Keychain. Unlock your keychain and try again.", ko: "API 키를 키체인에 저장하지 못했습니다. 키체인 잠금을 해제한 뒤 다시 시도해주세요.", zh: "无法将 API 密钥保存到钥匙串，请解锁钥匙串后重试。", tw: "無法將 API 金鑰儲存到鑰匙圈，請解鎖鑰匙圈後重試。") }
    static var historyNotPersisted: String { s("History can't be saved right now. Translations will be lost when the app quits.", ko: "지금은 히스토리를 저장할 수 없습니다. 앱을 종료하면 번역 기록이 사라집니다.", zh: "暂时无法保存历史记录，退出应用后本次翻译记录将丢失。", tw: "暫時無法儲存歷史記錄，結束 App 後本次翻譯記錄將丟失。") }
    static var originalText: String { s("Original", ko: "원문", zh: "原文", tw: "原文") }

    // MARK: - Quick Translate

    static var quickTranslate: String { s("Quick Translate", ko: "빠른 번역", zh: "快速翻译", tw: "快速翻譯") }
    static var quickTranslateShortcut: String { s("Quick Translate Shortcut", ko: "빠른 번역 단축키", zh: "快速翻译快捷键", tw: "快速翻譯快捷鍵") }
    static var quickTranslateShortcutHelp: String { s("Open a mini translation panel to type and translate text", ko: "텍스트를 입력하여 번역하는 미니 패널을 엽니다", zh: "打开小窗口，输入文字进行翻译", tw: "開啟小視窗，輸入文字進行翻譯") }
    static var inputPlaceholder: String { s("Type text to translate...", ko: "번역할 텍스트를 입력하세요...", zh: "输入要翻译的文字…", tw: "輸入要翻譯的文字…") }
    static var resultPlaceholder: String { s("Translation will appear here", ko: "번역 결과가 여기에 표시됩니다", zh: "译文将在这里显示", tw: "譯文將在這裡顯示") }
    static var quickTranslateHint: String { s("ESC: close  ·  Enter: translate  ·  ⇧Enter: new line  ·  ⌘/: swap", ko: "ESC: 닫기  ·  Enter: 번역  ·  ⇧Enter: 줄바꿈  ·  ⌘/: 언어 전환", zh: "ESC：关闭 · Enter：翻译 · ⇧Enter：换行 · ⌘/：交换语言", tw: "ESC：關閉 · Enter：翻譯 · ⇧Enter：換行 · ⌘/：交換語言") }
    static var sourceLanguageSelect: String { s("Source language", ko: "소스 언어 선택", zh: "原文语言", tw: "原文語言") }
    static var targetLanguageSelect: String { s("Target language", ko: "번역 대상 언어 선택", zh: "译文语言", tw: "譯文語言") }
    static var doubleCopyShortcut: String { s("⌘C+C", ko: "⌘C+C", zh: "⌘C+C", tw: "⌘C+C") }
    static var doubleCopyHelp: String { s("Press ⌘C twice quickly to translate copied text", ko: "⌘C를 빠르게 두 번 눌러 복사된 텍스트를 번역합니다", zh: "快速按两次 ⌘C，翻译复制的文字", tw: "快速按兩次 ⌘C，翻譯複製的文字") }
    static var noClipboardText: String { s("No text in clipboard. Please copy text first.", ko: "클립보드에 텍스트가 없습니다. 먼저 텍스트를 복사해주세요.", zh: "剪贴板中没有文字，请先复制文字。", tw: "剪貼簿中沒有文字，請先複製文字。") }

    // MARK: - Settings

    static var generalSection: String { s("General", ko: "일반", zh: "通用", tw: "通用") }
    static var generalTab: String { s("Common", ko: "자주 쓰는 설정", zh: "常用", tw: "常用") }
    static var advancedTab: String { s("More", ko: "더보기", zh: "更多", tw: "更多") }
    static var subtitleAndControlsSection: String { s("Subtitles & Controls", ko: "자막 및 조작", zh: "字幕与操作", tw: "字幕與操作") }
    static var recognitionAndFallbackSection: String { s("Matching & Fallback", ko: "인식 및 대체 번역", zh: "识别与兜底", tw: "辨識與兜底") }
    static var missFeedbackSection: String { s("Missed Lines & Feedback", ko: "누락 기록 및 피드백", zh: "漏翻反馈", tw: "漏翻回報") }
    static var appAndMenuBarSection: String { s("App & Menu Bar", ko: "앱 및 메뉴바", zh: "应用与菜单栏", tw: "App 與選單列") }
    static var lunaLibraryShortHelp: String { s("Importing copies the file into the app, so you can move or delete the original.", ko: "가져올 때 앱 안으로 복사하므로 원본 파일은 자유롭게 옮길 수 있습니다.", zh: "导入会复制一份到 App 内，原文件可自由移动", tw: "匯入會複製一份到 App 內，原檔案可自由移動") }
    static var subtitleScriptTitle: String { s("Subtitle Script", ko: "자막 문자", zh: "字幕文字", tw: "字幕文字") }
    static var subtitleScriptShortDesc: String { s("Display only; never modifies your database file.", ko: "화면 표시만 바꾸며 데이터베이스 파일은 건드리지 않습니다.", zh: "只改显示，不改动词库文件", tw: "只改顯示，不改動詞庫檔案") }
    static var subtitleScriptHans: String { s("Simplified Chinese", ko: "중국어(간체)", zh: "简体中文", tw: "簡體中文") }
    static var subtitleScriptHant: String { s("Traditional Chinese", ko: "중국어(번체)", zh: "繁體中文", tw: "繁體中文") }
    static var engineSection: String { s("Translation Engine", ko: "번역 엔진", zh: "翻译引擎", tw: "翻譯引擎") }
    static var popupSection: String { s("Popup", ko: "팝업", zh: "字幕", tw: "字幕") }
    static var appSection: String { s("App", ko: "앱", zh: "应用", tw: "App") }
    static var otherSection: String { s("Other", ko: "기타", zh: "其他", tw: "其他") }
    static var appLanguageLabel: String { s("App Language", ko: "앱 언어", zh: "界面语言", tw: "介面語言") }
    static var translationSection: String { s("Translation", ko: "번역", zh: "翻译", tw: "翻譯") }
    static var sourceLanguageLabel: String { s("Source", ko: "원문", zh: "原文语言", tw: "原文語言") }
    static var autoDetect: String { s("Auto Detect", ko: "자동 감지", zh: "自动识别", tw: "自動識別") }
    static var targetLanguageLabel: String { s("Target", ko: "번역", zh: "译文语言", tw: "譯文語言") }
    static var ocrEngine: String { s("OCR Engine", ko: "OCR 엔진", zh: "文字识别引擎", tw: "文字識別引擎") }
    static var translationEngine: String { s("Translation Engine", ko: "번역 엔진", zh: "翻译引擎", tw: "翻譯引擎") }
    static var shortcutSection: String { s("Shortcut", ko: "단축키", zh: "快捷键", tw: "快捷鍵") }
    static var translationShortcut: String { s("Screen Translate Shortcut", ko: "화면 캡처 번역 단축키", zh: "截图翻译快捷键", tw: "截圖翻譯快捷鍵") }
    static var ocrEngineName: String { s("Apple Vision (Local)", ko: "Apple Vision (로컬)", zh: "Apple Vision（本地）", tw: "Apple Vision（本地）") }
    static var translationEngineName: String { s("Apple Translation (Local)", ko: "Apple Translation (로컬)", zh: "Apple 翻译（本地）", tw: "Apple 翻譯（本地）") }
    static var swapLanguages: String { s("Swap Languages", ko: "언어 교체", zh: "交换语言", tw: "交換語言") }
    static var launchAtLogin: String { s("Launch at Login", ko: "로그인 시 열기", zh: "登录时启动", tw: "登入時啟動") }
    static var languagePackNotInstalled: String { s("Language Pack Not Installed", ko: "언어팩 미설치", zh: "未安装语言包", tw: "未安裝語言包") }
    static var confirm: String { s("OK", ko: "확인", zh: "确定", tw: "確定") }
    static var download: String { s("Download", ko: "다운로드", zh: "下载", tw: "下載") }
    static var downloading: String { s("Downloading...", ko: "다운로드 중...", zh: "正在下载…", tw: "正在下載…") }
    static var downloadingHint: String { s("If a system popup appears, tap Download.\nIt may look frozen, but the download is in progress.\nThis can take a few minutes depending on your network.", ko: "시스템 팝업이 나타나면 다운로드를 눌러주세요.\n화면이 멈춘 것처럼 보일 수 있지만 정상적으로 진행 중입니다.\n네트워크 환경에 따라 몇 분 정도 걸릴 수 있습니다.", zh: "如果出现系统提示，请点击“下载”。\n下载期间界面可能暂时没有变化，请耐心等待。\n根据网络情况，可能需要几分钟。", tw: "如果出現系統提示，請點選「下載」。\n下載期間介面可能暫時沒有變化，請耐心等待。\n根據網路情況，可能需要幾分鐘。") }
    static var later: String { s("Later", ko: "나중에", zh: "稍后", tw: "稍後") }
    static var liveWaitingForText: String { s("Waiting for text…", ko: "자막을 기다리는 중…", zh: "等待文字出现…", tw: "等待文字出現…") }
    static var liveSourcePackMissing: String { s("This subtitle's language isn't downloaded yet. Download it in Settings → General to translate it live.", ko: "이 자막 언어의 언어팩이 아직 없습니다. 설정 → 일반에서 받으면 실시간으로 번역됩니다.", zh: "尚未下载这段字幕对应的语言包，请先到“设置 → 通用”中下载。", tw: "尚未下載這段字幕對應的語言包，請先到「設定 → 通用」中下載。") }
    static var liveToolbarLabel: String { s("LIVE · Drag to move", ko: "LIVE · 드래그해서 이동", zh: "实时翻译 · 拖动以移动", tw: "即時翻譯 · 拖移以移動") }
    static var liveResizeHelp: String { s("Drag to resize", ko: "드래그해서 크기 조절", zh: "拖动调整大小", tw: "拖移調整大小") }
    static var liveFullText: String { s("View full subtitle", ko: "전체 자막 보기", zh: "查看完整字幕", tw: "檢視完整字幕") }
    static var liveFullTextSnapshot: String { s("Subtitle snapshot", ko: "자막 스냅샷", zh: "当前字幕（快照）", tw: "目前字幕（快照）") }
    static var liveMoreText: String { s("More text · Move to the border and choose View full subtitle", ko: "더 보기 · 테두리에서 전체 자막 보기", zh: "还有内容 · 鼠标移到框边，点击“查看完整字幕”", tw: "還有內容 · 滑鼠移到框邊，點選「檢視完整字幕」") }
    static var stopLiveTranslation: String { s("Stop Live Translate", ko: "실시간 번역 중지", zh: "停止实时翻译", tw: "停止即時翻譯") }
    static var liveTranslateMenu: String { s("Live Translate", ko: "실시간 번역", zh: "实时翻译", tw: "即時翻譯") }
    static var liveTranslateFeature: String { s("Live Translate", ko: "실시간 번역", zh: "实时翻译", tw: "即時翻譯") }
    static var betaSection: String { s("Beta Features", ko: "베타 기능", zh: "测试功能", tw: "測試功能") }
    static var liveTranslateDesc: String { s("Keeps translating the text in an area you choose, like subtitles in a video. Uses Apple Translation only. Protected videos (such as Netflix) can't be captured. Uses more battery while running.", ko: "영상 자막처럼 고른 영역의 글자를 계속 번역합니다. Apple 번역만 쓰며, 넷플릭스 같은 보호된 영상은 캡처되지 않습니다. 켜 두는 동안 배터리를 더 씁니다.", zh: "持续识别并翻译框选区域内的文字。默认使用 Apple 翻译，也可在上方启用 Luna 预翻译库。无法截取 Netflix 等受保护的视频，运行时会增加耗电。", tw: "持續識別並翻譯框選區域內的文字。預設使用 Apple 翻譯，也可在上方啟用 Luna 預翻譯庫。無法擷取 Netflix 等受保護的影片，執行時會增加耗電。") }
    static var liveTranslateShortcut: String { s("Live Translate Shortcut", ko: "실시간 번역 단축키", zh: "实时翻译快捷键", tw: "即時翻譯快捷鍵") }
    static var backgroundNoticeTitle: String { s("预翻译 for Mac is running", ko: "预翻译 for Mac 실행 중", zh: "预翻译 for Mac 正在运行", tw: "预翻译 for Mac 正在執行") }
    static var backgroundNoticeBody: String { s("The menu bar icon is hidden. Use your shortcuts to translate, and open 预翻译 for Mac again to show Settings.", ko: "메뉴바 아이콘이 숨겨져 있습니다. 단축키로 번역하고, 설정은 预翻译 for Mac를 다시 열면 나타납니다.", zh: "菜单栏图标已隐藏。你仍可使用快捷键翻译，再次打开 预翻译 for Mac 即可进入设置。", tw: "選單列圖示已隱藏。你仍可使用快捷鍵翻譯，再次開啟 预翻译 for Mac 即可進入設定。") }
    static var showMenuBarIcon: String { s("Show Menu Bar Icon", ko: "메뉴바 아이콘 표시", zh: "显示菜单栏图标", tw: "顯示選單列圖示") }
    static var showMenuBarIconHelp: String { s("Show or hide the 预翻译 for Mac icon in the menu bar", ko: "메뉴바의 预翻译 for Mac 아이콘을 표시하거나 숨깁니다", zh: "显示或隐藏菜单栏中的 预翻译 for Mac 图标", tw: "顯示或隱藏選單列中的 预翻译 for Mac 圖示") }
    static var menuBarIconDesc: String { s("Shortcuts keep working when the icon is hidden.", ko: "아이콘을 숨겨도 단축키는 계속 작동합니다.", zh: "隐藏图标后，快捷键仍然可用。", tw: "隱藏圖示後，快捷鍵仍然可用。") }
    static var menuBarIconHiddenDesc: String { s("Hidden. Open 预翻译 for Mac again to come back here.", ko: "숨김 상태 · 预翻译 for Mac를 다시 열면 이 창이 열립니다.", zh: "图标已隐藏，再次打开 预翻译 for Mac 可返回此处。", tw: "圖示已隱藏，再次開啟 预翻译 for Mac 可返回此處。") }
    static var menuBarIconMissing: String { s("Icon not showing? Open Menu Bar Settings…", ko: "아이콘이 안 보이나요? 메뉴 막대 설정 열기…", zh: "找不到图标？打开菜单栏设置…", tw: "找不到圖示？開啟選單列設定…") }
    static var showHitRateInMenuBar: String { s("Show Hit Rate in Menu Bar", ko: "메뉴바에 적중률 표시", zh: "在菜单栏显示命中率", tw: "在選單列顯示命中率") }
    static var showHitRateInMenuBarDesc: String { s("While live translating, show how many lines the pre-translation database matched.", ko: "실시간 번역 중 사전 번역 적중률을 아이콘 옆에 표시합니다.", zh: "实时翻译时，在图标旁显示预翻译库命中了多少句。", tw: "即時翻譯時，在圖示旁顯示預翻譯庫命中了多少句。") }
    static var autoHideLiveBorder: String { s("Auto-hide selection border", ko: "Auto-hide selection border", zh: "自动隐藏框选边框", tw: "自動隱藏框選邊框") }
    static var autoHideLiveBorderDesc: String { s("Hide the region border during live translation; move the cursor near the edge to show it again.", ko: "Hide the region border during live translation; move the cursor near the edge to show it again.", zh: "实时翻译时隐藏青色框选边框，鼠标靠近边缘时再显示。", tw: "即時翻譯時隱藏青色框選邊框，滑鼠靠近邊緣時再顯示。") }
    static var coverOriginalText: String { s("Cover original text", ko: "원문 덮어 표시", zh: "译文盖住原文", tw: "譯文蓋住原文") }
    static var coverOriginalTextDesc: String { s("Cover each line of Japanese text in place without blocking artwork or clicks.", ko: "일본어 원문을 한 줄씩 덮어 자막을 표시하며 배경과 클릭을 방해하지 않습니다.", zh: "按原日文逐行盖住显示中文，不挡立绘和背景，也不影响点击推剧情。", tw: "按原日文逐行蓋住顯示中文，不擋立繪和背景，也不影響點擊推劇情。") }
    static var coverOriginalOpacity: String { s("Cover opacity", ko: "덮개 불투명도", zh: "遮罩不透明度", tw: "遮罩不透明度") }
    static var hitRateLowWarning: String { s("Low hit rate. You may have picked the wrong database.", ko: "적중률이 낮습니다. 데이터베이스를 잘못 골랐을 수 있습니다.", zh: "命中率低，可能选错了库", tw: "命中率低，可能選錯了庫") }
    // MARK: - 预翻译库（导入制）

    static var lunaLibrarySection: String { s("Pre-translation Databases", ko: "Pre-translation Databases", zh: "预翻译库 · 实时字幕", tw: "預翻譯庫 · 即時字幕") }
    static var lunaLibraryMenuSection: String { s("Pre-translation Database", ko: "Pre-translation Database", zh: "预翻译库", tw: "預翻譯庫") }
    static var lunaLibraryManage: String { s("Manage Databases…", ko: "Manage Databases…", zh: "管理预翻译库…", tw: "管理預翻譯庫…") }
    static var lunaUseToggle: String { s("Use Luna pre-translation database (no machine translation)", ko: "Use Luna pre-translation database (no machine translation)", zh: "使用 Luna 预翻译库（不用机器翻译）", tw: "使用 Luna 預翻譯庫（不用機器翻譯）") }
    static var lunaLibraryEmpty: String { s("No database imported yet", ko: "No database imported yet", zh: "还没有导入预翻译库", tw: "還沒有匯入預翻譯庫") }
    static var lunaLibraryImport: String { s("Import .sqlite…", ko: "Import .sqlite…", zh: "导入 .sqlite…", tw: "匯入 .sqlite…") }
    static var lunaLibraryImportPanel: String { s("Choose a LunaTranslator pre-translation SQLite database", ko: "Choose a LunaTranslator pre-translation SQLite database", zh: "选择 LunaTranslator 的预翻译 SQLite 数据库", tw: "選擇 LunaTranslator 的預翻譯 SQLite 資料庫") }
    static var lunaLibraryRemove: String { s("Remove", ko: "Remove", zh: "删除", tw: "刪除") }
    static var lunaLibraryUse: String { s("Use this database", ko: "Use this database", zh: "使用这个库", tw: "使用這個庫") }
    static func lunaLibraryLimitNote(_ n: Int) -> String { s("Up to \(n) databases for now. Remove one to import another.", ko: "Up to \(n) databases for now. Remove one to import another.", zh: "目前支持 \(n) 个库。要导入新的，先删掉一个。", tw: "目前支援 \(n) 個庫。要匯入新的，先刪掉一個。") }
    static var lunaLibraryHelp: String { s("Importing copies the file into the app, so you can move or delete the original. Removing only deletes the app's copy. Used by live translation only; unmatched lines show the original text instead of falling back to machine translation.", ko: "Importing copies the file into the app, so you can move or delete the original. Removing only deletes the app's copy. Used by live translation only; unmatched lines show the original text instead of falling back to machine translation.", zh: "导入时会复制一份到 App 里，原文件之后可以移走或删除；删除只删 App 里的这份。只作用于实时翻译，没匹配上的句子显示原文，不会偷偷改用机器翻译。", tw: "匯入時會複製一份到 App 裡，原檔案之後可以移走或刪除；刪除只刪 App 裡的這份。只作用於即時翻譯，沒匹配上的句子顯示原文，不會偷偷改用機器翻譯。") }
    static var lunaLookAlikeToggle: String { s("Tolerate look-alike characters", ko: "비슷한 글자 오인식 허용", zh: "形近字容错", tw: "形近字容錯") }
    static var lunaLookAlikeDesc: String { s("Auto-corrects single look-alike OCR misreads (e.g. 仁/化, っ/つ) or one missing character in long lines. Small chance of mismatch. Applies next time live translation starts.", ko: "비슷한 글자 오인식(예: 仁/化, っ/つ)이나 긴 문장의 한 글자 누락을 자동 보정합니다. 드물게 오매칭될 수 있으며, 다음 실시간 번역부터 적용됩니다.", zh: "认错个别形近字（如 仁/化、っ/つ）或长句少认一字时自动纠偏，极小概率会配错。下次开启实时翻译生效。", tw: "辨識錯個別形近字（如 仁/化、っ/つ）或長句少認一字時自動糾偏，極小機率會配錯。下次開啟即時翻譯生效。") }
    static var lunaFallbackToggle: String { s("Fallback to Apple Translation on miss", ko: "Fallback to Apple Translation on miss", zh: "未命中时用 Apple 翻译兜底", tw: "未命中時用 Apple 翻譯兜底") }
    static var lunaFallbackDesc: String { s("When a line isn't in the database, show local Apple Translation marked as fallback. Requires offline language packs.", ko: "데이터베이스에 없는 문장은 로컬 Apple 번역으로 임시 표시하며 대체 번역 표시가 붙습니다. 오프라인 언어팩이 필요합니다.", zh: "词库里查不到这句时，用本地 Apple 翻译临时顶上并标「［机翻兜底］」。需先下载离线语言包。", tw: "詞庫裡查不到這句時，用本地 Apple 翻譯臨時頂上並標「［機翻兜底］」。需先下載離線語言包。") }
    static var lunaFallbackPrefix: String { s("[Fallback]", ko: "[Fallback]", zh: "［机翻兜底］", tw: "［機翻兜底］") }
    static var lunaLibraryRemoveTitle: String { s("Remove this database?", ko: "Remove this database?", zh: "删除这个预翻译库？", tw: "刪除這個預翻譯庫？") }
    static func lunaLibraryRemoveMessage(_ name: String) -> String { s("“\(name)” will be removed from the app. Your original file is not affected.", ko: "“\(name)” will be removed from the app. Your original file is not affected.", zh: "将从 App 里删除「\(name)」，你原来的文件不受影响。", tw: "將從 App 裡刪除「\(name)」，你原來的檔案不受影響。") }
    static var lunaLibraryImportFailed: String { s("Couldn't import", ko: "Couldn't import", zh: "导入失败", tw: "匯入失敗") }
    static func lunaLibraryFull(_ n: Int) -> String { s("Up to \(n) databases for now. Remove one first.", ko: "Up to \(n) databases for now. Remove one first.", zh: "目前支持 \(n) 个库，请先删掉一个。", tw: "目前支援 \(n) 個庫，請先刪掉一個。") }
    static var lunaLibraryNotLuna: String { s("This file isn't a LunaTranslator pre-translation database.", ko: "This file isn't a LunaTranslator pre-translation database.", zh: "这个文件不是 LunaTranslator 的预翻译库。", tw: "這個檔案不是 LunaTranslator 的預翻譯庫。") }
    static func lunaLibraryCopyFailed(_ reason: String) -> String { s("Couldn't copy the file: \(reason)", ko: "Couldn't copy the file: \(reason)", zh: "复制文件失败：\(reason)", tw: "複製檔案失敗：\(reason)") }
    static var lunaLibraryMissing: String { s("Import a .sqlite database first from the menu bar or Settings.", ko: "Import a .sqlite database first from the menu bar or Settings.", zh: "请先在菜单栏或设置中导入 .sqlite 预翻译库", tw: "請先在選單列或設定中匯入 .sqlite 預翻譯庫") }

    static var lunaFileMissing: String { s("Pre-translation database not found. Please import it again.", ko: "Pre-translation database not found. Please import it again.", zh: "找不到预翻译库，请重新导入", tw: "找不到預翻譯庫，請重新匯入") }
    static func lunaOpenFailed(_ message: String) -> String { s("Couldn't open SQLite: \(message)", ko: "Couldn't open SQLite: \(message)", zh: "无法打开 SQLite：\(message)", tw: "無法開啟 SQLite：\(message)") }
    static var lunaNotStandard: String { s("Not a standard Luna pre-translation database: artificialtrans/source/machineTrans missing", ko: "Not a standard Luna pre-translation database: artificialtrans/source/machineTrans missing", zh: "这不是标准 Luna 预翻译库：缺少 artificialtrans/source/machineTrans", tw: "這不是標準 Luna 預翻譯庫：缺少 artificialtrans/source/machineTrans") }
    static var lunaNoRows: String { s("The database has no usable Japanese–Chinese entries.", ko: "The database has no usable Japanese–Chinese entries.", zh: "数据库中没有可用的日中对照记录", tw: "資料庫中沒有可用的日中對照記錄") }

    // MARK: - 主角改名自动识别与设置
    static var lunaNameButton: String { s("Protagonist Name", ko: "Protagonist Name", zh: "主角改名", tw: "主角改名") }
    static func lunaNameButtonWithCount(_ n: Int) -> String { s("Name (\(n))", ko: "Name (\(n))", zh: "主角改名 (\(n))", tw: "主角改名 (\(n))") }
    static var lunaNameSheetTitle: String { s("Protagonist Name", ko: "Protagonist Name", zh: "主角改名", tw: "主角改名") }
    static var lunaNameSheetIntro: String { s("Renamed lines are detected automatically in game. You can also add your new name below to match from the first line.", ko: "게임 중 개명된 대사가 나오면 자동으로 감지됩니다. 아래에 새 이름을 미리 입력해 첫 문장부터 맞출 수도 있습니다.", zh: "玩到叫主角名字的台词时会自动提示启用；也可以先填下面，从第一句就开始认。", tw: "玩到叫主角名字的台詞時會自動提示啟用；也可以先填下面，從第一句就開始認。") }
    static var lunaNameQuickPlaceholder: String { s("Your new name in the game (e.g. 美咲)", ko: "Your new name in the game (e.g. 美咲)", zh: "输入你在游戏里起的新名字（如 美咲）", tw: "輸入你在遊戲裡起的新名字（如 美咲）") }
    static var lunaNameQuickAdd: String { s("Add", ko: "Add", zh: "添加", tw: "新增") }
    static var lunaNameQuickHint: String { s("Add family and given names separately. The original name is detected automatically.", ko: "성과 이름을 모두 바꿨다면 각각 추가하세요. 원래 이름은 자동으로 인식됩니다.", zh: "姓和名都改了就分两条添加；原名会自动识别。", tw: "姓和名都改了就分兩條新增；原名會自動辨識。") }
    static var lunaNameEmpty: String { s("No renamed names yet. They will be prompted automatically in game.", ko: "아직 등록된 이름이 없습니다. 게임을 진행하면 자동으로 안내됩니다.", zh: "还没有改名记录，进游戏后会自动提示。", tw: "還沒有改名記錄，進遊戲後會自動提示。") }
    static var lunaNamePendingBadge: String { s("Auto-detect", ko: "자동 인식", zh: "待自动识别", tw: "待自動辨識") }
    static var lunaNameWaitingAutoLearn: String { s("Will fill in the original name on the first matching line", ko: "첫 번째 해당 대사가 나오면 원래 이름을 자동으로 채웁니다", zh: "进游戏遇到第一句带名字的台词后自动填上", tw: "進遊戲遇到第一句帶名字的台詞後自動填上") }
    static func lunaNameTransSummary(from: String, to: String) -> String { s("Subtitle: \(from) → \(to)", ko: "자막: \(from) → \(to)", zh: "字幕：\(from) → \(to)", tw: "字幕：\(from) → \(to)") }
    static func lunaNameTransTargetOnly(_ to: String) -> String { s("Subtitle: \(to)", ko: "자막: \(to)", zh: "字幕显示为：\(to)", tw: "字幕顯示為：\(to)") }
    static var lunaNameEditSubtitle: String { s("Subtitle Name", ko: "자막 이름", zh: "改字幕名", tw: "改字幕名") }
    static var lunaNameCollapse: String { s("Hide", ko: "접기", zh: "收起", tw: "收起") }
    static var lunaNameSubtitleShowAsLabel: String { s("Show in subtitle as", ko: "자막 표시 이름", zh: "中文字幕显示为", tw: "中文字幕顯示為") }
    static var lunaNameSubtitleShowAsPlaceholder: String { s("Leave blank to keep original", ko: "비워두면 원래 이름 유지", zh: "不填则保持原中文名", tw: "不填則保持原中文名") }
    static var lunaNameSubtitleEditHint: String { s("If the game only accepts kana (e.g. ユキ), set the Chinese name you want in subtitles here.", ko: "게임에서 가나(예: ユキ)만 입력될 때 자막에 표시할 이름을 지정할 수 있습니다.", zh: "游戏里只能输假名（如 ユキ）时，可以在这里改成你想看的中文字幕名。", tw: "遊戲裡只能輸假名（如 ユキ）時，可以在這裡改成你想看的中文字幕名。") }
    static var lunaNameDone: String { s("Done", ko: "Done", zh: "完成", tw: "完成") }
    static var lunaNameSuggestionTitle: String { s("Protagonist rename detected", ko: "Protagonist rename detected", zh: "检测到主角改名", tw: "偵測到主角改名") }
    static func lunaNameSuggestionBody(original: String, custom: String) -> String { s("“\(original)” → “\(custom)”", ko: "“\(original)” → “\(custom)”", zh: "「\(original)」→「\(custom)」", tw: "「\(original)」→「\(custom)」") }
    static var lunaNameSuggestionConfirm: String { s("Enable", ko: "Enable", zh: "确认启用", tw: "確認啟用") }
    static var lunaNameSuggestionIgnore: String { s("Ignore", ko: "Ignore", zh: "忽略", tw: "忽略") }

    // MARK: - 预翻译字幕简繁
    static var lunaSubtitleScriptLabel: String { s("Subtitle script", ko: "Subtitle script", zh: "预翻译字幕文字", tw: "預翻譯字幕文字") }
    static var lunaSubtitleScriptFollow: String { s("Follow target language", ko: "Follow target language", zh: "跟随译文语言", tw: "跟隨譯文語言") }
    static var lunaSubtitleScriptOriginal: String { s("Keep database text as-is", ko: "Keep database text as-is", zh: "保持库内原样", tw: "保持庫內原樣") }
    static var lunaSubtitleScriptTraditional: String { s("Convert to Traditional Chinese", ko: "Convert to Traditional Chinese", zh: "转成繁體中文", tw: "轉成繁體中文") }
    static var lunaSubtitleScriptDesc: String { s("Converts pre-translation subtitles and markers to Traditional Chinese on the fly without modifying your database or Japanese text.", ko: "Converts pre-translation subtitles and markers to Traditional Chinese on the fly without modifying your database or Japanese text.", zh: "仅在显示时把预翻译译文和未命中提示转为繁体，不改动词库文件，也不会动未命中里的日文原文。", tw: "僅在顯示時把預翻譯譯文與未命中提示轉為繁體，不改動詞庫檔案，也不會動未命中裡的日文原文。") }

    // MARK: - 未命中记录与问题反馈
    static var missFolderName: String { s("Pre-translation Feedback", ko: "Pre-translation Feedback", zh: "预翻译问题反馈", tw: "預翻譯問題回報") }
    static var missRecordToggle: String { s("Save missed lines automatically", ko: "Save missed lines automatically", zh: "自动保存未命中的画面", tw: "自動儲存未命中的畫面") }
    static var missRecordDesc: String { s("Saves missed regions and recognized text to a Desktop folder by database. Stored locally only (up to 500 images per database).", ko: "누락된 문장의 캡처와 인식 텍스트를 바탕화면 폴더에 저장합니다. 로컬에만 보관됩니다(사전당 최근 500장).", zh: "漏翻时把框选画面和识别到的字存到桌面文件夹，仅存本机不上传（每库保留最近 500 张）。", tw: "漏翻時把框選畫面與辨識到的字存到桌面資料夾，僅存本機不上傳（每庫保留最近 500 張）。") }
    static var missRecordMenuEnable: String { s("Save Missed Lines for Feedback", ko: "Save Missed Lines for Feedback", zh: "记录未命中的画面，方便反馈", tw: "記錄未命中的畫面，方便回報") }
    static var feedbackCopy: String { s("Copy Problem Summary", ko: "Copy Problem Summary", zh: "复制问题说明", tw: "複製問題說明") }
    static var feedbackCopied: String { s("Copied", ko: "Copied", zh: "已复制，可以直接粘贴", tw: "已複製，可以直接貼上") }
    static var feedbackOpenFolder: String { s("Open Folder", ko: "Open Folder", zh: "打开文件夹", tw: "打開資料夾") }
    static var feedbackShortHelp: String { s("Include when reporting misses", ko: "피드백 시 함께 보내주세요", zh: "反馈时一起发给作者", tw: "回報時一起發給作者") }
    static var feedbackHelp: String { s("The summary is plain text: paste it into an email or a message. Attach images from the folder if asked.", ko: "The summary is plain text: paste it into an email or a message. Attach images from the folder if asked.", zh: "问题说明是一段文字，可以直接粘贴到邮件、私信或评论里；需要图片时，把文件夹里的图一起发来。", tw: "問題說明是一段文字，可以直接貼到郵件、私訊或留言裡；需要圖片時，把資料夾裡的圖一起傳來。") }
    static var feedbackTitle: String { s("[Pre-translation for Mac: problem report]", ko: "[Pre-translation for Mac: problem report]", zh: "【预翻译 for Mac 问题反馈】", tw: "【预翻译 for Mac 問題回報】") }
    static func feedbackLibrary(_ name: String, rows: Int?) -> String {
        let count = rows.map { s(" (\($0) lines)", ko: " (\($0) lines)", zh: "（\($0) 条）", tw: "（\($0) 條）") } ?? ""
        return s("Game / database: ", ko: "Game / database: ", zh: "游戏／库：", tw: "遊戲／庫：") + name + count
    }
    static var feedbackNoLibrary: String { s("(no database selected)", ko: "(no database selected)", zh: "（没有选库）", tw: "（沒有選庫）") }
    static func feedbackVersions(app: String, system: String) -> String { s("App \(app), macOS \(system)", ko: "App \(app), macOS \(system)", zh: "App 版本：\(app)　系统：macOS \(system)", tw: "App 版本：\(app)　系統：macOS \(system)") }
    static func feedbackHitRate(percent: Int, total: Int, missed: Int) -> String { s("Hit rate this session: \(percent)% (\(total) lines, \(missed) missed)", ko: "Hit rate this session: \(percent)% (\(total) lines, \(missed) missed)", zh: "本次命中率：\(percent)%（共 \(total) 句，漏 \(missed) 句）", tw: "本次命中率：\(percent)%（共 \(total) 句，漏 \(missed) 句）") }
    static func feedbackMissHeader(shown: Int, total: Int) -> String { s("Missed lines as the app read them (latest \(shown) of \(total)):", ko: "Missed lines as the app read them (latest \(shown) of \(total)):", zh: "漏掉的句子（App 读到的字，最近 \(shown) 句，共存了 \(total) 句）：", tw: "漏掉的句子（App 讀到的字，最近 \(shown) 句，共存了 \(total) 句）：") }
    static var feedbackNoMisses: String { s("No missed lines saved yet. Turn on \"Save missed lines automatically\" and play a little.", ko: "No missed lines saved yet. Turn on \"Save missed lines automatically\" and play a little.", zh: "还没有存下未命中的句子。先打开「自动保存未命中的画面」，再玩一会儿。", tw: "還沒有存下未命中的句子。先打開「自動儲存未命中的畫面」，再玩一會兒。") }

    static func hitRateSummary(_ percent: Int) -> String { s("Hit \(percent)%", ko: "Hit \(percent)%", zh: "命中 \(percent)%", tw: "命中 \(percent)%") }
    static var aboutBasedOn: String { s("Modified from ScreenTranslate, released under GPLv3", ko: "Modified from ScreenTranslate, released under GPLv3", zh: "基于 ScreenTranslate 修改，以 GPLv3 协议发布", tw: "基於 ScreenTranslate 修改，以 GPLv3 授權發布") }
    static var aboutUpstreamLink: String { s("ScreenTranslate original project (GitHub)", ko: "ScreenTranslate original project (GitHub)", zh: "ScreenTranslate 原项目（GitHub）", tw: "ScreenTranslate 原專案（GitHub）") }

    // MARK: - 联系作者

    static var contactAuthor: String { s("Contact & Updates…", ko: "Contact & Updates…", zh: "联系作者 / 获取更新…", tw: "聯絡作者 / 取得更新…") }
    static var contactWindowTitle: String { s("Contact & Updates", ko: "Contact & Updates", zh: "联系作者 / 获取更新", tw: "聯絡作者 / 取得更新") }
    static var contactIntro: String { s("Found a problem or want a new feature? Let me know. Latest builds are synced to Baidu Pan.", ko: "Found a problem or want a new feature? Let me know. Latest builds are synced to Baidu Pan.", zh: "用着有问题、想要新功能，都可以告诉我；最新版长期同步在网盘。", tw: "用著有問題、想要新功能，都可以告訴我；最新版長期同步在網盤。") }
    static func contactSocialTitle(_ name: String) -> String { s("Xiaohongshu · \(name)", ko: "Xiaohongshu · \(name)", zh: "小红书 · \(name)", tw: "小紅書 · \(name)") }
    static var contactSocialDetail: String { s("Bug reports, suggestions, and update announcements.", ko: "Bug reports, suggestions, and update announcements.", zh: "反馈问题、提建议或看更新动态", tw: "回報問題、提建議或看更新動態") }
    static var contactCopyName: String { s("Copy Name", ko: "Copy Name", zh: "复制名字", tw: "複製名字") }
    static var contactBaiduTitle: String { s("Baidu Pan · Latest Version", ko: "Baidu Pan · Latest Version", zh: "百度网盘 · 获取最新版", tw: "百度網盤 · 取得最新版") }
    static var contactBaiduDetail: String { s("Permanent link for the latest macOS installer.", ko: "Permanent link for the latest macOS installer.", zh: "长期有效，新版安装包放这里", tw: "長期有效，新版安裝包放這裡") }
    static var contactBaiduCodeLabel: String { s("Code:", ko: "Code:", zh: "提取码：", tw: "提取碼：") }
    static var contactBaiduOpen: String { s("Open Baidu Pan", ko: "Open Baidu Pan", zh: "打开网盘", tw: "開啟網盤") }
    static var contactBaiduCopyCode: String { s("Copy Code", ko: "Copy Code", zh: "复制提取码", tw: "複製提取碼") }
    static var contactBaiduQRCaption: String { s("Scan in Baidu Pan", ko: "Scan in Baidu Pan", zh: "网盘 App 扫码直达", tw: "網盤 App 掃碼直達") }
    static var contactEmailTitle: String { s("Email", ko: "Email", zh: "邮箱", tw: "信箱") }
    static var contactWriteEmail: String { s("Write Email", ko: "Write Email", zh: "写邮件", tw: "寫郵件") }
    static var contactGitHubTitle: String { s("GitHub · Latest Version and Source", ko: "GitHub · Latest Version and Source", zh: "GitHub · 最新版和源码", tw: "GitHub · 最新版和原始碼") }
    static var contactGitHubDetail: String { s("English site; reporting a problem needs a GitHub account", ko: "English site; reporting a problem needs a GitHub account", zh: "英文网站，国内打开可能较慢\n提交问题需要 GitHub 账号", tw: "英文網站，部分地區開啟可能較慢\n提交問題需要 GitHub 帳號") }
    static var contactDownload: String { s("Download", ko: "Download", zh: "下载", tw: "下載") }
    static var contactReportIssue: String { s("Report a Problem", ko: "Report a Problem", zh: "提交问题", tw: "回報問題") }
    static func contactVersionHint(_ version: String) -> String { s("Current version: \(version) · Please include it when reporting a problem.", ko: "Current version: \(version) · Please include it when reporting a problem.", zh: "当前版本：\(version) · 反馈时请附上版本号", tw: "目前版本：\(version) · 回報時請附上版本號") }
    static func contactCurrentVersionParen(_ version: String) -> String { s("(current v\(version))", ko: "(current v\(version))", zh: "（当前 v\(version)）", tw: "（目前 v\(version)）") }
    static var contactUpdateBannerHint: String { s("Download the latest installer via Baidu Pan or GitHub below.", ko: "Download the latest installer via Baidu Pan or GitHub below.", zh: "可直接通过下方百度网盘或 GitHub 下载新版安装包", tw: "可直接透過下方百度網盤或 GitHub 下載新版安裝包") }
    static var contactCheckUpdates: String { s("Check for Updates", ko: "Check for Updates", zh: "检查更新", tw: "檢查更新") }
    static var contactCheckingUpdates: String { s("Checking…", ko: "Checking…", zh: "检查中…", tw: "檢查中…") }
    static var contactAlreadyLatest: String { s("Up to Date", ko: "Up to Date", zh: "已是最新", tw: "已是最新") }
    static var contactCheckFailed: String { s("Check Failed", ko: "Check Failed", zh: "检查失败", tw: "檢查失敗") }

    // MARK: - 检查更新
    static var checkUpdatesMenu: String { s("Check for Updates…", ko: "Check for Updates…", zh: "检查更新…", tw: "檢查更新…") }
    static func newVersionMenu(_ version: String) -> String { s("New Version v\(version)", ko: "New Version v\(version)", zh: "发现新版本 v\(version)", tw: "發現新版本 v\(version)") }
    static var updateAvailableTitle: String { s("Update Available", ko: "Update Available", zh: "发现新版本", tw: "發現新版本") }
    static func updateAvailableMessage(latest: String, current: String, notes: String) -> String {
        let base = s("Latest version: v\(latest) (current: v\(current)).\nDownload from Baidu Pan (code: \(ContactInfo.baiduPanCode)) or GitHub.",
                     ko: "Latest version: v\(latest) (current: v\(current)).\nDownload from Baidu Pan (code: \(ContactInfo.baiduPanCode)) or GitHub.",
                     zh: "最新版本：v\(latest)（当前：v\(current)）\n可前往百度网盘（提取码：\(ContactInfo.baiduPanCode)）或 GitHub 下载。",
                     tw: "最新版本：v\(latest)（目前：v\(current)）\n可前往百度網盤（提取碼：\(ContactInfo.baiduPanCode)）或 GitHub 下載。")
        return notes.isEmpty ? base : "\(base)\n\n\(notes)"
    }
    static var updateUpToDateTitle: String { s("You're Up to Date", ko: "You're Up to Date", zh: "当前已是最新版本", tw: "目前已是最新版本") }
    static func updateUpToDateMessage(_ current: String) -> String { s("You are using the latest version (v\(current)).", ko: "You are using the latest version (v\(current)).", zh: "你正在使用最新版本（v\(current)）。", tw: "你正在使用最新版本（v\(current)）。") }
    static var updateFailedTitle: String { s("Couldn't Check for Updates", ko: "Couldn't Check for Updates", zh: "暂时无法检查更新", tw: "暫時無法檢查更新") }
    static var updateFailedMessage: String { s("Couldn't reach GitHub right now. You can check the Baidu Pan folder directly (code: \(ContactInfo.baiduPanCode)).", ko: "Couldn't reach GitHub right now. You can check the Baidu Pan folder directly (code: \(ContactInfo.baiduPanCode)).", zh: "当前无法连接 GitHub，你可以直接打开百度网盘查看最新版（提取码：\(ContactInfo.baiduPanCode)）。", tw: "目前無法連線至 GitHub，你可以直接開啟百度網盤查看最新版（提取碼：\(ContactInfo.baiduPanCode)）。") }
    static var updateOpenBaiduPan: String { s("Download via Baidu Pan", ko: "Download via Baidu Pan", zh: "百度网盘下载", tw: "百度網盤下載") }
    static var updateOpenGitHub: String { s("Open GitHub Releases", ko: "Open GitHub Releases", zh: "GitHub 下载", tw: "GitHub 下載") }
    static func lunaLibraryFullMenuHint(_ n: Int) -> String { s("Import .sqlite… (max \(n), click ✕ to remove)", ko: "Import .sqlite… (max \(n), click ✕ to remove)", zh: "导入 .sqlite…（满 \(n) 个，点右侧 ✕ 可删）", tw: "匯入 .sqlite…（滿 \(n) 個，點右側 ✕ 可刪）") }

    static var hideMenuBarIconTitle: String { s("Hide the menu bar icon?", ko: "메뉴바 아이콘을 숨길까요?", zh: "隐藏菜单栏图标？", tw: "隱藏選單列圖示？") }
    static var hideMenuBarIconMessage: String { s("Your shortcuts keep working. To get back to Settings, open 预翻译 for Mac again from Finder or Spotlight.", ko: "번역 단축키는 계속 작동합니다. 설정으로 돌아오려면 Finder나 Spotlight에서 预翻译 for Mac를 다시 여세요.", zh: "翻译快捷键仍然可用。要返回设置，请从访达或聚焦搜索重新打开 预翻译 for Mac。", tw: "翻譯快捷鍵仍然可用。要返回設定，請從 Finder 或 Spotlight 重新開啟 预翻译 for Mac。") }
    static var hideMenuBarIconConfirm: String { s("Hide Icon", ko: "숨기기", zh: "隐藏图标", tw: "隱藏圖示") }
    static var openHistory: String { s("Open History…", ko: "히스토리 열기…", zh: "打开历史记录…", tw: "開啟歷史記錄…") }

    /// names는 기능 이름을 ", "로 이은 문자열 — 한 개든 여러 개든 문장이 어색하지 않게 쓴다
    static func featuresWithoutShortcut(_ names: String) -> String {
        s("Without a shortcut, \(names) can't be started once the icon is hidden.",
          ko: "\(names)에는 단축키가 없어 아이콘 없이는 실행할 수 없습니다.", zh: "\(names)尚未设置快捷键，隐藏图标后将无法启动这些功能。", tw: "\(names)尚未設定快捷鍵，隱藏圖示後將無法啟動這些功能。")
    }

    // MARK: - API Keys

    static var apiKeysSection: String { s("API Keys", ko: "API 키", zh: "API 密钥", tw: "API 金鑰") }
    static var enterApiKey: String { s("Enter API Key", ko: "API 키 입력", zh: "输入 API 密钥", tw: "輸入 API 金鑰") }
    static var apiKeyRequired: String { s("API key required to use this engine.", ko: "이 엔진을 사용하려면 API 키가 필요합니다.", zh: "使用此引擎需要 API 密钥。", tw: "使用此引擎需要 API 金鑰。") }
    static var apiKeySaved: String { s("Saved", ko: "저장됨", zh: "已保存", tw: "已儲存") }
    static var clear: String { s("Clear", ko: "삭제", zh: "清除", tw: "清除") }
    static var apiKeyInvalid: String { s("API key is invalid. Please check your key.", ko: "API 키가 유효하지 않습니다. 키를 확인해주세요.", zh: "API 密钥无效，请检查后重试。", tw: "API 金鑰無效，請檢查後重試。") }
    static var quotaExceeded: String { s("API quota exceeded. Please check your plan.", ko: "API 사용량을 초과했습니다. 요금제를 확인해주세요.", zh: "API 用量已超出额度，请检查服务套餐。", tw: "API 用量已超出額度，請檢查服務方案。") }
    static var networkUnavailable: String { s("No internet connection. Check your network and try again.", ko: "인터넷에 연결되어 있지 않습니다. 네트워크를 확인한 뒤 다시 시도해주세요.", zh: "未连接互联网，请检查网络后重试。", tw: "未連線網際網路，請檢查網路後重試。") }
    static var networkTimedOut: String { s("The server took too long to respond. Please try again.", ko: "서버 응답이 너무 오래 걸립니다. 다시 시도해주세요.", zh: "服务器响应超时，请重试。", tw: "伺服器回應逾時，請重試。") }
    static var serverUnreachable: String { s("Couldn't reach the translation server.", ko: "번역 서버에 연결할 수 없습니다.", zh: "无法连接翻译服务器。", tw: "無法連線翻譯伺服器。") }
    static var invalidServerResponse: String { s("The translation server returned an unexpected response.", ko: "번역 서버가 예상하지 못한 응답을 보냈습니다.", zh: "翻译服务器返回了异常响应。", tw: "翻譯伺服器傳回了異常回應。") }
    static var regionLabel: String { s("Region", ko: "리전", zh: "服务区域", tw: "服務區域") }
    static var regionPlaceholder: String { s("e.g. koreacentral", ko: "예: koreacentral", zh: "例如：koreacentral", tw: "例如：koreacentral") }
    static var engineGuide: String { s("Engine setup guide", ko: "엔진 설정 가이드", zh: "引擎配置指南", tw: "引擎設定指南") }

    // MARK: - Engine Descriptions

    static var engineDescApple: String { s("On-device · No internet required · 20 languages · Free", ko: "온디바이스 · 인터넷 불필요 · 20개 언어 · 무료", zh: "本地运行 · 无需联网 · 支持 20 种语言 · 免费", tw: "本地執行 · 無需聯網 · 支援 20 種語言 · 免費") }
    static var engineDescDeepL: String { s("Cloud · API key required", ko: "클라우드 · API 키 필요", zh: "云端服务 · 需要 API 密钥", tw: "雲端服務 · 需要 API 金鑰") }
    static var engineDescGoogle: String { s("Cloud · API key required", ko: "클라우드 · API 키 필요", zh: "云端服务 · 需要 API 密钥", tw: "雲端服務 · 需要 API 金鑰") }
    static var engineDescAzure: String { s("Cloud · API key + region required", ko: "클라우드 · API 키 + 리전 필요", zh: "云端服务 · 需要 API 密钥和服务区域", tw: "雲端服務 · 需要 API 金鑰和服務區域") }

    // MARK: - Help Tooltips

    static var appLanguageHelp: String { s("Change the display language of the app interface", ko: "앱 인터페이스의 표시 언어를 변경합니다", zh: "更改应用界面的显示语言", tw: "更改 App 介面的顯示語言") }
    static var launchAtLoginHelp: String { s("Automatically start 预翻译 for Mac when you log in", ko: "로그인 시 预翻译 for Mac를 자동으로 시작합니다", zh: "登录电脑时自动启动 预翻译 for Mac", tw: "登入電腦時自動啟動 预翻译 for Mac") }
    static var sourceLanguageHelp: String { s("Language of the text to translate. Auto Detect works for most cases", ko: "번역할 텍스트의 언어. 대부분의 경우 자동 감지로 충분합니다", zh: "要翻译的文字所使用的语言，通常可以选择自动识别", tw: "要翻譯的文字所使用的語言，通常可以選擇自動識別") }
    static var targetLanguageHelp: String { s("Language to translate into", ko: "번역 결과 언어", zh: "翻译结果所使用的语言", tw: "翻譯結果所使用的語言") }
    static var ocrEngineHelp: String { s("Text recognition engine. Apple Vision runs on-device", ko: "텍스트 인식 엔진. Apple Vision은 온디바이스로 동작합니다", zh: "文字识别引擎，Apple Vision 在本机运行", tw: "文字識別引擎，Apple Vision 在本機執行") }
    static var shortcutHelp: String { s("Global shortcut to start screen translation. Default: Cmd+E", ko: "화면 번역을 시작하는 전역 단축키. 기본값: ⌘E", zh: "启动截图翻译的全局快捷键，默认为 ⌘E", tw: "啟動截圖翻譯的全域快捷鍵，預設為 ⌘E") }

    // MARK: - About Links

    static var aboutWebsite: String { s("Website", ko: "웹사이트", zh: "官方网站", tw: "官方網站") }
    static func aboutVersion(_ version: String) -> String { s("Version \(version)", ko: "버전 \(version)", zh: "版本 \(version) 测试版", tw: "版本 \(version) 測試版") }
    static var aboutCopyright: String { s("\u{00A9} 2026 hanchangmin (original ScreenTranslate author)\nModifications \u{00A9} 2026 TomoMakes", ko: "\u{00A9} 2026 hanchangmin (ScreenTranslate 원작자)\n수정 부분 \u{00A9} 2026 TomoMakes", zh: "© 2026 hanchangmin（ScreenTranslate 原作者）\n修改部分 © 2026 TomoMakes", tw: "© 2026 hanchangmin（ScreenTranslate 原作者）\n修改部分 © 2026 TomoMakes") }
    static var statusInstalled: String { s("Installed", ko: "설치됨", zh: "已安装", tw: "已安裝") }
    static var statusDownloadable: String { s("Not installed. Available to download", ko: "미설치, 다운로드 가능", zh: "未安装，可下载", tw: "未安裝，可下載") }
    static var statusUnsupported: String { s("Not supported", ko: "지원되지 않음", zh: "不支持", tw: "不支援") }
    static var engineReady: String { s("Ready to use", ko: "사용 가능", zh: "可以使用", tw: "可以使用") }
    static var engineNeedsKey: String { s("API key required", ko: "API 키 필요", zh: "需要 API 密钥", tw: "需要 API 金鑰") }
    static var historySucceeded: String { s("Translation succeeded", ko: "번역 성공", zh: "翻译成功", tw: "翻譯成功") }
    static var historyFailed: String { s("Translation failed", ko: "번역 실패", zh: "翻译失败", tw: "翻譯失敗") }
    static var aboutEnginesGuide: String { s("Translation Engines Guide", ko: "번역 엔진 가이드", zh: "翻译引擎指南", tw: "翻譯引擎指南") }
    static var aboutPrivacyPolicy: String { s("Privacy Policy", ko: "개인정보처리방침", zh: "隐私政策", tw: "隱私政策") }

    // MARK: - Advanced

    static var autoCopyToClipboard: String { s("Auto-copy to Clipboard", ko: "자동 클립보드 복사", zh: "自动复制译文", tw: "自動複製譯文") }
    static var autoCopyToClipboardDesc: String { s("Automatically copy translated text to clipboard.", ko: "번역 완료 시 번역문을 자동으로 클립보드에 복사합니다.", zh: "翻译完成后，自动将译文复制到剪贴板。", tw: "翻譯完成後，自動將譯文複製到剪貼簿。") }

    static var popupFontSize: String { s("Popup Font Size", ko: "팝업 글자 크기", zh: "字幕字号", tw: "字幕字號") }
    static var popupFontSizeDesc: String { s("Adjust the text size of translation popup.", ko: "번역 팝업의 글자 크기를 조절합니다.", zh: "调整实时字幕的文字大小。", tw: "調整即時字幕的文字大小。") }

    // MARK: - Font Settings

    static var popupFont: String { s("Popup Font", ko: "팝업 폰트", zh: "弹窗字体", tw: "彈窗字型") }
    static var popupFontDesc: String { s("Change the font of translation popup text.", ko: "번역 팝업의 텍스트 폰트를 변경합니다.", zh: "更改翻译弹窗使用的字体。", tw: "更改翻譯彈窗使用的字型。") }
    static var systemDefault: String { s("System Default", ko: "시스템 기본", zh: "系统默认", tw: "系統預設") }
    static var addFont: String { s("Add Font...", ko: "폰트 추가...", zh: "添加字体…", tw: "新增字型…") }
    static var fontPreview: String { s("Font Preview", ko: "폰트 미리보기", zh: "字体预览", tw: "字型預覽") }
    static var removeFont: String { s("Remove Font", ko: "폰트 삭제", zh: "移除字体", tw: "移除字型") }
    static func removeFontConfirmation(name: String) -> String { s("Are you sure you want to remove '\(name)'?", ko: "'\(name)' 폰트를 삭제하시겠습니까?", zh: "确定移除字体“\(name)”吗？", tw: "確定移除字型「\(name)」嗎？") }
    static var fontImportFailed: String { s("Failed to import font.", ko: "폰트 가져오기에 실패했습니다.", zh: "字体导入失败。", tw: "字型匯入失敗。") }
    static var fontDownloadFailed: String { s("Failed to download font.", ko: "폰트 다운로드에 실패했습니다.", zh: "字体下载失败。", tw: "字型下載失敗。") }
    static var fontSelectMessage: String { s("Select a .ttf or .otf font file to use in translation popups.", ko: "번역 팝업에 사용할 .ttf 또는 .otf 폰트 파일을 선택하세요.", zh: "选择用于翻译弹窗的 .ttf 或 .otf 字体文件。", tw: "選擇用於翻譯彈窗的 .ttf 或 .otf 字型檔案。") }
    static var fontDownloadConfirmTitle: String { s("Download Font", ko: "폰트 다운로드", zh: "下载字体", tw: "下載字型") }
    static func fontDownloadConfirmMessage(name: String, size: String) -> String {
        s("Download \(name) (\(size))?", ko: "\(name) (\(size))을 다운로드할까요?", zh: "下载 \(name)（\(size)）吗？", tw: "下載 \(name)（\(size)）嗎？")
    }

    /// 타겟 언어별 폰트 미리보기 샘플 텍스트
    static func fontPreviewSample(for languageCode: String) -> String {
        switch languageCode {
        case "ko": return "번역된 텍스트가 이렇게 표시됩니다."
        case "en": return "The quick brown fox jumps over the lazy dog."
        case "ja": return "翻訳されたテキストはこのように表示されます。"
        case "zh-Hans": return "翻译后的文本将以这种方式显示。"
        case "zh-Hant": return "翻譯後的文字將以這種方式顯示。"
        case "fr": return "Le texte traduit s'affichera de cette façon."
        case "de": return "Der übersetzte Text wird so angezeigt."
        case "es": return "El texto traducido se mostrará de esta manera."
        case "it": return "Il testo tradotto verrà visualizzato in questo modo."
        case "pt": return "O texto traduzido será exibido desta forma."
        case "ru": return "Переведённый текст будет отображаться так."
        case "ar": return "سيتم عرض النص المترجم بهذه الطريقة."
        case "nl": return "De vertaalde tekst wordt op deze manier weergegeven."
        case "hi": return "अनुवादित पाठ इस तरह प्रदर्शित होगा।"
        case "id": return "Teks terjemahan akan ditampilkan seperti ini."
        case "pl": return "Przetłumaczony tekst będzie wyświetlany w ten sposób."
        case "th": return "ข้อความที่แปลแล้วจะแสดงในลักษณะนี้"
        case "tr": return "Çevrilen metin bu şekilde görüntülenecektir."
        case "uk": return "Перекладений текст буде відображатися так."
        case "vi": return "Văn bản dịch sẽ được hiển thị như thế này."
        default: return "The quick brown fox jumps over the lazy dog."
        }
    }

    static var matchPopupWidth: String { s("Fit Popup to Selection", ko: "팝업 너비 맞춤", zh: "弹窗宽度跟随选区", tw: "彈窗寬度跟隨選區") }
    static var matchPopupWidthDesc: String { s("Matches popup width to captured area when enabled.", ko: "활성화 시 캡처 영역에 팝업 너비를 맞춥니다.", zh: "开启后，翻译弹窗的宽度与截图选区一致。", tw: "開啟後，翻譯彈窗的寬度與截圖選區一致。") }
    static var matchPopupWidthHelp: String { s("Match the translation popup width to the captured selection area.", ko: "번역 팝업의 너비를 캡처한 선택 영역에 맞춥니다.", zh: "让翻译弹窗宽度与框选区域一致。", tw: "讓翻譯彈窗寬度與框選區域一致。") }

    static var advancedSection: String { s("Advanced", ko: "고급", zh: "高级", tw: "進階") }
    static var ocrTextPreprocessing: String { s("Text Preprocessing", ko: "텍스트 전처리", zh: "识别文字整理", tw: "識別文字整理") }
    static var ocrTextPreprocessingDesc: String { s("Merge line breaks from OCR into natural sentences before translation.", ko: "번역 전 OCR 줄바꿈을 자연스러운 문장으로 병합합니다.", zh: "翻译前将识别结果中的换行合并为完整句子。", tw: "翻譯前將識別結果中的換行合併為完整句子。") }

    static func languagePackMessage(name: String) -> String {
        s("\(name) language pack is not installed.\nWould you like to download it now?",
          ko: "\(name) 언어팩이 설치되지 않았습니다.\n지금 다운로드할까요?", zh: "尚未安装\(name)语言包。\n现在下载吗？", tw: "尚未安裝\(name)語言包。\n現在下載嗎？")
    }

    // MARK: - History

    static var translationHistory: String { s("Translation History", ko: "번역 히스토리", zh: "翻译历史", tw: "翻譯歷史") }
    static var deleteAll: String { s("Delete All", ko: "전체 삭제", zh: "全部删除", tw: "全部刪除") }
    static var copyTranslation: String { s("Copy Translation", ko: "번역문 복사", zh: "复制译文", tw: "複製譯文") }
    static var copyOriginal: String { s("Copy Original", ko: "원문 복사", zh: "复制原文", tw: "複製原文") }
    static var delete: String { s("Delete", ko: "삭제", zh: "删除", tw: "刪除") }
    static var deleteAllHistory: String { s("Delete All History", ko: "모든 히스토리 삭제", zh: "删除全部历史记录", tw: "刪除全部歷史記錄") }
    static var cancel: String { s("Cancel", ko: "취소", zh: "取消", tw: "取消") }
    static var deleteAllConfirmation: String {
        s("All translation history will be deleted.\nThis action cannot be undone.",
          ko: "모든 번역 히스토리가 삭제됩니다.\n이 작업은 되돌릴 수 없습니다.", zh: "将删除全部翻译历史记录。\n此操作无法撤销。", tw: "將刪除全部翻譯歷史記錄。\n此操作無法復原。")
    }
    static var noHistoryMessage: String { s("No translation history", ko: "번역 히스토리가 없습니다", zh: "暂无翻译记录", tw: "暫無翻譯記錄") }
    static var translatedText: String { s("Translation", ko: "번역문", zh: "译文", tw: "譯文") }
    static var selectRecord: String { s("Select a translation record", ko: "번역 기록을 선택하세요", zh: "请选择一条翻译记录", tw: "請選擇一條翻譯記錄") }

    // MARK: - Permission

    static var permissionRequired: String { s("Screen access permission required", ko: "화면 접근 권한이 필요합니다", zh: "需要屏幕录制权限", tw: "需要螢幕錄製權限") }
    static var permissionDescription: String {
        s("Please allow 预翻译 for Mac in System Settings > Privacy & Security > Screen Recording.",
          ko: "시스템 설정 > 개인 정보 보호 및 보안 > 화면 기록에서 预翻译 for Mac를 허용해주세요.", zh: "请前往“系统设置 → 隐私与安全性 → 屏幕录制”，允许 预翻译 for Mac 访问屏幕。", tw: "請前往「系統設定 → 隱私與安全性 → 螢幕錄製」，允許 预翻译 for Mac 存取螢幕。")
    }
    static var openSystemSettings: String { s("Open System Settings", ko: "시스템 설정 열기", zh: "打开系统设置", tw: "開啟系統設定") }

    // MARK: - Onboarding

    static var onboardingWelcome: String { s("Welcome to 预翻译 for Mac", ko: "预翻译 for Mac에 오신 것을 환영합니다", zh: "欢迎使用 预翻译 for Mac", tw: "歡迎使用 预翻译 for Mac") }
    static var onboardingShortcutTitle: String { s("Set Your Shortcut", ko: "단축키를 설정하세요", zh: "设置快捷键", tw: "設定快捷鍵") }
    static var onboardingShortcutDesc: String { s("Press the shortcut anywhere to translate text on screen.", ko: "어디서든 단축키를 눌러 화면의 텍스트를 번역하세요.", zh: "在任何界面按下快捷键，即可翻译屏幕上的文字。", tw: "在任何介面按下快捷鍵，即可翻譯螢幕上的文字。") }
    static var onboardingFlow1: String { s("Press shortcut", ko: "단축키 누르기", zh: "按下快捷键", tw: "按下快捷鍵") }
    static var onboardingFlow2: String { s("Select area", ko: "영역 선택", zh: "框选区域", tw: "框選區域") }
    static var onboardingFlow3: String { s("See translation", ko: "번역 확인", zh: "查看译文", tw: "檢視譯文") }
    static var onboardingChangeHint: String { s("Use the default or click to change", ko: "기본값을 사용하거나 클릭하여 변경하세요", zh: "使用默认快捷键，或点击修改", tw: "使用預設快捷鍵，或點選修改") }
    static var onboardingLangTitle: String { s("Download Language Pack", ko: "언어팩 다운로드", zh: "下载语言包", tw: "下載語言包") }
    static var onboardingLangAutoSet: String { s("Your translation language has been set automatically.", ko: "번역 언어가 자동으로 설정되었습니다.", zh: "已自动设置译文语言。", tw: "已自動設定譯文語言。") }
    static var onboardingLangChoose: String { s("Which language do you want to translate into?", ko: "어떤 언어로 번역할까요?", zh: "你想翻译成哪种语言？", tw: "你想翻譯成哪種語言？") }
    static var onboardingLangInstalled: String { s("Language pack installed", ko: "언어팩 설치됨", zh: "已安装语言包", tw: "已安裝語言包") }
    static var onboardingLangNotInstalled: String { s("Language pack not installed", ko: "언어팩 미설치", zh: "未安装语言包", tw: "未安裝語言包") }
    static var onboardingNext: String { s("Next", ko: "다음", zh: "下一步", tw: "下一步") }
    static var onboardingDone: String { s("Get Started", ko: "시작하기", zh: "开始使用", tw: "開始使用") }
    // Onboarding Permission Step
    static var onboardingPermDesc: String {
        s("预翻译 for Mac needs screen recording permission to read text on your screen.",
          ko: "화면의 텍스트를 읽기 위해 화면 기록 권한이 필요합니다.", zh: "预翻译 for Mac 需要屏幕录制权限，以识别屏幕上的文字。", tw: "预翻译 for Mac 需要螢幕錄製權限，以識別螢幕上的文字。")
    }
    static var onboardingPermPrivacy1: String {
        s("Used only for text recognition",
          ko: "텍스트 인식에만 사용", zh: "屏幕画面仅用于文字识别", tw: "螢幕畫面僅用於文字識別")
    }
    static var onboardingPermPrivacy2: String {
        s("No recording, saving, or sending",
          ko: "녹화·저장·전송 없음", zh: "不会录制、保存或发送屏幕画面", tw: "不會錄製、儲存或傳送螢幕畫面")
    }
    static var onboardingPermPrivacy3: String {
        s("All processing stays on your device",
          ko: "모든 처리는 기기 내에서 수행", zh: "文字识别在本机完成", tw: "文字識別在本機完成")
    }
    static var onboardingPermRestart: String {
        s("The app will restart automatically after granting permission.",
          ko: "권한 허용 후 앱이 자동으로 다시 시작됩니다.", zh: "授权后，应用将自动重新启动。", tw: "授權後，App 將自動重新啟動。")
    }
    static var onboardingDownloadLater: String {
        s("Download Later",
          ko: "나중에 다운로드", zh: "稍后下载", tw: "稍後下載")
    }

    // MARK: - Timestamp

    static var justNow: String { s("Just now", ko: "방금 전", zh: "刚刚", tw: "剛剛") }
    static func minutesAgo(_ n: Int) -> String { s("\(n) min ago", ko: "\(n)분 전", zh: "\(n) 分钟前", tw: "\(n) 分鐘前") }
    static var today: String { s("Today", ko: "오늘", zh: "今天", tw: "今天") }
    static var yesterday: String { s("Yesterday", ko: "어제", zh: "昨天", tw: "昨天") }

    /// 스마트 타임스탬프: 최근은 상대 시간, 오래된 건 절대 시간.
    static func smartTimestamp(for date: Date) -> String {
        let now = Date()
        let seconds = now.timeIntervalSince(date)
        let calendar = Calendar.current

        if seconds < 60 {
            return justNow
        }
        if seconds < 3600 {
            return minutesAgo(Int(seconds / 60))
        }

        let timeString = shortTimeFormatter.string(from: date)

        if calendar.isDateInToday(date) {
            return "\(today) \(timeString)"
        }
        if calendar.isDateInYesterday(date) {
            return "\(yesterday) \(timeString)"
        }

        return "\(monthDayFormatter.string(from: date)) \(timeString)"
    }

    /// 호출마다 DateFormatter를 만들면 히스토리 50행 스크롤 시 수백 개가 생성된다. 캐시한다.
    private static let shortTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    /// "M/d" 고정 포맷은 일/월 순서를 쓰는 로케일에서 뒤집혀 읽힌다. 템플릿으로 로케일에 맞춘다.
    private static let monthDayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("Md")
        return formatter
    }()

    // MARK: - Drag Translation (Beta)

    static var dragTranslate: String { s("Drag Translate", ko: "드래그 번역", zh: "划词翻译", tw: "劃詞翻譯") }
    static var dragTranslateShortcut: String { s("Drag Translation Shortcut", ko: "드래그 번역 단축키", zh: "划词翻译快捷键", tw: "劃詞翻譯快捷鍵") }
    static var dragTranslateShortcutHelp: String { s("Global shortcut to translate selected text. Select text in any app, then press the shortcut.", ko: "선택한 텍스트를 번역하는 전역 단축키. 아무 앱에서 텍스트를 선택한 후 단축키를 누르세요.", zh: "在任意应用中选中文字，再按下此全局快捷键进行翻译。", tw: "在任何 App 中選取文字，再按下此全域快捷鍵進行翻譯。") }
    static var noSelectedText: String { s("No text selected. Please select text first.", ko: "선택된 텍스트가 없습니다. 먼저 텍스트를 선택해주세요.", zh: "尚未选中文字，请先选择要翻译的文字。", tw: "尚未選取文字，請先選擇要翻譯的文字。") }
    static var accessibilityPermissionRequired: String { s("Accessibility permission required", ko: "손쉬운 사용 권한이 필요합니다", zh: "需要辅助功能权限", tw: "需要輔助功能權限") }
    static var accessibilityPermissionDescription: String {
        s("Please allow 预翻译 for Mac in System Settings > Privacy & Security > Accessibility.",
          ko: "시스템 설정 > 개인 정보 보호 및 보안 > 손쉬운 사용에서 预翻译 for Mac를 허용해주세요.", zh: "请前往“系统设置 → 隐私与安全性 → 辅助功能”，允许 预翻译 for Mac 访问。", tw: "請前往「系統設定 → 隱私與安全性 → 輔助功能」，允許 预翻译 for Mac 存取。")
    }
    static var betaFeature: String { s("Beta", ko: "베타", zh: "测试版", tw: "測試版") }

    // MARK: - Errors

    static func liveLanguagePackMissing(_ names: String) -> String {
        s("Live Translate uses Apple Translation. Download the \(names) language pack in Settings first.",
          ko: "실시간 번역은 Apple 번역을 씁니다. 설정에서 \(names) 언어팩을 먼저 받아 주세요.", zh: "Apple 实时翻译需要语言包，请先在设置中下载\(names)语言包。", tw: "Apple 即時翻譯需要語言包，請先在設定中下載\(names)語言包。")
    }

    static func liveTranslateStopped(_ reason: String) -> String {
        s("Live Translate stopped: \(reason)", ko: "실시간 번역이 멈췄습니다: \(reason)", zh: "实时翻译已停止：\(reason)", tw: "即時翻譯已停止：\(reason)")
    }

    static var noTextFound: String { s("No text found in the selected area.", ko: "선택한 영역에서 텍스트를 찾을 수 없습니다.", zh: "未在框选区域内找到文字。", tw: "未在框選區域內找到文字。") }
    static var unsupportedLanguagePair: String { s("This language pair is not supported.", ko: "이 언어 조합은 지원되지 않습니다.", zh: "不支持这组翻译语言。", tw: "不支援這組翻譯語言。") }
    static var noTextToTranslate: String { s("No text to translate.", ko: "번역할 텍스트가 없습니다.", zh: "没有可翻译的文字。", tw: "沒有可翻譯的文字。") }
    static var noDisplayFound: String { s("No display found.", ko: "디스플레이를 찾을 수 없습니다.", zh: "未找到显示器。", tw: "找不到顯示器。") }
    static var cropFailed: String { s("Image crop failed.", ko: "이미지 크롭에 실패했습니다.", zh: "图像裁剪失败。", tw: "影像裁剪失敗。") }

    static func captureError(_ description: String) -> String {
        s("Capture error: \(description)", ko: "캡처 오류: \(description)", zh: "截图失败：\(description)", tw: "截圖失敗：\(description)")
    }

    static func ocrFailed(_ reason: String) -> String {
        s("Text recognition failed: \(reason)", ko: "텍스트 인식 실패: \(reason)", zh: "文字识别失败：\(reason)", tw: "文字識別失敗：\(reason)")
    }

    static func translationFailed(_ reason: String) -> String {
        s("Translation failed: \(reason)", ko: "번역 실패: \(reason)", zh: "翻译失败：\(reason)", tw: "翻譯失敗：\(reason)")
    }

    /// 클라우드 엔진이 예상 밖의 HTTP 상태를 반환했을 때의 폴백 문구.
    static func engineHttpError(_ engine: String, status: Int) -> String {
        s("The \(engine) server returned HTTP \(status).",
          ko: "\(engine) 서버가 HTTP \(status) 오류를 반환했습니다.", zh: "\(engine) 服务器返回 HTTP \(status)。", tw: "\(engine) 伺服器傳回 HTTP \(status)。")
    }

    static var invalidRequest: String {
        s("Invalid request. Check the language pair.",
          ko: "잘못된 요청입니다. 언어 조합을 확인해주세요.", zh: "请求无效，请检查原文和译文语言设置。", tw: "請求無效，請檢查原文和譯文語言設定。")
    }

    static var autoDetectFailedMessage: String {
        s("Could not detect the source language.\nFor short text, try setting the source language in Settings.",
          ko: "원문 언어를 감지하지 못했습니다.\n짧은 텍스트의 경우, 설정에서 원문 언어를 지정해 보세요.", zh: "无法识别原文语言。\n文字较短时，请尝试在设置中指定原文语言。", tw: "無法識別原文語言。\n文字較短時，請嘗試在設定中指定原文語言。")
    }

    static var openSettings: String { s("Open Settings", ko: "설정 열기", zh: "打开设置", tw: "開啟設定") }
}
