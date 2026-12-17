import Foundation
import Testing
@testable import ScreenTranslate

/// AppSettings의 순수 데이터 및 기본값 검증.
/// UserDefaults를 수정하는 테스트는 상태 오염 방지를 위해 직렬 실행한다.
extension SerializedDefaultsSuite {
@Suite struct AppSettingsTests {

    // MARK: - 지원 언어 목록 (순수 데이터)

    @Test("supportedLanguages contains 20 languages")
    func supportedLanguagesCount() {
        #expect(AppSettings.supportedLanguages.count == 20)
    }

    @Test("supportedLanguages codes are unique")
    func supportedLanguagesUnique() {
        let codes = AppSettings.supportedLanguages.map(\.code)
        #expect(codes.count == Set(codes).count, "중복 언어 코드가 있으면 안 된다")
    }

    @Test("supportedLanguages names are non-empty")
    func supportedLanguagesNames() {
        for lang in AppSettings.supportedLanguages {
            #expect(!lang.name.isEmpty, "\(lang.code) 언어 이름이 비어있다")
        }
    }

    // MARK: - UserDefaults 기본값

    @Test("default translationProviderName is Apple Translation")
    func defaultTranslationProviderName() {
        let key = "com.screentranslate.translationProviderName"
        let saved = UserDefaults.standard.string(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        UserDefaults.standard.removeObject(forKey: key)
        #expect(AppSettings.shared.translationProviderName == .apple)
    }

    @Test("default ocrTextPreprocessing is true")
    func defaultOcrTextPreprocessing() {
        let key = "com.screentranslate.ocrTextPreprocessing"
        let saved = UserDefaults.standard.object(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        UserDefaults.standard.removeObject(forKey: key)
        #expect(AppSettings.shared.ocrTextPreprocessing == true)
    }

    @Test("default autoCopyToClipboard is true")
    func defaultAutoCopyToClipboard() {
        let key = "com.screentranslate.autoCopyToClipboard"
        let saved = UserDefaults.standard.object(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        UserDefaults.standard.removeObject(forKey: key)
        #expect(AppSettings.shared.autoCopyToClipboard == true)
    }

    // 预翻译库都是日语→中文，源语言固定日语（2026-11-06 定）
    @Test("sourceLanguageCode is always Japanese")
    func defaultSourceLanguageCode() {
        let key = "com.screentranslate.sourceLanguageCode"
        let saved = UserDefaults.standard.string(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        UserDefaults.standard.removeObject(forKey: key)
        #expect(AppSettings.shared.sourceLanguageCode == "ja")
    }

    @Test("default showMenuBarIcon is true")
    func defaultShowMenuBarIcon() {
        let key = AppSettings.showMenuBarIconKey
        let saved = UserDefaults.standard.object(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        UserDefaults.standard.removeObject(forKey: key)
        #expect(AppSettings.shared.showMenuBarIcon == true)
    }

    @Test("showMenuBarIcon reads what @AppStorage writes under the same key")
    func showMenuBarIconSharesKeyWithAppStorage() {
        let key = AppSettings.showMenuBarIconKey
        let saved = UserDefaults.standard.object(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        // 키 문자열이 바뀌면 이미 아이콘을 숨긴 사용자의 설정이 사라진다
        #expect(key == "com.screentranslate.showMenuBarIcon")
        UserDefaults.standard.set(false, forKey: key)  // @AppStorage가 쓰는 경로와 같다
        #expect(AppSettings.shared.showMenuBarIcon == false)
    }

    @Test("default autoHideLiveBorder is false and shares key with @AppStorage")
    func autoHideLiveBorderDefaultAndKey() {
        let key = AppSettings.autoHideLiveBorderKey
        let saved = UserDefaults.standard.object(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        #expect(key == "com.yufanyi.autoHideLiveBorder")
        UserDefaults.standard.removeObject(forKey: key)
        #expect(AppSettings.shared.autoHideLiveBorder == false)
        UserDefaults.standard.set(true, forKey: key)
        #expect(AppSettings.shared.autoHideLiveBorder == true)
    }

    @Test("default coverOriginalText is false and shares key with @AppStorage")
    func coverOriginalTextDefaultAndKey() {
        let key = AppSettings.coverOriginalTextKey
        let saved = UserDefaults.standard.object(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        #expect(key == "com.yufanyi.coverOriginalText")
        UserDefaults.standard.removeObject(forKey: key)
        #expect(AppSettings.shared.coverOriginalText == false)
        UserDefaults.standard.set(true, forKey: key)
        #expect(AppSettings.shared.coverOriginalText == true)
    }

    @Test("coverOriginalOpacity defaults to 0.75, clamps to 0.35...1.0, and shares key with @AppStorage")
    func coverOriginalOpacityDefaultAndClamp() {
        let key = AppSettings.coverOriginalOpacityKey
        let saved = UserDefaults.standard.object(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        #expect(key == "com.yufanyi.coverOriginalOpacity")
        UserDefaults.standard.removeObject(forKey: key)
        #expect(AppSettings.shared.coverOriginalOpacity == 0.75)

        AppSettings.shared.coverOriginalOpacity = 0.1
        #expect(AppSettings.shared.coverOriginalOpacity == 0.35)
        AppSettings.shared.coverOriginalOpacity = 1.5
        #expect(AppSettings.shared.coverOriginalOpacity == 1.0)
        UserDefaults.standard.set(0.6, forKey: key)
        #expect(AppSettings.shared.coverOriginalOpacity == 0.6)
    }

    // 预翻译 for Mac：实时翻译是唯一功能，始终开启（2026-11-06 定），存了 false 也不关
    @Test("live translate is always on, whatever is stored")
    func defaultLiveTranslateEnabled() {
        let key = "com.screentranslate.liveTranslateEnabled"
        let saved = UserDefaults.standard.object(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        UserDefaults.standard.removeObject(forKey: key)
        #expect(AppSettings.shared.liveTranslateEnabled == true)
        UserDefaults.standard.set(false, forKey: key)
        #expect(AppSettings.shared.liveTranslateEnabled == true)
    }

    // MARK: - Computed Properties

    @Test("a stored auto still gives Japanese")
    func sourceLanguageAuto() {
        let key = "com.screentranslate.sourceLanguageCode"
        let saved = UserDefaults.standard.string(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        UserDefaults.standard.set("auto", forKey: key)
        #expect(AppSettings.shared.sourceLanguage?.minimalIdentifier == "ja")
    }

    @Test("another stored language still gives Japanese")
    func sourceLanguageSpecific() {
        let key = "com.screentranslate.sourceLanguageCode"
        let saved = UserDefaults.standard.string(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        UserDefaults.standard.set("en", forKey: key)
        let lang = AppSettings.shared.sourceLanguage
        #expect(lang != nil)
        #expect(lang?.minimalIdentifier == "ja")
    }

    @Test("targetLanguage returns Locale.Language from targetLanguageCode")
    func targetLanguageComputed() {
        let key = "com.screentranslate.targetLanguageCode"
        let saved = UserDefaults.standard.string(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        UserDefaults.standard.set("ja", forKey: key)
        #expect(AppSettings.shared.targetLanguage.minimalIdentifier == "ja")
    }

    // MARK: - Popup Font Name

    @Test("default popupFontName is system")
    func defaultPopupFontName() {
        let key = "com.screentranslate.popupFontName"
        let saved = UserDefaults.standard.string(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        UserDefaults.standard.removeObject(forKey: key)
        #expect(AppSettings.shared.popupFontName == "system")
    }

    @Test("popupFontName persists custom value")
    func popupFontNamePersists() {
        let key = "com.screentranslate.popupFontName"
        let saved = UserDefaults.standard.string(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        AppSettings.shared.popupFontName = "pretendard"
        #expect(UserDefaults.standard.string(forKey: key) == "pretendard")
    }

    @Test("subtitleFontSize aligns display with rendered size, caps at 26pt, and migrates legacy value")
    func subtitleFontSizeAlignmentAndMigration() {
        let newKey = AppSettings.subtitleFontSizeKey
        let legacyKey = "com.screentranslate.popupFontSize"
        let savedNew = UserDefaults.standard.object(forKey: newKey)
        let savedLegacy = UserDefaults.standard.object(forKey: legacyKey)
        defer {
            if let savedNew { UserDefaults.standard.set(savedNew, forKey: newKey) }
            else { UserDefaults.standard.removeObject(forKey: newKey) }
            if let savedLegacy { UserDefaults.standard.set(savedLegacy, forKey: legacyKey) }
            else { UserDefaults.standard.removeObject(forKey: legacyKey) }
        }

        // 默认 19pt（与旧版默认 13 + 6 一致）
        UserDefaults.standard.removeObject(forKey: newKey)
        UserDefaults.standard.removeObject(forKey: legacyKey)
        #expect(AppSettings.shared.subtitleFontSize == 19)

        // 旧版拉满 20 → 自动无缝迁移成 26pt，视觉大小不变
        UserDefaults.standard.set(20.0, forKey: legacyKey)
        #expect(AppSettings.shared.subtitleFontSize == 26)

        // 上下限锁在 14...26pt
        AppSettings.shared.subtitleFontSize = 32
        #expect(AppSettings.shared.subtitleFontSize == 26)
        AppSettings.shared.subtitleFontSize = 10
        #expect(AppSettings.shared.subtitleFontSize == 14)
    }

    @Test("useLunaPretranslation is always true even if false is stored")
    func useLunaPretranslationAlwaysTrue() {
        let key = "com.screentranslate.useLunaPretranslation"
        let saved = UserDefaults.standard.object(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        UserDefaults.standard.removeObject(forKey: key)
        #expect(AppSettings.shared.useLunaPretranslation == true)
        UserDefaults.standard.set(false, forKey: key)
        #expect(AppSettings.shared.useLunaPretranslation == true)
    }

    @Test("default lunaFallbackTranslate is false and shares key with AppStorage")
    func lunaFallbackTranslateDefaultAndKey() {
        let key = AppSettings.lunaFallbackTranslateKey
        let saved = UserDefaults.standard.object(forKey: key)
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: key) }
            else { UserDefaults.standard.removeObject(forKey: key) }
        }

        UserDefaults.standard.removeObject(forKey: key)
        #expect(AppSettings.shared.lunaFallbackTranslate == false)
        UserDefaults.standard.set(true, forKey: key)
        #expect(AppSettings.shared.lunaFallbackTranslate == true)
    }
}
}
