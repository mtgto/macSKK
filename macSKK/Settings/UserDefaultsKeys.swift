// SPDX-FileCopyrightText: 2023 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/**
 * UserDefaultsのキー。camelCaseでの命名を採用しています。
 * キーを追加するときは ``SettingsDefaults`` に既定値を追加してください。
 */
struct UserDefaultsKeys {
    static let dictionaries = "dictionaries"
    static let directModeBundleIdentifiers = "directModeBundleIdentifiers"
    // 選択中のinputSourceID
    static let selectedInputSource = "selectedInputSource"
    static let showAnnotation = "showAnnotation"
    static let inlineCandidateCount = "inlineCandidateCount"
    static let workarounds = "workarounds"
    /// 変換候補のフォントファミリー名
    static let candidatesFontFamily = "candidatesFontFamily"
    /// 変換候補のフォントサイズ
    static let candidatesFontSize = "candidatesFontSize"
    /// 変換候補の背景色
    static let candidatesBackgroundColor = "candidatesBackgroundColor"
    /// 変換候補の背景色を上書きするか
    static let overridesCandidatesBackgroundColor = "overridesCandidatesBackgroundColor"
    /// 注釈のフォントファミリー名
    static let annotationFontFamily = "annotationFontFamily"
    /// 注釈のフォントサイズ
    static let annotationFontSize = "annotationFontSize"
    /// 注釈の背景色
    static let annotationBackgroundColor = "annotationBackgroundColor"
    /// 注釈の背景色を上書きするか
    static let overridesAnnotationBackgroundColor = "overridesAnnotationBackgroundColor"
    // SKK辞書サーバーへの接続設定
    static let skkservClient = "skkserv"
    // 選択候補パネルから決定するショートカットキー。
    static let selectCandidateKeys = "selectCandidateKeys"
    static let findCompletionFromAllDicts = "findCompletionFromAllDicts"
    // 選択中のキーバインド設定ID
    static let selectedKeyBindingSetId = "selectedKeyBindingSetId"
    // キーバインド設定の配列
    static let keyBindingSets = "keyBindingSets"
    // Enterキーで変換候補の確定 + 改行も行う
    static let enterNewLine = "enterNewLine"
    // 補完を表示するか
    static let showCompletion = "showCompletion"
    // 変換候補の補完を表示するかどうか。例えば "ほか" まで入力したときに "補完" と表示するか
    static let showCandidateForCompletion = "showCandidateForCompletion"
    // 注釈に使用するシステム辞書のID。SystemDict.Kindで定義。
    static let systemDict = "systemDict"
    // 変換候補選択中のバックスペースの挙動
    static let selectingBackspace = "selectingBackspace"
    // カンマ、ピリオド入力時の句読点
    static let punctuation = "punctuation"
    static let privateMode = "privateMode"
    // プライベートモード時に変換候補にユーザー辞書を無視するかどうか
    static let ignoreUserDictInPrivateMode = "ignoreUserDictInPrivateMode"
    // 入力モードのモーダルを表示するかどうか
    static let showInputModePanel = "showInputModePanel"
    // ▽と▼を表示するか (Bool)
    static let showsMarkedTextMarker = "showsMarkedTextMarker"
    // 候補リストの表示方向
    static let candidateListDirection = "candidateListDirection"
    // 日時変換の変換後のリスト
    static let dateConversions = "dateConversions"
    // ピリオドで補完候補の最初の要素で確定するか
    static let fixedCompletionByPeriod = "fixedCompletionByPeriod"
    // qキーでカタカナで確定した場合に辞書に登録するか
    static let registerKatakana = "registerKatakana"
    // 単語登録中に先頭のスペースを無視するか
    static let ignoreLeadingSpacesWhenRegistering = "ignoreLeadingSpacesWhenRegistering"
    // 単語登録中に空文字列で前候補キーもしくはバックスペースキーで候補選択に戻るか
    static let backToSelectingFromRegistering = "backToSelectingFromRegistering"
    // 選択中のローマ字かな変換ルールのID
    static let kanaRule = "kanaRule"
    // 入力モードのモーダルの設定
    static let inputModePanel = "inputModePanel"
    // skkservへの接続エラーが何回連続したら自動無効化するか
    static let skkservAutoDisableThreshold = "skkservAutoDisableThreshold"
    // 単語登録中にタブキーで読みを補完する
    static let yomiCompletionByTabInRegistering = "yomiCompletionByTabInRegistering"
    // 変換候補パネルに一度に表示する変換候補の数
    static let displayCandidateCount = "displayCandidateCount"
    // 読み入力から候補選択に切り替わるまでの時間 (ミリ秒)。最小100、最大1000、100単位
    static let completionConfirmationTimeLimit = "completionConfirmationTimeLimit"
    // 設定をiCloud (NSUbiquitousKeyValueStore) で他のMacと同期するかどうか。
    // この設定自体は同期しない。
    static let syncSettingsWithiCloud = "syncSettingsWithiCloud"
    // iCloudで同期する設定のカテゴリ (SettingsSync.Category) のrawValueの配列。
    // Macごとに選べるようこの設定自体は同期しない。
    static let syncedSettingsCategories = "syncedSettingsCategories"
    // ユーザー辞書をiCloud (CloudKit) で他のMacと同期するかどうか。
    // この設定自体は同期しない。
    static let syncUserDictWithiCloud = "syncUserDictWithiCloud"
    // ユーザー辞書のiCloud同期で、初回同期が完了していない場合のモード (UserDictInitialSyncMode) のrawValue。
    // 初回同期が完了したら削除する。
    static let userDictInitialSyncMode = "userDictInitialSyncMode"
    // ユーザー辞書のiCloud同期で最後に取得に成功した日時。
    static let userDictLastSyncedAt = "userDictLastSyncedAt"
    // ユーザー辞書のiCloud同期で使うCKSyncEngineの同期状態 (CKSyncEngine.State.SerializationをJSONにしたData)。
    static let userDictSyncEngineState = "userDictSyncEngineState"
    // ユーザー辞書のiCloud同期で、同期状態なしから始めた取得に一度でも成功したか。
    static let userDictSyncCompletedFetch = "userDictSyncCompletedFetch"
}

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
