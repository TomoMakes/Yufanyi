import Foundation
import Observation

/// @Observable + UserDefaults 연동.
/// computed property에서는 @Observable의 자동 tracking이 동작하지 않으므로
/// access(keyPath:) / withMutation(keyPath:) 를 수동으로 호출한다.
@Observable
final class AppSettings {
    static let shared = AppSettings()

    // MARK: - App Language

    var appLanguage: String {
        get {
            access(keyPath: \.appLanguage)
            return UserDefaults.standard.string(forKey: "com.screentranslate.appLanguage") ?? L10n.defaultLanguage
        }
        set {
            withMutation(keyPath: \.appLanguage) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.appLanguage")
            }
        }
    }

    // MARK: - Source Language

    /// "auto"이면 자동 감지, 그 외에는 언어 코드
    var sourceLanguageCode: String {
        get {
            access(keyPath: \.sourceLanguageCode)
            // Luna 版：预翻译库都是日语→中文，源语言跟着库走，固定日语
            return "ja"
        }
        set {
            withMutation(keyPath: \.sourceLanguageCode) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.sourceLanguageCode")
            }
        }
    }

    // MARK: - Target Language

    var targetLanguageCode: String {
        get {
            access(keyPath: \.targetLanguageCode)
            return UserDefaults.standard.string(forKey: "com.screentranslate.targetLanguageCode") ?? AppSettings.defaultTargetLanguage
        }
        set {
            withMutation(keyPath: \.targetLanguageCode) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.targetLanguageCode")
            }
        }
    }

    // MARK: - OCR Provider

    var ocrProviderName: String {
        get {
            access(keyPath: \.ocrProviderName)
            return UserDefaults.standard.string(forKey: "com.screentranslate.ocrProviderName") ?? "Apple Vision"
        }
        set {
            withMutation(keyPath: \.ocrProviderName) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.ocrProviderName")
            }
        }
    }

    // MARK: - Translation Provider

    var translationProviderName: TranslationEngine {
        get {
            access(keyPath: \.translationProviderName)
            let stored = UserDefaults.standard.string(forKey: "com.screentranslate.translationProviderName")
            _ = stored  // Luna 版：只保留 Apple 本地翻译
            return .apple
        }
        set {
            withMutation(keyPath: \.translationProviderName) {
                UserDefaults.standard.set(newValue.rawValue, forKey: "com.screentranslate.translationProviderName")
            }
        }
    }

    // MARK: - Luna pretranslation (Live Translate)
    /// 预翻译 for Mac：始终使用预翻译库，不再提供关闭开关（2026-12-15 定）；
    /// 漏翻时需要机翻补位，统一由「未命中时用 Apple 翻译兜底」控制。
    var useLunaPretranslation: Bool {
        get {
            access(keyPath: \.useLunaPretranslation)
            return true
        }
        set {
            withMutation(keyPath: \.useLunaPretranslation) {
                UserDefaults.standard.set(true, forKey: "com.screentranslate.useLunaPretranslation")
            }
        }
    }

    // 库路径改由 LunaLibraryStore 管（导入制，2026-11-07）

    // MARK: - API Key Status (캐싱하여 매 렌더 시 Keychain 호출 방지)

    private var _hasDeepLKey = KeychainHelper.load(key: TranslationProviderFactory.deepLKeychainKey) != nil
    private var _hasGoogleKey = KeychainHelper.load(key: TranslationProviderFactory.googleKeychainKey) != nil
    private var _hasAzureKey = KeychainHelper.load(key: TranslationProviderFactory.azureKeychainKey) != nil

    var hasDeepLKey: Bool {
        access(keyPath: \._hasDeepLKey)
        return _hasDeepLKey
    }

    var hasGoogleKey: Bool {
        access(keyPath: \._hasGoogleKey)
        return _hasGoogleKey
    }

    var hasAzureKey: Bool {
        access(keyPath: \._hasAzureKey)
        return _hasAzureKey
    }

    // MARK: - API Key Operations

    func saveDeepLKey(_ key: String) throws {
        try KeychainHelper.save(key: TranslationProviderFactory.deepLKeychainKey, value: key)
        withMutation(keyPath: \._hasDeepLKey) { _hasDeepLKey = true }
    }

    func deleteDeepLKey() {
        try? KeychainHelper.delete(key: TranslationProviderFactory.deepLKeychainKey)
        withMutation(keyPath: \._hasDeepLKey) { _hasDeepLKey = false }
    }

    func saveGoogleKey(_ key: String) throws {
        try KeychainHelper.save(key: TranslationProviderFactory.googleKeychainKey, value: key)
        withMutation(keyPath: \._hasGoogleKey) { _hasGoogleKey = true }
    }

    func deleteGoogleKey() {
        try? KeychainHelper.delete(key: TranslationProviderFactory.googleKeychainKey)
        withMutation(keyPath: \._hasGoogleKey) { _hasGoogleKey = false }
    }

    func saveAzureKey(_ key: String) throws {
        try KeychainHelper.save(key: TranslationProviderFactory.azureKeychainKey, value: key)
        withMutation(keyPath: \._hasAzureKey) { _hasAzureKey = true }
    }

    func deleteAzureKey() {
        try? KeychainHelper.delete(key: TranslationProviderFactory.azureKeychainKey)
        withMutation(keyPath: \._hasAzureKey) { _hasAzureKey = false }
    }

    // MARK: - Engine Readiness

    /// 엔진을 바로 쓸 수 있는지 — Apple은 키 불필요, BYOK 엔진은 저장된 키 필요.
    /// 설정 화면에서 키가 없는 엔진이 선택되어 있으면 Apple로 되돌리는 판정에 쓴다.
    func canUse(_ engine: TranslationEngine) -> Bool {
        switch engine {
        case .apple: return true
        case .deepl: return hasDeepLKey
        case .google: return hasGoogleKey
        case .azure: return hasAzureKey
        }
    }

    // MARK: - Azure Region

    var azureRegion: String? {
        get {
            access(keyPath: \.azureRegion)
            let value = UserDefaults.standard.string(forKey: "com.screentranslate.azureRegion")
            return (value?.isEmpty == true) ? nil : value
        }
        set {
            withMutation(keyPath: \.azureRegion) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.azureRegion")
            }
        }
    }

    // MARK: - Auto Copy

    var autoCopyToClipboard: Bool {
        get {
            access(keyPath: \.autoCopyToClipboard)
            return UserDefaults.standard.object(forKey: "com.screentranslate.autoCopyToClipboard") as? Bool ?? true
        }
        set {
            withMutation(keyPath: \.autoCopyToClipboard) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.autoCopyToClipboard")
            }
        }
    }

    // MARK: - Live Subtitle Font Size

    nonisolated static let subtitleFontSizeKey = "com.yufanyi.subtitleFontSize"
    nonisolated static let subtitleFontSizeRange: ClosedRange<CGFloat> = 14.0...26.0
    nonisolated static let defaultSubtitleFontSize: CGFloat = 19.0

    /// 实时字幕实际字号（设置里显示多少 pt，屏幕上就画多少 pt；免费版上限 26pt）。
    /// 若老版本存过旧的 popupFontSize（旧版渲染时偷偷 +6），自动按 +6 迁移保持视觉大小不变。
    var subtitleFontSize: CGFloat {
        get {
            access(keyPath: \.subtitleFontSize)
            let saved = UserDefaults.standard.double(forKey: Self.subtitleFontSizeKey)
            if saved > 0 {
                return min(max(CGFloat(saved), Self.subtitleFontSizeRange.lowerBound), Self.subtitleFontSizeRange.upperBound)
            }
            let legacy = UserDefaults.standard.double(forKey: "com.screentranslate.popupFontSize")
            if legacy > 0 {
                return min(max(CGFloat(legacy) + 6.0, Self.subtitleFontSizeRange.lowerBound), Self.subtitleFontSizeRange.upperBound)
            }
            return Self.defaultSubtitleFontSize
        }
        set {
            let clamped = min(max(newValue, Self.subtitleFontSizeRange.lowerBound), Self.subtitleFontSizeRange.upperBound)
            withMutation(keyPath: \.subtitleFontSize) {
                UserDefaults.standard.set(Double(clamped), forKey: Self.subtitleFontSizeKey)
            }
        }
    }

    // MARK: - Popup Font Size

    var popupFontSize: CGFloat {
        get {
            access(keyPath: \.popupFontSize)
            let value = UserDefaults.standard.double(forKey: "com.screentranslate.popupFontSize")
            return value > 0 ? value : 13.0
        }
        set {
            withMutation(keyPath: \.popupFontSize) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.popupFontSize")
            }
        }
    }

    // MARK: - Popup Font Name

    var popupFontName: String {
        get {
            access(keyPath: \.popupFontName)
            return UserDefaults.standard.string(forKey: "com.screentranslate.popupFontName") ?? "system"
        }
        set {
            withMutation(keyPath: \.popupFontName) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.popupFontName")
            }
        }
    }

    // MARK: - Popup Width Matching

    var matchPopupWidthToSelection: Bool {
        get {
            access(keyPath: \.matchPopupWidthToSelection)
            return UserDefaults.standard.object(forKey: "com.screentranslate.matchPopupWidthToSelection") as? Bool ?? false
        }
        set {
            withMutation(keyPath: \.matchPopupWidthToSelection) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.matchPopupWidthToSelection")
            }
        }
    }

    // MARK: - Menu Bar Icon

    /// 메뉴바 아이콘 표시 여부 키 (이슈 #3).
    /// MenuBarExtra(isInserted:)와 설정 토글은 @AppStorage로 이 키를 직접 관찰한다 —
    /// 시스템이 아이콘을 빼면서 바인딩을 바꾸는 경우에도 양쪽이 함께 따라가도록.
    nonisolated static let showMenuBarIconKey = "com.screentranslate.showMenuBarIcon"

    var showMenuBarIcon: Bool {
        get {
            access(keyPath: \.showMenuBarIcon)
            return UserDefaults.standard.object(forKey: Self.showMenuBarIconKey) as? Bool ?? true
        }
        set {
            withMutation(keyPath: \.showMenuBarIcon) {
                UserDefaults.standard.set(newValue, forKey: Self.showMenuBarIconKey)
            }
        }
    }

    // MARK: - 菜单栏命中率

    /// 实时翻译时在菜单栏图标旁显示预翻译命中率（免费功能，默认开启）
    nonisolated static let showHitRateInMenuBarKey = "com.yufanyi.showHitRateInMenuBar"

    // MARK: - 框选边框自动隐藏

    /// 实时翻译时自动隐藏框选边框，鼠标靠近边缘时才显现（默认关闭）
    nonisolated static let autoHideLiveBorderKey = "com.yufanyi.autoHideLiveBorder"

    var autoHideLiveBorder: Bool {
        get {
            access(keyPath: \.autoHideLiveBorder)
            return UserDefaults.standard.bool(forKey: Self.autoHideLiveBorderKey)
        }
        set {
            withMutation(keyPath: \.autoHideLiveBorder) {
                UserDefaults.standard.set(newValue, forKey: Self.autoHideLiveBorderKey)
            }
        }
    }

    // MARK: - 译文盖住原文

    /// 实时翻译时把中文字幕直接盖在框选的原文位置上（默认关闭，显示在框选区外侧）
    nonisolated static let coverOriginalTextKey = "com.yufanyi.coverOriginalText"
    /// 盖住原文模式下的遮罩不透明度（0.35...1.0，默认 0.75，避免过黑盖死游戏画面）
    nonisolated static let coverOriginalOpacityKey = "com.yufanyi.coverOriginalOpacity"
    nonisolated static let coverOriginalOpacityRange: ClosedRange<Double> = 0.35...1.0
    nonisolated static let defaultCoverOriginalOpacity: Double = 0.75

    var coverOriginalText: Bool {
        get {
            access(keyPath: \.coverOriginalText)
            return UserDefaults.standard.bool(forKey: Self.coverOriginalTextKey)
        }
        set {
            withMutation(keyPath: \.coverOriginalText) {
                UserDefaults.standard.set(newValue, forKey: Self.coverOriginalTextKey)
            }
        }
    }

    var coverOriginalOpacity: Double {
        get {
            access(keyPath: \.coverOriginalOpacity)
            guard let stored = UserDefaults.standard.object(forKey: Self.coverOriginalOpacityKey) as? Double else {
                return Self.defaultCoverOriginalOpacity
            }
            return min(max(stored, Self.coverOriginalOpacityRange.lowerBound), Self.coverOriginalOpacityRange.upperBound)
        }
        set {
            let clamped = min(max(newValue, Self.coverOriginalOpacityRange.lowerBound), Self.coverOriginalOpacityRange.upperBound)
            withMutation(keyPath: \.coverOriginalOpacity) {
                UserDefaults.standard.set(clamped, forKey: Self.coverOriginalOpacityKey)
            }
        }
    }

    // MARK: - 形近字容错

    /// 预翻译匹配时把认错的形近字（仁/化、つ/っ、ー/一 等）换回来再查。
    /// 默认关闭，需在设置中手动开启（有极小概率匹配到另一句）
    nonisolated static let lunaLookAlikeKey = "com.yufanyi.lunaLookAlike"

    // MARK: - 未命中机翻兜底

    /// 预翻译未命中时改用本地 Apple 翻译临时显示（默认关闭，不偷偷走机翻）
    nonisolated static let lunaFallbackTranslateKey = "com.yufanyi.lunaFallbackTranslate"

    var lunaFallbackTranslate: Bool {
        get {
            access(keyPath: \.lunaFallbackTranslate)
            return UserDefaults.standard.bool(forKey: Self.lunaFallbackTranslateKey)
        }
        set {
            withMutation(keyPath: \.lunaFallbackTranslate) {
                UserDefaults.standard.set(newValue, forKey: Self.lunaFallbackTranslateKey)
            }
        }
    }

    // MARK: - 预翻译字幕简繁

    nonisolated static let lunaSubtitleScriptKey = "com.yufanyi.lunaSubtitleScript"

    var lunaSubtitleScript: LunaSubtitleScript {
        get {
            access(keyPath: \.lunaSubtitleScript)
            let raw = UserDefaults.standard.string(forKey: Self.lunaSubtitleScriptKey) ?? LunaSubtitleScript.followTargetLanguage.rawValue
            return LunaSubtitleScript(rawValue: raw) ?? .followTargetLanguage
        }
        set {
            withMutation(keyPath: \.lunaSubtitleScript) {
                UserDefaults.standard.set(newValue.rawValue, forKey: Self.lunaSubtitleScriptKey)
            }
        }
    }

    /// 当前实时翻译是否应将预翻译字幕（含未命中/前缀标记）转为繁体中文
    var shouldConvertLunaSubtitleToTraditional: Bool {
        switch lunaSubtitleScript {
        case .followTargetLanguage:
            return targetLanguageCode == "zh-Hant"
        case .original:
            return false
        case .traditional:
            return true
        }
    }

    // MARK: - Onboarding

    var hasCompletedOnboarding: Bool {
        get {
            access(keyPath: \.hasCompletedOnboarding)
            return UserDefaults.standard.bool(forKey: "com.screentranslate.hasCompletedOnboarding")
        }
        set {
            withMutation(keyPath: \.hasCompletedOnboarding) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.hasCompletedOnboarding")
            }
        }
    }

    // MARK: - Drag Translate Mode

    var dragTranslateMode: String {
        get {
            access(keyPath: \.dragTranslateMode)
            return UserDefaults.standard.string(forKey: "com.screentranslate.dragTranslateMode") ?? "custom"
        }
        set {
            withMutation(keyPath: \.dragTranslateMode) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.dragTranslateMode")
            }
        }
    }

    // MARK: - Live Translate (Beta)

    /// 실시간 자막 번역 베타 — 꺼져 있으면 메뉴 항목이 숨고 단축키도 무시된다
    var liveTranslateEnabled: Bool {
        get {
            access(keyPath: \.liveTranslateEnabled)
            // Luna 版：实时翻译是唯一功能，始终开启
            return true
        }
        set {
            withMutation(keyPath: \.liveTranslateEnabled) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.liveTranslateEnabled")
            }
        }
    }

    // MARK: - Advanced

    var ocrTextPreprocessing: Bool {
        get {
            access(keyPath: \.ocrTextPreprocessing)
            return UserDefaults.standard.object(forKey: "com.screentranslate.ocrTextPreprocessing") as? Bool ?? true
        }
        set {
            withMutation(keyPath: \.ocrTextPreprocessing) {
                UserDefaults.standard.set(newValue, forKey: "com.screentranslate.ocrTextPreprocessing")
            }
        }
    }

    // MARK: - Computed Helpers

    var sourceLanguage: Locale.Language? {
        sourceLanguageCode == "auto" ? nil : Locale.Language(identifier: sourceLanguageCode)
    }

    var targetLanguage: Locale.Language {
        Locale.Language(identifier: targetLanguageCode)
    }

    // MARK: - System Language Detection

    /// 시스템 언어를 기반으로 기본 타겟 언어를 결정한다.
    /// 시스템 언어가 지원 목록에 있으면 해당 언어, 없으면 "ko" (가장 많은 사용자).
    static let defaultTargetLanguage: String = {
        let systemLang = Locale.current.language.languageCode?.identifier ?? "en"
        // 시스템 언어가 영어면 타겟을 자동 결정할 수 없으므로 "ko" 기본값 유지
        if systemLang == "en" { return "ko" }
        // 시스템 언어가 지원 목록에 있으면 그 언어를 타겟으로
        let supported = supportedLanguages.map(\.code)
        if supported.contains(systemLang) { return systemLang }
        // zh → zh-Hans 매핑
        if systemLang == "zh" {
            let script = Locale.current.language.script?.identifier ?? "Hans"
            return script == "Hant" ? "zh-Hant" : "zh-Hans"
        }
        return "ko"
    }()

    /// 시스템 언어가 지원 목록에 있는지 (영어 제외). 온보딩에서 자동 설정 vs 선택 UI 분기에 사용.
    static var systemLanguageIsSupported: Bool {
        let systemLang = Locale.current.language.languageCode?.identifier ?? "en"
        if systemLang == "en" { return false }
        if systemLang == "zh" { return true }
        return supportedLanguages.map(\.code).contains(systemLang)
    }

    // MARK: - Supported Languages

    static var supportedLanguages: [(code: String, name: String)] {
        let languages: [(code: String, name: String)] = [
        ("ko", "한국어"),
        ("en", "English"),
        ("ja", "日本語"),
        ("zh-Hans", "中文(简体)"),
        ("zh-Hant", "中文(繁體)"),
        ("fr", "Français"),
        ("de", "Deutsch"),
        ("es", "Español"),
        ("pt", "Português"),
        ("it", "Italiano"),
        ("ru", "Русский"),
        ("ar", "العربية"),
        ("nl", "Nederlands"),
        ("hi", "हिन्दी"),
        ("id", "Bahasa Indonesia"),
        ("pl", "Polski"),
        ("th", "ไทย"),
        ("tr", "Türkçe"),
        ("uk", "Українська"),
        ("vi", "Tiếng Việt"),
        ]
        let appLanguage = UserDefaults.standard.string(forKey: "com.screentranslate.appLanguage") ?? L10n.defaultLanguage
        guard appLanguage == "zh-Hans" || appLanguage == "zh-Hant" else { return languages }
        let locale = Locale(identifier: appLanguage == "zh-Hant" ? "zh-Hant-TW" : "zh-Hans")
        return languages.map { (code: $0.code, name: locale.localizedString(forIdentifier: $0.code) ?? $0.name) }
    }
}
