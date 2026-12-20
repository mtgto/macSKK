// SPDX-FileCopyrightText: 2024 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import Combine

/**
 * メインスレッドからのみ参照するグローバルな要素を保持する
 */
@MainActor struct Global {
    static let shared = Global()
    /// 利用可能な辞書の集合
    static var dictionary: UserDict!
    /// skkserv辞書
    static var skkservDict: (any SKKServDictProtocol)? = nil
    /// skkservへの接続エラーの連続回数
    static var skkservConsecutiveErrorCount: Int = 0
    /// 接続エラーが何回連続したら自動無効化するか
    static var skkservAutoDisableThreshold: Int = SettingsDefaults.skkservAutoDisableThreshold
    static let privateMode = CurrentValueSubject<Bool, Never>(SettingsDefaults.privateMode)
    /// プライベートモード時に変換候補にユーザー辞書を無視するかどうか
    static var ignoreUserDictInPrivateMode = CurrentValueSubject<Bool, Never>(SettingsDefaults.ignoreUserDictInPrivateMode)
    // 直接入力するアプリケーションのBundleIdentifierの集合のコピー。
    // マスターはSettingsViewModelがもっているが、InputControllerからAppが参照できないのでグローバル変数にコピーしている。
    // FIXME: NotificationCenter経由で設定画面で変更したことを各InputControllerに通知するようにしてこの変数は消すかも。
    static let directModeBundleIdentifiers = CurrentValueSubject<[String], Never>(SettingsDefaults.directModeBundleIdentifiers)
    /// モード変更時に空白文字を一瞬追加するワークアラウンドを適用するBundle Identifierの集合
    static let insertBlankStringBundleIdentifiers = CurrentValueSubject<[String], Never>([])
    /// 1文字目を常に未確定扱いするワークアラウンドを適用するBundle Identifierの集合
    static let treatFirstCharacterAsMarkedTextBundleIdentifiers = CurrentValueSubject<[String], Never>([])
    /// 空のときには▽▼を表示するワークアラウンドを適用するBundle Identifierの集合
    static let showMarkerWhenEmptyBundleIdentifiers = CurrentValueSubject<[String], Never>([])
    /// ユーザー辞書だけでなくすべての辞書から補完候補を検索するか？
    static var findCompletionFromAllDicts = SettingsDefaults.findCompletionFromAllDicts
    /// 現在のローマ字かな変換ルール
    static var kanaRule: Romaji!
    /// デフォルトでもってるローマ字かな変換ルール
    static var defaultKanaRule: Romaji!
    /// 現在のキーバインディング
    static var keyBinding: KeyBindingSet = SettingsDefaults.selectedKeyBindingSet
    /// 変換候補パネルから選択するときに使用するキーの配列。英字の場合は小文字にしておくこと。
    static var selectCandidateKeys: [Character] = SettingsDefaults.selectCandidateKeys.lowercased().map { $0 }
    /// Enterキーで変換候補の確定だけでなく改行も行うかどうか
    /// ddskkの `skk-egg-like-newline` やAquaSKKの `suppress_newline_on_commit` がfalseのときと同じ
    static var enterNewLine: Bool = SettingsDefaults.enterNewLine
    /// 補完候補を表示するか？
    static var showCompletion: Bool = SettingsDefaults.showCompletion
    /// 変換候補の補完を表示するかどうか。例えば "ほか" まで入力したときに "補完" と表示するか
    static var showCandidateForCompletion: Bool = SettingsDefaults.showCandidateForCompletion
    /// 注釈で使用するシステム辞書
    static var systemDict: SystemDict.Kind = SettingsDefaults.systemDict
    /// 変換候補選択中のバックスペースの挙動
    static var selectingBackspace: SelectingBackspace = SettingsDefaults.selectingBackspace
    /// カンマかピリオドを入力したときに入力する句読点の設定
    static var punctuation: Punctuation = SettingsDefaults.punctuation
    /// ▽と▼を表示するか
    static var showMarkedTextMarker: Bool = SettingsDefaults.showsMarkedTextMarker
    /// 変換候補パネルに一度に表示する変換候補の数
    static var displayCandidateCount: Int = SettingsDefaults.displayCandidateCount
    /// 読み入力から候補選択に切り替わるまでの時間
    static var completionConfirmationTimeLimit: TimeInterval = Double(SettingsDefaults.completionConfirmationTimeLimit) / 1000
    /// 変換候補パネルの表示方向
    static var candidateListDirection = CurrentValueSubject<CandidateListDirection, Never>(SettingsDefaults.candidateListDirection)
    /// ピリオドで補完候補の最初の要素で確定するか
    static var fixedCompletionByPeriod: Bool = SettingsDefaults.fixedCompletionByPeriod
    /// SKKServから補完候補を検索するか
    static var searchCompletionsSkkserv: Bool = false
    /// qキーでカタカナで確定したときに辞書に保存するか
    static var registerKatakana = SettingsDefaults.registerKatakana
    /// 単語登録中に先頭のスペースを無視するか
    static var ignoreLeadingSpacesWhenRegistering = SettingsDefaults.ignoreLeadingSpacesWhenRegistering
    /// 単語登録中に空文字列で前候補キーもしくはバックスペースキーで候補選択に戻るか
    static var backToSelectingFromRegistering = SettingsDefaults.backToSelectingFromRegistering
    /// 辞書登録時にタブキーで読みの文字列を補完するか
    static var yomiCompletionByTabInRegistering = SettingsDefaults.yomiCompletionByTabInRegistering
    /// 現在のモードを表示するパネル
    private let inputModePanel: InputModePanel
    /// 変換候補を表示するパネル
    private let candidatesPanel: CandidatesPanel
    /// 補完候補を表示するパネル
    private let completionPanel: CompletionPanel

    init() {
        inputModePanel = InputModePanel()
        candidatesPanel = CandidatesPanel(
            showAnnotationPopover: UserDefaults.app.bool(forKey: UserDefaultsKeys.showAnnotation),
            candidatesFontSize: UserDefaults.app.integer(forKey: UserDefaultsKeys.candidatesFontSize),
            annotationFontSize: UserDefaults.app.integer(forKey: UserDefaultsKeys.annotationFontSize)
        )
        completionPanel = CompletionPanel(
            candidatesFontSize: UserDefaults.app.integer(forKey: UserDefaultsKeys.candidatesFontSize),
            annotationFontSize: UserDefaults.app.integer(forKey: UserDefaultsKeys.annotationFontSize)
        )
    }

    static var inputModePanel: InputModePanel {
        shared.inputModePanel
    }

    static var completionPanel: CompletionPanel {
        shared.completionPanel
    }

    static var candidatesPanel: CandidatesPanel {
        shared.candidatesPanel
    }
}
