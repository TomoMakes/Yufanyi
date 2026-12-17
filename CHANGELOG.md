# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## 预翻译 for Mac

自 0.1.0 起，本仓库以「预翻译 for Mac」发布，更新记录如下；再往下为上游 ScreenTranslate 的原始记录。

### [0.1.7-beta] - 2026-12-17

**新增**
- **长篇资料翻页支持前半页与中间页**：报纸、档案等几百字合并在一条预翻译记录里、游戏内分多页显示的内容，现在只要当前页完整显示且在库内唯一对应，第一页和中间页也能翻出译文，同时避免普通台词逐字出现时误配。
- **主角改名自动识别与极简设置**：改了主角名直接开玩，遇到 2 句不同带名台词时会在屏幕上方弹出单行小条一键启用；设置页词库旁「主角改名」默认只需填新名字，支持单字女主名自动识别中文字幕，修改后实时生效。
- **译文简繁切换**：设置页提供「简体中文 / 繁體中文」单一开关，只改字幕显示不动原词库，纯预翻译切繁体不再弹出系统语言包下载。
- **译文逐行贴合覆盖**：优化「译文盖住原文」排版，按原文每一行的实际位置逐行贴合盖住，段落与字号显示更自然。

**改进**
- **设置页与菜单栏精简**：设置页重构为「常用 / 更多」两页，去掉冗余开关；字幕字号范围统一为 `14pt – 26pt` 且调节时实时刷新；菜单栏顶部高亮「开始实时翻译」，精简重复项，更新提醒合并进「联系作者 / 获取更新…」。
- **识别与匹配增强**：优化逐字显示防抖、多行重复识别过滤，以及片假名 `ウ/ヴ` 叠丢引号与形近字叠丢弯引号容错，冲突拦截保持零误配。

### [0.1.6-beta] - 2026-12-08

**改进**
- 增强实时翻译多类 OCR 误读容错：支持严格点数小假名与省略号上下文消歧、短句省略号促音及 `……。！` 误读、双破折号 `＝`/`一`/`―` 变体、角括号与换行闭合引号，以及常见形近字（如 `柘`→`拓`）替换，提升命中率同时保持零误配拦截。
- 优化后台提示浮窗自动关闭的兜底逻辑，避免窗口动画回调跳过时滞留。
- 补充防崩溃边界测试套件与发版前自动化门禁检查脚本。

### [0.1.5-beta] - 2026-11-30

**修复**
- 修复实时翻译备选读法比对（编辑距离计算）遇到空串/全角空格时的边界越界闪退隐患。
- 修复尾标点匹配中跨字符串索引切片风险，改用安全前缀裁剪。
- 优化后台版本检查访问 `AppVersion` 时的并发安全性。

### [0.1.4-beta] - 2026-11-25

**新增**
- 重做菜单栏交互：可直接从菜单栏切换已导入的预翻译库、删除旧库或导入新 `.sqlite`，实时翻译期间切库自动保留选区重启。
- 内置后台轻量版本检查：启动后静默检查一次（之后每 24 小时检查一次），断网零打扰；发现新版时菜单栏显示蓝色 `NEW` 提醒，弹窗提供百度网盘与 GitHub 下载入口。

**改进**
- 修复 5 类实机高频漏翻：双破折号 `——` 读成单「一/ー」、双撇引号 `〝…〟` 与 `ミ` 误读、双书名号 `≪…≫` 读成「く…>」、长段分页与折行漏尾字、4 字小假名读成大假名。

### [0.1.3-beta] - 2026-11-20

**新增**
- 新增「自动隐藏框选边框」开关（默认关闭）：实时翻译时隐藏青色框选边框，鼠标移到选区边缘时自动显现边框与控制栏。
- 新增「未命中时使用本地 Apple 翻译兜底」开关（默认关闭）：兜底译文明确标注「［机翻兜底］」，命中率统计与未命中保存照常记录。

**改进**
- 自动播放（AUTO）短句确定命中时走单帧更快出字幕。
- 修复句首破折号漏读或读歪、破折号后句号读成字母、省略号内促音漏认、尖括号与不配对括号、大小假名、长角色名与振假名前缀、大空格后半句误滤等问题；短句候选门槛降到 5 字，形近字容错同时兼容漏引号与破折号。

### [0.1.2-beta] - 2026-11-15

**新增**
- 自动保存未命中画面（默认关闭，位于设置「高级」页；命中率过低时也可在菜单栏直接开启）：实时翻译未命中时将框选画面与识别文字保存到桌面「预翻译问题反馈」文件夹，按预翻译库分目录存放，每个库最多保留最近 500 条。
- 一键复制问题说明（设置「高级」页与菜单栏）：将当前库名、软件与系统版本、本次命中率及最近未命中句子整理为纯文本，方便反馈排查。

**改进**
- 未命中时对同一帧自动换用反色、灰度高对比度、缩小等图像处理再次识别，仅在整句对上预翻译库时采用，改善细描边字体的识别率。
- 文字逐字显示或淡入过程中识别结果持续变化时继续重认（每屏最多 12 次），避免停留在半截字或错字状态。
- 兼容省略号被识别为多种圆点符号、点数有误同时整段破折号漏读、句尾标点误读或漏读、开头引号被误认为字母或数字，以及波浪号与弯引号的等价匹配。
- 支持同一行内连续两条台词拆分匹配，以及方括号人名标签分离。
- 过滤同一行内因大空格被重复识别出的前半句、不含日文的界面文字，以及仅有省略号或括号符号的画面（不再弹出未命中提示）。
- 开启「形近字容错」时，10 字及以上短句在无其他相近译文冲突的前提下允许 1 个字的容错。

**说明**
- 目前主要适合屏幕下方有对话框、一次显示一两句的视觉小说；整屏铺满文字、逐行追加类的游戏暂不适合。

### [0.1.1-beta] - 2026-11-09

**新增**
- 菜单栏显示本次实时翻译的命中率；命中率过低时显示提示符号，提醒检查预翻译库是否与游戏一致。可在设置中关闭。
- 预翻译库改为导入制：导入时复制到软件内，原文件可移动或删除；目前最多保存 2 个库，可随时切换。0.1.0 中选择过的库会自动导入。
- 界面支持繁体中文；系统语言为繁体时默认显示繁体。
- 菜单栏新增「联系作者…」，列出反馈与获取新版本的方式。
- 「形近字容错」选项（默认关闭）：识别把个别字认成形近字时，换回后再查找译文。

**改进**
- 识别语言固定为日文，避免汉字较多的句子被当作中文识别而漏掉假名。
- 识别结果未匹配时，即使画面看似未变也会重新识别，避免字幕在文字淡入、逐字显示的过程中停留在误读的结果上。
- 字幕刚出现、尚待确认时缩短识别间隔，自动播放时停留较短的句子也能及时显示。
- 34 字以上的长句允许两个字的识别误差，前提是库中没有其他译文与之接近。
- 行尾破折号被漏读、同一行在破折号处断开时，仍能匹配到原句。
- 过滤背景中的零散碎字。

**说明**
- 所有容错规则在遇到多条译文不同的候选时均判为未命中，宁可显示原文，也不显示可能错误的译文。
- 更新后需在「系统设置 → 隐私与安全性 → 录屏与系统录音」中移除旧条目，并为新版本重新授权。

## [1.6.0] - 2026-09-29

### Highlights

- 🎬 Live Translate (beta): keeps translating subtitles burned into videos and games — turn it on in Settings → Advanced → Beta Features
- 🙈 Hide the menu bar icon if you only use shortcuts — open ScreenTranslate again to bring up Settings

### Added

- Option to hide the menu bar icon (Settings → General → App). Shortcuts keep working, and opening ScreenTranslate again brings up Settings. Thanks to @ianmeowmeow for the suggestion (#3)
- Opening ScreenTranslate while it's already running now opens Settings — handy if macOS hides the icon from the menu bar
- Settings now include Open History, About, and Quit, so everything in the menu bar menu is reachable without the icon
- Live Translate (beta): keeps translating the text in an area you choose — handy for subtitles burned into videos or games. Turn it on in Settings → Advanced → Beta Features. Uses Apple Translation only; protected videos can't be captured. Thanks to @sickerin for the original idea and prototype (#4)

### Changed

- Settings now opens right below the menu bar icon on the display you're using. Previously it could open mid-screen with its bottom cut off

## [1.5.3] - 2026-09-07

### Highlights

- 🔧 Stability update fixing 30+ issues: stuck "Translating..." popups, clipboard losing images and files, shortcut double-firing, and more
- 🇰🇷 Korean input: pressing Enter while composing text now works correctly in Quick Translate
- 🖱️ Drag translate via its shortcut works again in PDF viewers and browsers

### Fixed

- Popup could stay stuck on "Translating..." forever when a new capture started while the previous translation was still running
- Translation requests now time out after 30 seconds instead of spinning indefinitely
- Drag translate could run multiple times per shortcut press after toggling the Cmd+C+C option
- Cmd+C fallback no longer wipes images, files, or rich text from the clipboard
- Pressing the capture shortcut twice quickly no longer leaves a stuck full-screen overlay
- Translation history is now stored in the app's own folder; a corrupted history recovers instead of silently disappearing
- Closing onboarding with the window button after choosing a language no longer skips onboarding permanently
- Imported fonts stay in the font list after restart
- Clicking a recent translation while the history window is open now expands that entry
- Screen capture excludes the app's own popup so it can't be picked up by OCR
- DeepL: specifying Chinese or Portuguese as the source language no longer fails with HTTP 400
- Popup stays below the menu bar and above the Dock when placed near screen edges
- Clicking without dragging on the selection overlay now cancels it
- Keychain save failures now show an alert instead of failing silently
- Cancelled cloud-engine translations no longer leave a failed entry in history
- Cloud engines (DeepL, Google, Azure) now explain offline, timeout, and unreachable-server errors instead of showing raw error codes
- Quick Translate keyboard actions (Enter, ⌘⇧C, ⌘/) no longer depend on window focus timing
- Quick Translate: pressing Enter while an IME composition is in progress (e.g. Korean) now commits the text instead of translating with the last word missing
- Drag translate via its shortcut now waits for modifier keys to be released before simulating ⌘C, fixing empty results in apps that don't support text-selection accessibility (PDF viewers, some browsers)
- Unexpected cloud-engine HTTP errors are now shown in the app language instead of raw English
- Quick Translate keeps the selected languages when the panel is reopened
- Language pack status in Settings and onboarding loads in parallel and no longer flickers between states
- Onboarding shows a clear message for unsupported languages instead of an endless spinner
- History window can now use the full window size when resized
- "Copied" badge no longer disappears early when the copy button is pressed repeatedly
- About window version and copyright text are localized
- Status icons in Settings and History now have accessibility labels
- When another translation starts while one is still running, the earlier popup now explains why it stopped instead of vanishing

### Changed

- Unit tests run on every push and pull request via GitHub Actions
- Third-party GitHub Actions are pinned to commit SHAs
- Strict concurrency checking enabled for the app target
- Date in history timestamps follows the system locale's day/month order

## [1.5.2] - 2026-03-31

### Highlights

- 🔧 Settings window now appears below the menu bar instead of screen center
- 🔧 Cmd+C+C and drag translate now prompt for Accessibility permission automatically

### Improved

- Settings window positioned below menu bar, centered horizontally
- Removed unnecessary scroll in Advanced settings tab
- Accessibility permission auto-registration via `AXIsProcessTrustedWithOptions` for Cmd+C+C and drag translate
- CI: Setup Python before awscli install to fix PEP 668 on macOS 26 runner

### Fixed

- Cmd+C+C silently failing without Accessibility permission — now shows permission dialog

## [1.5.1] - 2026-03-31

### Improved

- TelemetryDeck event consolidation — merged doubleCopy into dragTranslation event
- CI runner upgraded to macOS 26

## [1.5.0] - 2026-03-21

### Highlights

- 🆕 Quick Translate — press `Cmd+Shift+E` to open a mini translation panel, type text and get instant translation
- 🆕 Cmd+C+C translation — press `Cmd+C` twice quickly to translate copied text
- 🔧 Default shortcuts changed: `Cmd+E` for screen translate, `Cmd+Shift+E` for Quick Translate

### Added

- Quick Translate floating panel with language swap, auto-copy, and keyboard-driven workflow (Enter to translate, Shift+Enter for new line, Cmd+/ to swap languages)
- Cmd+C+C drag translation — double-press copy to trigger translation from clipboard
- Translation history auto-trim (keeps latest 50 records)

### Improved

- Default shortcuts changed to `Cmd+E` (screen translate) and `Cmd+Shift+E` (Quick Translate)
- "Check for Updates" button moved from menu bar to Settings
- About window padding auto-adjusted to content size
- Popup width setting description simplified
- Recent translations text truncated to 40 characters in menu bar

### Fixed

- Quick Translate keyboard shortcuts not working on first launch (callback registration retry)

## [1.4.3] - 2026-03-17

### Highlights

- 🆕 Custom font for translation popup — choose from 8 built-in Noto Sans fonts or use system default
- 🔧 New menu bar icon design (viewfinder bracket + T_)
- 🔧 Better error message when auto-detect language fails, with quick settings button

### Added

- Custom font picker for translation popup (8 Noto Sans fonts: CJK JP/KR/SC/TC, Arabic, Devanagari, Thai, Hebrew)
- Friendly error message with "Open Settings" button when auto-detect language fails

### Improved

- Menu bar icon changed from SF Symbol to custom template image (viewfinder bracket + T_ design)
- ModelContainer initialization: graceful recovery instead of fatalError (delete stale DB → reinit → in-memory fallback)
- TranslationCoordinator refactored to AsyncStream-based state propagation
- LanguagePackManager: O(n) English-first optimized path for language status checking
- Dependency injection restored in TranslationCoordinator (removed direct AppSettings reference)
- Multiple utility extractions: Clipboard, DateFormatting, APIKeySection component
- TranslationPopupWindow magic numbers extracted + animation/clamping helpers separated

### Fixed

- Settings/About/History windows no longer rise above other apps during translation

## [1.4.2] - 2026-03-10

### Highlights

- 🆕 Popup width toggle — match popup width to selection area or auto-adjust by text length
- 🔧 Settings reorganized into General / Advanced tabs

### Added

- Popup width matching toggle in Settings (default: off, adjusts by text length)

### Improved

- Settings reorganized into two tabs: General (languages, shortcuts, app) and Advanced (engine, popup, other)
- Capture overlay crosshair cursor now appears instantly (AppKit-based)

### Fixed

- Screen capture overlay no longer re-activates when already active
- Capture overlay completion handler safety improvements
- CI archive now uses Developer ID certificate only

## [1.4.1] - 2026-03-07

### Highlights

- 🆕 Popup font size setting — adjust translation popup text size (11pt to 20pt)

### Added

- Popup font size setting in General section (stepper, 11-20pt, default 13pt)
- Dynamic popup size calculation based on font size

## [1.4.0] - 2026-03-06

### Highlights

- 🆕 Text Selection Translation — select text in any app, press shortcut to translate instantly (no OCR needed)
- 🔧 Sparkle update dialog now shows release highlights with GitHub link

### Added

- Text selection translation (`Cmd+Option+Z`) — translate selected text directly without screen capture
- Sparkle update dialog HTML release notes with Highlights section
- Changelog Highlights extraction for Sparkle (`extract_changelog.sh --highlights`)
- GitHub release link in Sparkle update dialog (`fullReleaseNotesLink`)

### Improved

- Popup position stability (top-left anchor fixed when height changes)
- TextGrabber safety (clipboard backup/restore, CoreFoundation cast guard separation)
- Settings shortcut label renamed to "Screen Translate Shortcut"
- README updated with two translation modes (screen capture + text selection)

## [1.3.1] - 2026-03-05

### Added

- Engine inline descriptions in Settings (shows engine type and API key requirement)
- Engine status icons in translation engine picker (key status at a glance)
- Engine setup guide link for cloud engines (opens website engines page)
- Help tooltips on 6 settings controls (hover to see description)
- External links section in About window (Website, Engines Guide, Privacy Policy, GitHub)

### Improved

- Language pack download UX in Settings and Onboarding (progress indicator, elapsed time, hints)

## [1.3.0] - 2026-03-05

### Added

- Popup window resize via bottom-right drag grip
- Expanded supported languages to 20 (Arabic, Dutch, Hindi, Indonesian, Polish, Portuguese, Romanian, Swedish, Thai, Turkish, Ukrainian, Vietnamese added)
- OCR preprocessing: preserve line breaks for bullet/numbered lists

### Improved

- Onboarding UI refinement and X button behavior change
- History timestamps now use smart format (relative for recent, date for older)
- Test suite expanded from 17 to 79 tests

### Changed

- Default shortcut changed from Ctrl+Shift+T to Cmd+Shift+T

## [1.2.1] - 2026-03-04

### Added

- OCR paragraph break detection (preserves paragraph structure in multi-paragraph text)

### Improved

- Popup UX: auto-copy feedback, drag position retention, accessibility support, precise text height measurement

### Changed

- License changed from MIT to GPL v3
- Updated README with BYOK engine info and revised project description
- Removed unnecessary files from git tracking (website, local scripts)
- Public CHANGELOG converted to English

## [1.2.0] - 2026-03-04

### Added

- Auto-copy translation to clipboard (configurable, enabled by default)
- First-launch onboarding (shortcut setup + language pack download)
- BYOK translation engines (DeepL, Google Cloud Translation, Microsoft Azure Translator)
- OCR text preprocessing (line break merging for natural sentence flow)

### Improved

- Reduced "Copied" feedback duration (1.5s → 0.5s)
- Improved DeepL translation quality (split_sentences nonewlines parameter)

### Fixed

- Popup window not appearing above other apps
- Sparkle update check error (CFBundleVersion mismatch)
- Improved API key error messages

## [1.1.1] - 2026-03-04

### Added

- Contact email in About window
- README.md

### Fixed

- Unnecessary files included in DMG (DistributionSummary.plist, ExportOptions.plist, Packaging.log)
- OCR/translation engine name i18n in Settings

## [1.1.0] - 2026-03-03

### Added

- TelemetryDeck SDK integration (privacy-first analytics)
  - `appLaunched` signal (DAU/MAU tracking)
  - `translationCompleted` signal (feature usage)
- Auto-copy latest DMG in CI (stable download URL)

### Fixed

- CI archive signing error (added API Key authentication flags)
- Xcode 16.4 concurrency error (added @MainActor to AppOrchestrator)

## [1.0.0] - 2026-03-03

### Added

- Update check button disabled state in menu bar and About window
- Release notes display in Sparkle update dialog

## [0.0.1] - 2026-03-03

### Added

- Screen capture with region selection overlay
- OCR text recognition (Apple Vision)
- Translation pipeline (Apple Translation, on-device)
- Translation popup with copy, close, original text toggle
- Menu bar app (MenuBarExtra)
- Translation history with SwiftData persistence
- Recent translations submenu in menu bar
- Language pack management with download status
- Source/target language selection with swap button
- Auto-detect source language
- Keyboard shortcut for translation (customizable)
- App language setting (English / Korean)
- Launch at login toggle
- About window with version info
- Check for Updates menu item (Sparkle)
- Sparkle auto-update framework integration
- DMG distribution with code signing and notarization
- GitHub Actions CI/CD pipeline

### Fixed

- Drag not working after keyboard shortcut
- Continuous translation stopping unexpectedly
- Popup flickering on repeated translations
