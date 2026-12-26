// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/**
 * 設定の既定値。
 *
 * ``dictionary`` を起動時にUserDefaultsに登録するので、保存された値がない設定はこの値になる。
 * SettingsViewModelのプロパティの初期値もここを参照し、保存された値が不正なときやプレビューで使う。
 */
@MainActor enum SettingsDefaults {
    static let dictionaries: [DictSetting] = []
    static let directModeBundleIdentifiers: [String] = []
    static let selectedInputSource = InputSource.defaultInputSourceId
    static let showAnnotation = true
    static let inlineCandidateCount = 3
    static let selectCandidateKeys = SelectCandidateKeys.default
    static let workarounds: [WorkaroundApplication] = [
        WorkaroundApplication(bundleIdentifier: "net.kovidgoyal.kitty", insertBlankString: true, treatFirstCharacterAsMarkedText: false, showMarkerWhenEmpty: true),
        WorkaroundApplication(bundleIdentifier: "jp.naver.line.mac", insertBlankString: true, treatFirstCharacterAsMarkedText: false, showMarkerWhenEmpty: false),
        WorkaroundApplication(bundleIdentifier: "org.alacritty", insertBlankString: true, treatFirstCharacterAsMarkedText: false, showMarkerWhenEmpty: true),
        WorkaroundApplication(bundleIdentifier: "co.zeit.hyper", insertBlankString: false, treatFirstCharacterAsMarkedText: true, showMarkerWhenEmpty: true),
    ]
    // NSFont.preferredFont(forTextStyle: .body).pointSize と同じサイズ
    static let candidatesFontSize = 13
    static let annotationFontSize = 13
    static let skkservClient = SKKServDictSetting(
        enabled: false,
        address: "127.0.0.1",
        port: 1178,
        requestEncoding: .japaneseEUC,
        responseEncoding: .japaneseEUC,
        saveToUserDict: true,
        enableCompletion: false)
    static let findCompletionFromAllDicts = false
    /// デフォルトのキーバインド以外のセット
    static let keyBindingSets: [KeyBindingSet] = []
    static let selectedKeyBindingSet = KeyBindingSet.defaultKeyBindingSet
    static let enterNewLine = false
    static let showCompletion = true
    static let systemDict: SystemDict.Kind = .daijirin
    static let selectingBackspace: SelectingBackspace = .default
    static let punctuation: Punctuation = .default
    static let privateMode = false
    static let ignoreUserDictInPrivateMode = false
    static let showInputModePanel = true
    static let showsMarkedTextMarker = true
    static let candidateListDirection: CandidateListDirection = .vertical
    static let dateYomis: [DateConversion.Yomi] = [
        DateConversion.Yomi(yomi: "きょう", relative: .now),
        DateConversion.Yomi(yomi: "きのう", relative: .yesterday),
        DateConversion.Yomi(yomi: "あした", relative: .tomorrow),
        DateConversion.Yomi(yomi: "today", relative: .now),
        DateConversion.Yomi(yomi: "yesterday", relative: .yesterday),
        DateConversion.Yomi(yomi: "tomorrow", relative: .tomorrow),
    ]
    static let dateConversions: [DateConversion] = [
        DateConversion(format: "yyyy/MM/dd", locale: .enUS, calendar: .gregorian),
        DateConversion(format: "yyyy-MM-dd", locale: .enUS, calendar: .gregorian),
        DateConversion(format: "yyyy年M月d日", locale: .enUS, calendar: .gregorian),
        DateConversion(format: "Gy年M月d日", locale: .jaJP, calendar: .japanese),
    ]
    static let showCandidateForCompletion = true
    static let fixedCompletionByPeriod = true
    static let registerKatakana = false
    static let ignoreLeadingSpacesWhenRegistering = true
    static let backToSelectingFromRegistering = false
    static let yomiCompletionByTabInRegistering = false
    /// 空文字列はSystem Font
    static let candidatesFontFamily = ""
    static let overridesCandidatesBackgroundColor = false
    /// 背景色。ColorEncodingの形式
    static let candidatesBackgroundColor = "#FFFFFF"
    /// 空文字列はSystem Font
    static let annotationFontFamily = ""
    static let overridesAnnotationBackgroundColor = false
    /// 背景色。ColorEncodingの形式
    static let annotationBackgroundColor = "#FFFFFF"
    static let kanaRule = "kana-rule.conf"
    static let inputModeColorSets: [InputMode: InputModeColorSet] = Dictionary(uniqueKeysWithValues: InputMode.allCases.map { ($0, .defaultColorSet) })
    static let skkservAutoDisableThreshold = 3
    static let displayCandidateCount = 9
    static let completionConfirmationTimeLimit = 500
    static let syncSettingsWithiCloud = false
    // 意図しない設定がiCloudに送られないよう、標準ではどのカテゴリも同期しない。
    // 一度iCloudに保存した設定は同期を外しても消えないので、
    // ユーザーが設定画面で選んだものだけを同期する。
    static let syncedSettingsCategories: Set<SettingsSync.Category> = []
    static let syncUserDictWithiCloud = false

    /// UserDefaultsに登録する既定値
    static var dictionary: [String: Any] {
        [
            UserDefaultsKeys.dictionaries: dictionaries.map { $0.encode() },
            UserDefaultsKeys.directModeBundleIdentifiers: directModeBundleIdentifiers,
            UserDefaultsKeys.selectedInputSource: selectedInputSource,
            UserDefaultsKeys.showAnnotation: showAnnotation,
            UserDefaultsKeys.inlineCandidateCount: inlineCandidateCount,
            UserDefaultsKeys.selectCandidateKeys: selectCandidateKeys,
            UserDefaultsKeys.workarounds: workarounds.map { $0.encode() },
            UserDefaultsKeys.candidatesFontSize: candidatesFontSize,
            UserDefaultsKeys.annotationFontSize: annotationFontSize,
            UserDefaultsKeys.skkservClient: skkservClient.encode(),
            UserDefaultsKeys.findCompletionFromAllDicts: findCompletionFromAllDicts,
            UserDefaultsKeys.keyBindingSets: keyBindingSets.map { $0.encode() },
            UserDefaultsKeys.selectedKeyBindingSetId: selectedKeyBindingSet.id,
            UserDefaultsKeys.enterNewLine: enterNewLine,
            UserDefaultsKeys.showCompletion: showCompletion,
            UserDefaultsKeys.systemDict: systemDict.rawValue,
            UserDefaultsKeys.selectingBackspace: selectingBackspace.rawValue,
            UserDefaultsKeys.punctuation: punctuation.rawValue,
            UserDefaultsKeys.privateMode: privateMode,
            UserDefaultsKeys.ignoreUserDictInPrivateMode: ignoreUserDictInPrivateMode,
            UserDefaultsKeys.showInputModePanel: showInputModePanel,
            UserDefaultsKeys.showsMarkedTextMarker: showsMarkedTextMarker,
            UserDefaultsKeys.candidateListDirection: candidateListDirection.rawValue,
            UserDefaultsKeys.dateConversions: [
                "yomis": dateYomis.map { $0.encode() },
                "conversions": dateConversions.map { $0.encode() },
            ],
            UserDefaultsKeys.showCandidateForCompletion: showCandidateForCompletion,
            UserDefaultsKeys.fixedCompletionByPeriod: fixedCompletionByPeriod,
            UserDefaultsKeys.registerKatakana: registerKatakana,
            UserDefaultsKeys.ignoreLeadingSpacesWhenRegistering: ignoreLeadingSpacesWhenRegistering,
            UserDefaultsKeys.backToSelectingFromRegistering: backToSelectingFromRegistering,
            UserDefaultsKeys.yomiCompletionByTabInRegistering: yomiCompletionByTabInRegistering,
            UserDefaultsKeys.candidatesFontFamily: candidatesFontFamily,
            UserDefaultsKeys.overridesCandidatesBackgroundColor: overridesCandidatesBackgroundColor,
            UserDefaultsKeys.candidatesBackgroundColor: candidatesBackgroundColor,
            UserDefaultsKeys.annotationFontFamily: annotationFontFamily,
            UserDefaultsKeys.overridesAnnotationBackgroundColor: overridesAnnotationBackgroundColor,
            UserDefaultsKeys.annotationBackgroundColor: annotationBackgroundColor,
            UserDefaultsKeys.kanaRule: kanaRule,
            UserDefaultsKeys.inputModePanel: Dictionary(uniqueKeysWithValues: inputModeColorSets.map { ($0.key.rawValue, $0.value.encode()) }),
            UserDefaultsKeys.skkservAutoDisableThreshold: skkservAutoDisableThreshold,
            UserDefaultsKeys.displayCandidateCount: displayCandidateCount,
            UserDefaultsKeys.completionConfirmationTimeLimit: completionConfirmationTimeLimit,
            UserDefaultsKeys.syncSettingsWithiCloud: syncSettingsWithiCloud,
            UserDefaultsKeys.syncedSettingsCategories: syncedSettingsCategories.map { $0.rawValue },
            UserDefaultsKeys.syncUserDictWithiCloud: syncUserDictWithiCloud,
        ]
    }
}
