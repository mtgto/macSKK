// SPDX-FileCopyrightText: 2023 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

import CloudKit
import Combine
import Foundation
import SwiftUI

/// 辞書のエンコーディングとして利用可能なもの
enum AllowedEncoding: CaseIterable, CustomStringConvertible {
    case utf8
    case eucjp

    init?(encoding: String.Encoding) {
        switch encoding {
        case .utf8:
            self = .utf8
        case .japaneseEUC:
            self = .eucjp
        default:
            return nil
        }
    }

    var encoding: String.Encoding {
        switch self {
        case .utf8:
            return .utf8
        case .eucjp:
            return .japaneseEUC
        }
    }

    var description: String {
        switch self {
        case .utf8:
            return "UTF-8"
        case .eucjp:
            return "EUC-JP"
        }
    }
}

struct DirectModeApplication: Identifiable, Equatable {
    typealias ID = String
    let bundleIdentifier: String
    var icon: NSImage?
    var displayName: String?

    var id: ID { bundleIdentifier }

    static func ==(lhs: Self, rhs: Self) -> Bool {
        return lhs.id == rhs.id
    }
}

/// 変換候補選択中のバックスペースの挙動の列挙
enum SelectingBackspace: Int, CaseIterable, Identifiable {
    typealias ID = Int
    var id: ID { rawValue }
    /// インラインでの変換候補の選択時もしくは変換候補リストの1ページの時、
    /// 変換候補の選択状態をキャンセルし、変換開始前に戻す。
    /// 変換候補リストの2ページ目以降のときは1ページ前に戻す。
    /// AquaSKKの「インライン変換: 後退で確定する」がオフのときの挙動。
    case cancel = 0
    /// インライン時は変換候補の末尾一字を削除して確定し、
    /// 変換候補リストの表示時は前ページへ戻るキーとして機能する。
    /// ddskkやAquaSKKの「インライン変換: 後退で確定する」がオンのときの挙動。
    case dropLastInlineOnly = 1
    /// インライン時、変換候補リスト表示時を問わず変換候補の末尾一字を削除して確定する。
    /// skkeletonのデフォルトの挙動。
    case dropLastAlways = 2
    /// 前候補キーと同じ動きをする。
    case backwardCandidate = 3

    // v1.2.0までの挙動
    static let `default` = cancel

    var description: String {
        switch self {
        case .cancel:
            return String(localized: "SelectingBackspaceCancel")
        case .dropLastInlineOnly:
            return String(localized: "SelectingBackspaceDropLastInlineOnly")
        case .dropLastAlways:
            return String(localized: "SelectingBackspaceDropLastAlways")
        case .backwardCandidate:
            return String(localized: "SelectingBackspaceBackwardCandidate")
        }
    }
}

/// 変換候補リストの表示方向
enum CandidateListDirection: Int, CaseIterable, Identifiable {
    typealias ID = Int
    var id: ID { rawValue }

    case vertical = 0
    case horizontal = 1

    var description: String {
        switch self {
        case .vertical:
            String(localized: "Vertical")
        case .horizontal:
            String(localized: "Horizontal")
        }
    }
}

struct FontFamily: Identifiable {
    let id: String
    let localizedName: String
}

@MainActor
final class SettingsViewModel: ObservableObject {
    /// 辞書ファイルの読み込みに使うOperationQueue
    private let dictLoadQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "net.mtgto.inputmethod.macSKK.dictLoad"
        return queue
    }()
    /// CheckUpdaterで取得した最新のリリース。取得前はnil
    @Published var latestRelease: Release? = nil
    /// リリースの確認中かどうか
    @Published var fetchingRelease: Bool = false
    /// すべての利用可能なSKK辞書の設定
    @Published var dictSettings: [DictSetting] = []
    /// ユーザー辞書の読み込み状況
    @Published var userDictLoadingStatus: FileDict.Status = .loading
    /// 利用可能なユーザー辞書以外の辞書の読み込み状態
    @Published var dictLoadingStatuses: [DictSetting.ID: FileDict.Status] = [:]
    /// 直接入力するアプリケーションのBundle Identifier
    @Published var directModeApplications: [DirectModeApplication] = []
    /// 選択可能なキー配列
    @Published var inputSources: [InputSource] = []
    /// 選択しているキー配列
    @Published var selectedInputSourceId: InputSource.ID
    /// 注釈を表示するかどうか
    @Published var showAnnotation: Bool
    /// インラインで表示する変換候補の数。
    @Published var inlineCandidateCount: Int
    /// 変換候補パネルに一度に表示する変換候補の数
    @Published var displayCandidateCount: Int
    /// 変換候補のフォントサイズ
    @Published var candidatesFontSize: Int
    /// 変換候補のフォントファミリー名。空文字列のときはSystem Font
    @Published var candidatesFontFamily: FontFamily.ID
    /// 変換候補の背景色をカスタマイズするか
    @Published var overridesCandidatesBackgroundColor: Bool
    /// 変換候補の背景色
    @Published var candidatesBackgroundColor: Color
    // 注釈候補のフォントファミリー名。空文字列のときはSystem Font
    @Published var annotationFontFamily: FontFamily.ID
    /// 注釈のフォントサイズ
    @Published var annotationFontSize: Int
    /// 注釈の背景色をカスタマイズするか
    @Published var overridesAnnotationBackgroundColor: Bool
    /// 注釈の背景色
    @Published var annotationBackgroundColor: Color
    /// ワークアラウンドが設定されたアプリケーション
    @Published var workaroundApplications: [WorkaroundApplication]
    /// skkserv辞書設定
    @Published var skkservDictSetting: SKKServDictSetting
    /// 変換候補パネルで表示されている候補を決定するキーの集合
    @Published var selectCandidateKeys: String
    /// 一般辞書を補完で検索するか？
    @Published var findCompletionFromAllDicts: Bool
    /// 利用可能なキーバインディングのセットの種類
    @Published var keyBindingSets: [KeyBindingSet]
    /// 現在選択中のキーバインディングのセット
    @Published var selectedKeyBindingSet: KeyBindingSet
    /// Enterキーで変換候補の確定だけでなく改行も行うかどうか
    @Published var enterNewLine: Bool
    /// 補完を表示するかどうか
    @Published var showCompletion: Bool
    /// 変換候補の補完を表示するかどうか。例えば "ほか" まで入力したときに "補完" と表示するか
    @Published var showCandidateForCompletion: Bool
    /// ピリオドで補完候補の最初の要素で確定するか
    @Published var fixedCompletionByPeriod: Bool
    @Published var systemDict: SystemDict.Kind
    @Published var selectingBackspace: SelectingBackspace
    @Published var period: Punctuation.Period
    @Published var comma: Punctuation.Comma
    /// プライベートモード時に変換候補にユーザー辞書を無視するかどうか
    @Published var ignoreUserDictInPrivateMode: Bool
    /// 入力モードのモーダルを表示するかどうか
    @Published var showInputIconModal: Bool
    /// ▽と▼を表示するか
    @Published var showMarkedTextMarker: Bool
    /// 変換候補リストの表示方向
    @Published var candidateListDirection: CandidateListDirection
    /// 日時変換の読みリスト
    @Published var dateYomis: [DateConversion.Yomi]
    /// 日時変換の変換後のリスト。DateTimeFormatter.dateFormat互換形式。
    /// 和暦・西暦の選択用にLocaleも選択可能。曜日のためにCalendarも選択可能。
    /// 現在は localeは `"ja_JP"`, calendarは `Calender(identifier: .japanese)` 固定。
    @Published var dateConversions: [DateConversion]
    /// qキーでカタカナで確定した場合に辞書に登録するか
    @Published var registerKatakana: Bool
    /// 単語登録中に先頭のスペースを無視するか
    @Published var ignoreLeadingSpacesWhenRegistering: Bool
    /// 単語登録中に空文字列で前候補キーもしくはバックスペースキーで候補選択に戻るか
    @Published var backToSelectingFromRegistering: Bool
    /// 辞書登録時にタブキーで読みの文字列を補完するか
    @Published var yomiCompletionByTabInRegistering: Bool
    /// 利用可能なフォントファミリー
    @Published var availableFontFamilies: [FontFamily] = []
    /// 利用可能なローマ字かな変換ルール
    @Published var kanaRules: [Romaji] = []
    /// 選択中のローマ字かな変換ルール。空文字列のときはデフォルト
    @Published var selectedKanaRule: Romaji.ID
    /// 入力モードごとの色セット
    @Published var inputModeColorSets: [InputMode: InputModeColorSet]
    /// skkservへの接続エラーが何回連続したら自動無効化するか
    @Published var skkservAutoDisableThreshold: Int
    /// 読み入力から候補選択に切り替わるまでの時間 (ミリ秒)。最小100、最大1000、100単位
    @Published var completionConfirmationTimeLimit: Int
    /// 設定をiCloudで他のMacと同期するかどうか
    @Published var syncSettingsWithiCloud: Bool
    /// iCloudで同期する設定のカテゴリ。この選択自体は同期しない。
    @Published var syncedSettingsCategories: Set<SettingsSync.Category>
    /// 設定のiCloud同期。entitlementがないビルドやテスト実行時はnil
    private var settingsSync: SettingsSync? = nil
    /// 他のMacで変更された設定を取り込んだことをユーザーに知らせる。テストで差し替えられるようにしている。
    private let notifyRemoteSettingsApplied: (Set<SettingsSync.Category>) -> Void
    /// 他のMacで変更されたユーザー辞書を取り込んだことをユーザーに知らせる。テストで差し替えられるようにしている。
    private let notifyRemoteUserDictApplied: (MemoryDict.CandidateChanges) -> Void
    /// ユーザー辞書をiCloudで他のMacと同期するかどうか
    @Published private(set) var syncUserDictWithiCloud: Bool
    /// ユーザー辞書のiCloud同期の状態
    @Published private(set) var userDictSyncStatus = UserDictSyncStatus()
    /// ユーザー辞書のiCloud同期についてユーザーに伝えるメッセージ。同期を自動で停止したときなどに設定する。
    /// 失敗はiCloudからの削除の失敗で、エラーとして表示する
    @Published private(set) var userDictSyncNotice: Result<String, any Error>? = nil
    /// iCloudからユーザー辞書を削除しているところかどうか
    @Published private(set) var isDeletingUserDictFromiCloud = false
    /// ユーザー辞書のiCloud同期 (``UserDictSyncer``)。macOS 14未満やentitlementがないビルドでは常にnil
    private var userDictSyncer: AnyObject? = nil
    /// 無効化で止めている途中の前のsyncerのreset()。再度有効にするときはこれが終わってから新しいsyncerをstart()する
    private var userDictSyncerStopTask: Task<Void, Never>? = nil
    @available(macOS 14, *)
    private var currentUserDictSyncer: UserDictSyncer? {
        userDictSyncer as? UserDictSyncer
    }

    // 辞書ディレクトリ
    let dictionariesDirectoryUrl: URL
    private var cancellables = Set<AnyCancellable>()

    init(
        dictionariesDirectoryUrl: URL,
        keyValueStore: any KeyValueStore? = SettingsSync.defaultStore,
        notifyRemoteSettingsApplied: @escaping (Set<SettingsSync.Category>) -> Void = UNNotifier.sendNotificationForSettingsSynced,
        notifyRemoteUserDictApplied: @escaping (MemoryDict.CandidateChanges) -> Void = UNNotifier.sendNotificationForUserDictSynced
    ) throws {
        self.dictionariesDirectoryUrl = dictionariesDirectoryUrl
        self.notifyRemoteSettingsApplied = notifyRemoteSettingsApplied
        self.notifyRemoteUserDictApplied = notifyRemoteUserDictApplied
        if let bundleIdentifiers = UserDefaults.app.array(forKey: "directModeBundleIdentifiers") as? [String] {
            directModeApplications = bundleIdentifiers.map { DirectModeApplication(bundleIdentifier: $0) }
        }
        if let selectedInputSourceId = UserDefaults.app.string(forKey: UserDefaultsKeys.selectedInputSource) {
            self.selectedInputSourceId = selectedInputSourceId
        } else {
            selectedInputSourceId = InputSource.defaultInputSourceId
        }
        showAnnotation = UserDefaults.app.bool(forKey: UserDefaultsKeys.showAnnotation)
        inlineCandidateCount = UserDefaults.app.integer(forKey: UserDefaultsKeys.inlineCandidateCount)
        displayCandidateCount = UserDefaults.app.integer(forKey: UserDefaultsKeys.displayCandidateCount)
        candidatesFontSize = UserDefaults.app.integer(forKey: UserDefaultsKeys.candidatesFontSize)
        candidatesFontFamily = UserDefaults.app.string(forKey: UserDefaultsKeys.candidatesFontFamily) ?? ""
        overridesCandidatesBackgroundColor = UserDefaults.app.bool(forKey: UserDefaultsKeys.overridesCandidatesBackgroundColor)
        if let serializedCandidatesBackgroundColor = UserDefaults.app.string(forKey: UserDefaultsKeys.candidatesBackgroundColor),
           let candidatesBackgroundColor = ColorEncoding.decode(serializedCandidatesBackgroundColor) {
            self.candidatesBackgroundColor = candidatesBackgroundColor
        } else {
            logger.error("設定candidatesBackgroundColorをデコードできません")
            candidatesBackgroundColor = .white
            overridesCandidatesBackgroundColor = false
        }
        annotationFontSize = UserDefaults.app.integer(forKey: UserDefaultsKeys.annotationFontSize)
        annotationFontFamily = UserDefaults.app.string(forKey: UserDefaultsKeys.annotationFontFamily) ?? ""
        overridesAnnotationBackgroundColor = UserDefaults.app.bool(forKey: UserDefaultsKeys.overridesAnnotationBackgroundColor)
        if let serializedAnnotationBackgroundColor = UserDefaults.app.string(forKey: UserDefaultsKeys.annotationBackgroundColor), let annotationBackgroundColor = ColorEncoding.decode(serializedAnnotationBackgroundColor) {
            self.annotationBackgroundColor = annotationBackgroundColor
        } else {
            logger.error("設定annotationBackgroundColorをデコードできません")
            annotationBackgroundColor = .white
            overridesAnnotationBackgroundColor = false
        }
        findCompletionFromAllDicts = UserDefaults.app.bool(forKey: UserDefaultsKeys.findCompletionFromAllDicts)
        workaroundApplications = Self.loadWorkaroundApplications()
        guard let skkservDictSettingDict = UserDefaults.app.dictionary(forKey: UserDefaultsKeys.skkservClient),
        let skkservDictSetting = SKKServDictSetting(skkservDictSettingDict) else {
            fatalError("skkservClientの設定がありません")
        }
        self.skkservDictSetting = skkservDictSetting

        let keyBindingSets = Self.loadKeyBindingSets()
        let selectedKeyBindingSetId = UserDefaults.app.string(forKey: UserDefaultsKeys.selectedKeyBindingSetId) ?? KeyBindingSet.defaultId
        self.keyBindingSets = keyBindingSets
        self.selectedKeyBindingSet = keyBindingSets.first(where: { $0.id == selectedKeyBindingSetId }) ?? KeyBindingSet.defaultKeyBindingSet
        if let systemDictId = UserDefaults.app.string(forKey: UserDefaultsKeys.systemDict), let systemDict = SystemDict.Kind(rawValue: systemDictId) {
            self.systemDict = systemDict
        } else {
            self.systemDict = .daijirin
        }

        selectCandidateKeys = SelectCandidateKeys.sanitize(UserDefaults.app.string(forKey: UserDefaultsKeys.selectCandidateKeys))
        enterNewLine = UserDefaults.app.bool(forKey: UserDefaultsKeys.enterNewLine)
        showCompletion = UserDefaults.app.bool(forKey: UserDefaultsKeys.showCompletion)
        showCandidateForCompletion = UserDefaults.app.bool(forKey: UserDefaultsKeys.showCandidateForCompletion)
        fixedCompletionByPeriod = UserDefaults.app.bool(forKey: UserDefaultsKeys.fixedCompletionByPeriod)
        registerKatakana = UserDefaults.app.bool(forKey: UserDefaultsKeys.registerKatakana)
        ignoreLeadingSpacesWhenRegistering = UserDefaults.app.bool(forKey: UserDefaultsKeys.ignoreLeadingSpacesWhenRegistering)
        backToSelectingFromRegistering = UserDefaults.app.bool(forKey: UserDefaultsKeys.backToSelectingFromRegistering)
        yomiCompletionByTabInRegistering = UserDefaults.app.bool(forKey: UserDefaultsKeys.yomiCompletionByTabInRegistering)
        selectingBackspace = SelectingBackspace(rawValue: UserDefaults.app.integer(forKey: UserDefaultsKeys.selectingBackspace)) ?? SelectingBackspace.default
        comma = Punctuation.Comma(rawValue: UserDefaults.app.integer(forKey: UserDefaultsKeys.punctuation)) ?? .default
        period = Punctuation.Period(rawValue: UserDefaults.app.integer(forKey: UserDefaultsKeys.punctuation)) ?? .default
        ignoreUserDictInPrivateMode = UserDefaults.app.bool(forKey: UserDefaultsKeys.ignoreUserDictInPrivateMode)
        showInputIconModal = UserDefaults.app.bool(forKey: UserDefaultsKeys.showInputModePanel)
        showMarkedTextMarker = UserDefaults.app.bool(forKey: UserDefaultsKeys.showsMarkedTextMarker)
        candidateListDirection = CandidateListDirection(rawValue: UserDefaults.app.integer(forKey: UserDefaultsKeys.candidateListDirection)) ?? .vertical
        (dateYomis, dateConversions) = Self.loadDateConversions()
        selectedKanaRule = UserDefaults.app.string(forKey: UserDefaultsKeys.kanaRule) ?? ""
        skkservAutoDisableThreshold = UserDefaults.app.integer(forKey: UserDefaultsKeys.skkservAutoDisableThreshold)
        completionConfirmationTimeLimit = UserDefaults.app.integer(forKey: UserDefaultsKeys.completionConfirmationTimeLimit)
        syncSettingsWithiCloud = UserDefaults.app.bool(forKey: UserDefaultsKeys.syncSettingsWithiCloud)
        syncedSettingsCategories = Self.loadSyncedSettingsCategories()
        syncUserDictWithiCloud = UserDefaults.app.bool(forKey: UserDefaultsKeys.syncUserDictWithiCloud)

        let inputModeColorSets = Self.loadInputModeColorSets()
        self.inputModeColorSets = inputModeColorSets

        // 利用可能なフォント名をバックグラウンドスレッドで取得
        Task(priority: .background) {
            logger.log("利用可能なフォントを読み込みます")
            let manager = NSFontManager.shared
            availableFontFamilies = manager.availableFontFamilies.map { familyName in
                FontFamily(id: familyName, localizedName: manager.localizedName(forFamily: familyName, face: nil))
            }
            logger.log("利用可能なフォントを\(self.availableFontFamilies.count)種類読み込みました")
        }

        Global.keyBinding = selectedKeyBindingSet
        Global.selectCandidateKeys = selectCandidateKeys.lowercased().map { $0 }
        Global.enterNewLine = enterNewLine
        Global.showCompletion = showCompletion
        Global.showCandidateForCompletion = showCandidateForCompletion
        Global.fixedCompletionByPeriod = fixedCompletionByPeriod
        Global.systemDict = systemDict
        Global.selectingBackspace = selectingBackspace
        Global.punctuation = Punctuation(comma: comma, period: period)
        Global.ignoreUserDictInPrivateMode.send(ignoreUserDictInPrivateMode)
        Global.candidateListDirection.send(candidateListDirection)
        Global.findCompletionFromAllDicts = findCompletionFromAllDicts
        Global.registerKatakana = registerKatakana
        Global.ignoreLeadingSpacesWhenRegistering = ignoreLeadingSpacesWhenRegistering
        Global.backToSelectingFromRegistering = backToSelectingFromRegistering
        Global.yomiCompletionByTabInRegistering = yomiCompletionByTabInRegistering
        Global.displayCandidateCount = displayCandidateCount
        Global.inputModePanel.updateColorSets(inputModeColorSets)
        Global.showMarkedTextMarker = showMarkedTextMarker
        Global.completionConfirmationTimeLimit = Double(completionConfirmationTimeLimit) / 1000
        Global.skkservAutoDisableThreshold = skkservAutoDisableThreshold

        // SKK-JISYO.Lのようなファイルの読み込みが遅いのでバックグラウンドで処理
        Task {
            for await dictSettings in $dictSettings.values where !dictSettings.isEmpty {
                var enabledDicts: [FileDict] = []
                await withTaskGroup { group in
                    for dictSetting in dictSettings {
                        let dict = Global.dictionary.fileDict(id: dictSetting.id)
                        if dictSetting.enabled {
                            // 無効だった辞書が有効化された、もしくは辞書のエンコーディング設定が変わったら読み込む
                            if dictSetting.type.encoding != dict?.type.encoding {
                                let fileURL = dictionariesDirectoryUrl.appendingPathComponent(dictSetting.filename)
                                do {
                                    logger.log("SKK辞書 \(dictSetting.filename, privacy: .public) を読み込みます")
                                    let fileDict = try FileDict(contentsOf: fileURL, type: dictSetting.type, readonly: true, saveToUserDict: dictSetting.saveToUserDict)
                                    enabledDicts.append(fileDict)
                                    group.addTask { await fileDict.load(queue: self.dictLoadQueue) }
                                } catch {
                                    dictSetting.enabled = false
                                    logger.log("SKK辞書 \(dictSetting.filename, privacy: .public) の読み込みに失敗しました!: \(error)")
                                }
                            } else if let dict, dictSetting.saveToUserDict != dict.saveToUserDict {
                                logger.log("SKK辞書 \(dictSetting.filename, privacy: .public) の変換候補をユーザー辞書に保存する設定を\(dictSetting.saveToUserDict ? "有効" : "無効", privacy: .public)に変更しました")
                                enabledDicts.append(dict.with(saveToUserDict: dictSetting.saveToUserDict))
                            } else if let dict {
                                enabledDicts.append(dict)
                            }
                        } else {
                            if dict != nil {
                                logger.log("SKK辞書 \(dictSetting.filename, privacy: .public) を無効化します")
                            }
                        }
                    }
                }
                Global.dictionary.dicts = enabledDicts
                UserDefaults.app.set(self.dictSettings.map { $0.encode() }, forKey: UserDefaultsKeys.dictionaries)
            }
        }

        $skkservDictSetting.removeDuplicates().sink { setting in
            // 古い接続先へのTCP接続とXPC接続を残さないよう、差し替える前に切断する
            Global.skkservDict?.invalidate()
            if setting.enabled {
                let destination = SKKServDestination(host: setting.address, port: setting.port, requestEncoding: setting.requestEncoding, responseEncoding: setting.responseEncoding)
                logger.log("skkserv辞書を設定します")
                Global.skkservConsecutiveErrorCount = 0
                Global.skkservDict = SKKServDict(destination: destination, saveToUserDict: setting.saveToUserDict)
            } else {
                logger.log("skkserv辞書は無効化されています")
                Global.skkservDict = nil
            }
            Global.searchCompletionsSkkserv = setting.enableCompletion
            UserDefaults.app.set(setting.encode(), forKey: UserDefaultsKeys.skkservClient)
        }.store(in: &cancellables)

        $skkservAutoDisableThreshold.dropFirst().removeDuplicates().sink { threshold in
            Global.skkservAutoDisableThreshold = threshold
            UserDefaults.app.set(threshold, forKey: UserDefaultsKeys.skkservAutoDisableThreshold)
            logger.log("SKKServの接続エラーによる自動無効化の閾値が\(threshold)回に設定されました。")
        }.store(in: &cancellables)

        $completionConfirmationTimeLimit.dropFirst().removeDuplicates().sink { timeLimit in
            UserDefaults.app.set(timeLimit, forKey: UserDefaultsKeys.completionConfirmationTimeLimit)
            Global.completionConfirmationTimeLimit = Double(timeLimit) / 1000
            logger.log("読み入力から候補選択に切り替わるまでの時間が\(timeLimit)ミリ秒に設定されました。")
        }.store(in: &cancellables)

        $directModeApplications.dropFirst().sink { applications in
            let bundleIdentifiers = applications.map { $0.bundleIdentifier }
            UserDefaults.app.set(bundleIdentifiers, forKey: UserDefaultsKeys.directModeBundleIdentifiers)
            Global.directModeBundleIdentifiers.send(bundleIdentifiers)
        }
        .store(in: &cancellables)

        $workaroundApplications.dropFirst().sink { applications in
            UserDefaults.app.set(applications.map { $0.encode() }, forKey: UserDefaultsKeys.workarounds)
        }.store(in: &cancellables)

        $workaroundApplications.sink { applications in
            Global.insertBlankStringBundleIdentifiers.send(applications.filter { $0.insertBlankString }.map { $0.bundleIdentifier })
            Global.treatFirstCharacterAsMarkedTextBundleIdentifiers.send(applications.filter { $0.treatFirstCharacterAsMarkedText }.map { $0.bundleIdentifier })
            Global.showMarkerWhenEmptyBundleIdentifiers.send(applications.filter { $0.showMarkerWhenEmpty }.map { $0.bundleIdentifier })
        }.store(in: &cancellables)

        NotificationCenter.default.publisher(for: notificationNameToggleDirectMode)
            .sink { [weak self] notification in
                if let bundleIdentifier = notification.object as? String {
                    if let index = self?.directModeApplications.firstIndex(where: { $0.bundleIdentifier == bundleIdentifier }) {
                        logger.log("Bundle Identifier \"\(bundleIdentifier, privacy: .public)\" の直接入力が解除されました。")
                        self?.directModeApplications.remove(at: index)
                    } else {
                        logger.log("Bundle Identifier \"\(bundleIdentifier, privacy: .public)\" が直接入力に追加されました。")
                        self?.directModeApplications.append(DirectModeApplication(bundleIdentifier: bundleIdentifier))
                    }
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: notificationNameToggleInsertBlankString)
            .sink { [weak self] notification in
                if let self, let bundleIdentifier = notification.object as? String {
                    if let index = self.workaroundApplications.firstIndex(where: { $0.bundleIdentifier == bundleIdentifier }) {
                        let workaroundApplication = self.workaroundApplications[index]
                        let newInsertBlankString = !workaroundApplication.insertBlankString
                        logger.log("Bundle Identifier \"\(bundleIdentifier, privacy: .public)\" の空文字挿入の互換性が\(newInsertBlankString ? "設定" : "解除", privacy: .public)されました。")
                        self.workaroundApplications[index] = self.workaroundApplications[index].with(insertBlankString: newInsertBlankString)
                    } else {
                        logger.log("Bundle Identifier \"\(bundleIdentifier, privacy: .public)\" の空文字挿入の互換性が設定されました。")
                        self.workaroundApplications.append(WorkaroundApplication(bundleIdentifier: bundleIdentifier,
                                                                                 insertBlankString: true,
                                                                                 treatFirstCharacterAsMarkedText: false,
                                                                                 showMarkerWhenEmpty: false))
                    }
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: notificationNameToggleTreatFirstCharacterAsMarkedText)
            .sink { [weak self] notification in
                if let self, let bundleIdentifier = notification.object as? String {
                    if let index = self.workaroundApplications.firstIndex(where: { $0.bundleIdentifier == bundleIdentifier }) {
                        let workaroundApplication = self.workaroundApplications[index]
                        let newUseTemporaryMarkedText = !workaroundApplication.treatFirstCharacterAsMarkedText
                        logger.log("Bundle Identifier \"\(bundleIdentifier, privacy: .public)\" の1文字目を常に未確定扱いする互換性が\(newUseTemporaryMarkedText ? "設定" : "解除", privacy: .public)されました。")
                        self.workaroundApplications[index] = self.workaroundApplications[index].with(treatFirstCharacterAsMarkedText: newUseTemporaryMarkedText)
                    } else {
                        logger.log("Bundle Identifier \"\(bundleIdentifier, privacy: .public)\" の1文字目を常に未確定扱いする互換性が設定されました。")
                        self.workaroundApplications.append(WorkaroundApplication(bundleIdentifier: bundleIdentifier,
                                                                                 insertBlankString: false,
                                                                                 treatFirstCharacterAsMarkedText: true,
                                                                                 showMarkerWhenEmpty: false))
                    }
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: notificationNameToggleShowMarkerWhenEmpty)
            .sink { [weak self] notification in
                if let self, let bundleIdentifier = notification.object as? String {
                    if let index = self.workaroundApplications.firstIndex(where: { $0.bundleIdentifier == bundleIdentifier }) {
                        let newShowMarkerWhenEmpty = !self.workaroundApplications[index].showMarkerWhenEmpty
                        logger.log("Bundle Identifier \"\(bundleIdentifier, privacy: .public)\" の空のときには▽▼を表示する互換性が\(newShowMarkerWhenEmpty ? "設定" : "解除", privacy: .public)されました。")
                        self.workaroundApplications[index] = self.workaroundApplications[index].with(showMarkerWhenEmpty: newShowMarkerWhenEmpty)
                    } else {
                        logger.log("Bundle Identifier \"\(bundleIdentifier, privacy: .public)\" の空のときには▽▼を表示する互換性が設定されました。")
                        self.workaroundApplications.append(WorkaroundApplication(bundleIdentifier: bundleIdentifier,
                                                                                 insertBlankString: false,
                                                                                 treatFirstCharacterAsMarkedText: false,
                                                                                 showMarkerWhenEmpty: true))
                    }
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: notificationNameSKKServAutoDisabled)
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self else { return }
                self.skkservDictSetting.enabled = false
                let consecutiveErrorCount = notification.object as? Int ?? Global.skkservAutoDisableThreshold
                UNNotifier.sendNotificationForSKKServAutoDisabled(consecutiveErrorCount: consecutiveErrorCount)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: notificationNameToggleSKKServ)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.skkservDictSetting.enabled.toggle()
            }
            .store(in: &cancellables)

        $selectedInputSourceId.removeDuplicates().sink { [weak self] selectedInputSourceId in
            if let selectedInputSource = self?.inputSources.first(where: { $0.id == selectedInputSourceId }) {
                logger.info("キー配列を \(selectedInputSource.localizedName, privacy: .public) (\(selectedInputSourceId, privacy: .public)) に設定しました")
                UserDefaults.app.set(selectedInputSource.id, forKey: UserDefaultsKeys.selectedInputSource)
            } else {
                if let self, !self.inputSources.isEmpty {
                    logger.error("キー配列 \(selectedInputSourceId, privacy: .public) が見つかりませんでした")
                }
            }
        }.store(in: &cancellables)

        $showAnnotation.dropFirst().sink { showAnnotation in
            UserDefaults.app.set(showAnnotation, forKey: UserDefaultsKeys.showAnnotation)
            logger.log("注釈表示を\(showAnnotation ? "表示" : "非表示", privacy: .public)に変更しました")
        }.store(in: &cancellables)

        $inlineCandidateCount.dropFirst().sink { inlineCandidateCount in
            UserDefaults.app.set(inlineCandidateCount, forKey: UserDefaultsKeys.inlineCandidateCount)
            NotificationCenter.default.post(name: notificationNameInlineCandidateCount, object: inlineCandidateCount)
            logger.log("インラインで表示する変換候補の数を\(inlineCandidateCount)個に変更しました")
        }.store(in: &cancellables)

        $displayCandidateCount.dropFirst().sink { displayCandidateCount in
            UserDefaults.app.set(displayCandidateCount, forKey: UserDefaultsKeys.displayCandidateCount)
            Global.displayCandidateCount = displayCandidateCount
            logger.log("変換候補パネルに一度に表示する変換候補の数を\(displayCandidateCount)個に変更しました")
        }.store(in: &cancellables)

        $candidatesFontFamily.dropFirst().sink { candidatesFontFamily in
            UserDefaults.app.set(candidatesFontFamily, forKey: UserDefaultsKeys.candidatesFontFamily)
            if candidatesFontFamily.isEmpty {
                logger.log("変換候補のフォント名をデフォルトに変更しました")
            } else {
                logger.log("変換候補のフォント名を\(candidatesFontFamily, privacy: .public)に変更しました")
            }
        }.store(in: &cancellables)

        $candidatesFontSize.combineLatest($candidatesFontFamily).sink { (candidatesFontSize, candidatesFontFamily) in
            if candidatesFontFamily.isEmpty {
                let candidatesFont: Font = .system(size: CGFloat(candidatesFontSize))
                let candidatesMarkerFont: Font = .system(size: CGFloat(candidatesFontSize) * 0.9)
                Global.candidatesPanel.viewModel.candidatesFont = candidatesFont
                Global.candidatesPanel.viewModel.candidatesMarkerFont = candidatesMarkerFont
                Global.completionPanel.viewModel.candidatesViewModel.candidatesFont = candidatesFont
                Global.completionPanel.viewModel.candidatesViewModel.candidatesMarkerFont = candidatesMarkerFont
            } else if let font = NSFont(name: candidatesFontFamily, size: CGFloat(candidatesFontSize)),
                      let markerFont = NSFont(name: candidatesFontFamily, size: CGFloat(candidatesFontSize) * 0.9) {
                let candidatesMarkerFont: Font = Font(markerFont)
                Global.candidatesPanel.viewModel.nsCandidatesFont = font
                Global.candidatesPanel.viewModel.candidatesMarkerFont = candidatesMarkerFont
                Global.completionPanel.viewModel.candidatesViewModel.nsCandidatesFont = font
                Global.completionPanel.viewModel.candidatesViewModel.candidatesMarkerFont = candidatesMarkerFont
            }
        }.store(in: &cancellables)

        $candidatesFontSize.dropFirst().sink { candidatesFontSize in
            UserDefaults.app.set(candidatesFontSize, forKey: UserDefaultsKeys.candidatesFontSize)
            Global.candidatesPanel.viewModel.candidatesFontSize = CGFloat(candidatesFontSize)
            Global.completionPanel.viewModel.candidatesViewModel.candidatesFontSize = CGFloat(candidatesFontSize)
            logger.log("変換候補のフォントサイズを\(candidatesFontSize)に変更しました")
        }.store(in: &cancellables)

        $overridesCandidatesBackgroundColor.dropFirst().sink { overridesCandidatesBackgroundColor in
            UserDefaults.app.set(overridesCandidatesBackgroundColor, forKey: UserDefaultsKeys.overridesCandidatesBackgroundColor)
            logger.log("変換候補の背景色を上書きするかの設定を\(overridesCandidatesBackgroundColor ? "有効" : "無効", privacy: .public)にしました")
        }.store(in: &cancellables)

        $candidatesBackgroundColor.dropFirst().sink { candidatesBackgroundColor in
            if let serialized = ColorEncoding.encode(candidatesBackgroundColor) {
                UserDefaults.app.set(serialized, forKey: UserDefaultsKeys.candidatesBackgroundColor)
                logger.log("変換候補の背景色を\(serialized, privacy: .public)に変更しました")
            }
        }.store(in: &cancellables)

        $overridesCandidatesBackgroundColor.combineLatest($candidatesBackgroundColor).sink { (overridesCandidatesBackgroundColor, candidatesBackgroundColor) in
            if overridesCandidatesBackgroundColor {
                Global.candidatesPanel.viewModel.candidatesBackgroundColor = candidatesBackgroundColor
                Global.completionPanel.viewModel.candidatesViewModel.candidatesBackgroundColor = candidatesBackgroundColor
            } else {
                Global.candidatesPanel.viewModel.candidatesBackgroundColor = nil
                Global.completionPanel.viewModel.candidatesViewModel.candidatesBackgroundColor = nil
            }
        }.store(in: &cancellables)

        $annotationFontSize.dropFirst().sink { annotationFontSize in
            UserDefaults.app.set(annotationFontSize, forKey: UserDefaultsKeys.annotationFontSize)
            logger.log("注釈のフォントサイズを\(annotationFontSize)に変更しました")
        }.store(in: &cancellables)

        $annotationFontFamily.dropFirst().sink { annotationFontFamily in
            UserDefaults.app.set(annotationFontFamily, forKey: UserDefaultsKeys.annotationFontFamily)
            if annotationFontFamily.isEmpty {
                logger.log("注釈のフォント名をデフォルトに変更しました")
            } else {
                logger.log("注釈のフォント名を\(annotationFontFamily, privacy: .public)に変更しました")
            }
        }.store(in: &cancellables)

        $annotationFontSize.combineLatest($annotationFontFamily).sink { (annotationFontSize, annotationFontFamily) in
            if annotationFontFamily.isEmpty {
                let annotationFont: Font = .system(size: CGFloat(annotationFontSize))
                Global.candidatesPanel.viewModel.annotationFont = annotationFont
                Global.completionPanel.viewModel.candidatesViewModel.annotationFont = annotationFont
            } else if let font = NSFont(name: annotationFontFamily, size: CGFloat(annotationFontSize)) {
                let annotationFont: Font = Font(font)
                Global.candidatesPanel.viewModel.annotationFont = annotationFont
                Global.completionPanel.viewModel.candidatesViewModel.annotationFont = annotationFont
            }
        }
        .store(in: &cancellables)

        $overridesAnnotationBackgroundColor.dropFirst().sink { overridesAnnotationBackgroundColor in
            UserDefaults.app.set(overridesAnnotationBackgroundColor, forKey: UserDefaultsKeys.overridesAnnotationBackgroundColor)
            logger.log("注釈の背景色を上書きするかの設定を\(overridesAnnotationBackgroundColor ? "有効" : "無効", privacy: .public)にしました")
        }.store(in: &cancellables)

        $annotationBackgroundColor.dropFirst().sink { annotationBackgroundColor in
            if let serialized = ColorEncoding.encode(annotationBackgroundColor) {
                UserDefaults.app.set(serialized, forKey: UserDefaultsKeys.annotationBackgroundColor)
                logger.log("注釈の背景色を\(serialized, privacy: .public)に変更しました")
            }
        }.store(in: &cancellables)

        $overridesAnnotationBackgroundColor.combineLatest($annotationBackgroundColor).sink { (overridesAnnotationBackgroundColor, annotationBackgroundColor) in
            if overridesAnnotationBackgroundColor {
                Global.candidatesPanel.viewModel.annotationBackgroundColor = annotationBackgroundColor
                Global.completionPanel.viewModel.candidatesViewModel.annotationBackgroundColor = annotationBackgroundColor
            } else {
                Global.candidatesPanel.viewModel.annotationBackgroundColor = nil
                Global.completionPanel.viewModel.candidatesViewModel.annotationBackgroundColor = nil
            }
        }.store(in: &cancellables)

        $selectCandidateKeys.dropFirst().sink { selectCandidateKeys in
            UserDefaults.app.set(selectCandidateKeys, forKey: UserDefaultsKeys.selectCandidateKeys)
            Global.selectCandidateKeys = selectCandidateKeys.lowercased().map { $0 }
            logger.log("変換候補決定のキーを\"\(selectCandidateKeys, privacy: .public)\"に変更しました")
        }.store(in: &cancellables)

        $findCompletionFromAllDicts.dropFirst().sink { findCompletionFromAllDicts in
            UserDefaults.app.set(findCompletionFromAllDicts, forKey: UserDefaultsKeys.findCompletionFromAllDicts)
            Global.findCompletionFromAllDicts = findCompletionFromAllDicts
            logger.log("一般の辞書を使って補完するかを\(findCompletionFromAllDicts)に変更しました")
        }.store(in: &cancellables)

        $keyBindingSets.dropFirst().sink { [weak self] keyBindingSets in
            // デフォルトのキーバインド以外をUserDefaultsに保存する
            UserDefaults.app.set(keyBindingSets.filter({ $0.id != KeyBindingSet.defaultId }).map { $0.encode() },
                                      forKey: UserDefaultsKeys.keyBindingSets)
            Global.keyBinding = keyBindingSets.first { $0.id == self?.selectedKeyBindingSet.id } ?? KeyBindingSet.defaultKeyBindingSet
        }.store(in: &cancellables)

        $selectedKeyBindingSet.dropFirst().sink { selectedKeyBindingSet in
            if Global.keyBinding.id != selectedKeyBindingSet.id {
                logger.log("キーバインドのセットを \(Global.keyBinding.id, privacy: .public) から \(selectedKeyBindingSet.id, privacy: .public) に変更しました")
                UserDefaults.app.set(selectedKeyBindingSet.id, forKey: UserDefaultsKeys.selectedKeyBindingSetId)
                Global.keyBinding = selectedKeyBindingSet
            }
        }.store(in: &cancellables)

        $enterNewLine.dropFirst().sink { enterNewLine in
            logger.log("Enterキーで変換確定と一緒に改行する設定を\(enterNewLine ? "有効" : "無効", privacy: .public)にしました") 
            UserDefaults.app.set(enterNewLine, forKey: UserDefaultsKeys.enterNewLine)
            Global.enterNewLine = enterNewLine
        }.store(in: &cancellables)

        $showCompletion.dropFirst().sink { showCompletion in
            logger.log("補完候補表示を\(showCompletion ? "表示" : "非表示", privacy: .public)に変更しました")
            UserDefaults.app.set(showCompletion, forKey: UserDefaultsKeys.showCompletion)
            Global.showCompletion = showCompletion
        }.store(in: &cancellables)

        $showCandidateForCompletion.dropFirst().sink { showCandidateForCompletion in
            logger.log("変換候補を補完候補として表示を\(showCandidateForCompletion ? "表示" : "非表示", privacy: .public)に変更しました")
            UserDefaults.app.set(showCandidateForCompletion, forKey: UserDefaultsKeys.showCandidateForCompletion)
            Global.showCandidateForCompletion = showCandidateForCompletion
        }.store(in: &cancellables)

        $fixedCompletionByPeriod.dropFirst().sink { fixedCompletionByPeriod in
            logger.log("ピリオドで補完候補の最初の要素で確定する設定を\(fixedCompletionByPeriod ? "有効" : "無効", privacy: .public)に変更しました")
            UserDefaults.app.set(fixedCompletionByPeriod, forKey: UserDefaultsKeys.fixedCompletionByPeriod)
            Global.fixedCompletionByPeriod = fixedCompletionByPeriod
        }.store(in: &cancellables)

        $systemDict.dropFirst().sink { systemDict in
            logger.log("注釈で使用するシステム辞書を \(systemDict.rawValue, privacy: .public) に変更しました")
            UserDefaults.app.set(systemDict.rawValue, forKey: UserDefaultsKeys.systemDict)
            Global.systemDict = systemDict
        }.store(in: &cancellables)

        $selectingBackspace.dropFirst().sink { selectingBackspace in
            logger.log("変換候補選択時のバックスペースの挙動を \(selectingBackspace.description, privacy: .public) に変更しました")
            UserDefaults.app.set(selectingBackspace.rawValue, forKey: UserDefaultsKeys.selectingBackspace)
            Global.selectingBackspace = selectingBackspace
        }.store(in: &cancellables)

        $comma.combineLatest($period).dropFirst().sink { (comma, period) in
            logger.log("句読点の入力が変更されました。 カンマ: \(comma.description, privacy: .public), ピリオド: \(period.description, privacy: .public)")
            let punctuation = Punctuation(comma: comma, period: period)
            Global.punctuation = punctuation
            UserDefaults.app.set(punctuation.rawValue, forKey: UserDefaultsKeys.punctuation)
        }.store(in: &cancellables)

        $ignoreUserDictInPrivateMode.dropFirst().sink { ignoreUserDictInPrivateMode in
            logger.log("プライベートモードでユーザー辞書を \(ignoreUserDictInPrivateMode ? "参照しない" : "参照する", privacy: .public) に変更しました")
            Global.ignoreUserDictInPrivateMode.send(ignoreUserDictInPrivateMode)
            UserDefaults.app.set(ignoreUserDictInPrivateMode, forKey: UserDefaultsKeys.ignoreUserDictInPrivateMode)
        }.store(in: &cancellables)
        
        $showInputIconModal.dropFirst().sink { showInputModePanel in
            UserDefaults.app.set(showInputModePanel, forKey: UserDefaultsKeys.showInputModePanel)
            logger.log("入力モードアイコンを\(showInputModePanel ? "表示" : "非表示", privacy: .public)に変更しました")
        }.store(in: &cancellables)

        $showMarkedTextMarker.dropFirst().sink { showMarkedTextMarker in
            UserDefaults.app.set(showMarkedTextMarker, forKey: UserDefaultsKeys.showsMarkedTextMarker)
            logger.log("▽と▼の表示を\(showMarkedTextMarker ? "表示" : "非表示", privacy: .public)に変更しました")
            Global.showMarkedTextMarker = showMarkedTextMarker
        }.store(in: &cancellables)

        $candidateListDirection.dropFirst().sink { candidateListDirection in
            UserDefaults.app.set(candidateListDirection.rawValue, forKey: UserDefaultsKeys.candidateListDirection)
            logger.log("変換候補リストを\(candidateListDirection == .vertical ? "縦" : "横", privacy: .public)で表示するように変更しました")
            Global.candidateListDirection.send(candidateListDirection)
        }.store(in: &cancellables)

        $dateYomis.dropFirst().sink { [weak self] dateYomis in
            if let self {
                self.saveDateConversions(dateYomis: dateYomis, dateConversions: self.dateConversions)
            }
            logger.log("日付変換の読みリストを更新しました")
            Global.dictionary.dateYomis = dateYomis
        }.store(in: &cancellables)

        $dateConversions.dropFirst().sink { [weak self] dateConversions in
            if let self {
                self.saveDateConversions(dateYomis: self.dateYomis, dateConversions: dateConversions)
            }
            logger.log("日付変更の変換候補を更新しました")
            Global.dictionary.dateConversions = dateConversions
        }.store(in: &cancellables)

        $registerKatakana.dropFirst().sink { registerKatakana in
            UserDefaults.app.set(registerKatakana, forKey: UserDefaultsKeys.registerKatakana)
            logger.log("カタカナで確定した単語を辞書に保存する設定を\(registerKatakana ? "有効" : "無効", privacy: .public)に変更しました")
            Global.registerKatakana = registerKatakana
        }.store(in: &cancellables)

        $ignoreLeadingSpacesWhenRegistering.dropFirst().sink { ignoreLeadingSpacesWhenRegistering in
            UserDefaults.app.set(ignoreLeadingSpacesWhenRegistering, forKey: UserDefaultsKeys.ignoreLeadingSpacesWhenRegistering)
            logger.log("単語登録中に先頭のスペースを無視する設定を\(ignoreLeadingSpacesWhenRegistering ? "有効" : "無効", privacy: .public)に変更しました")
            Global.ignoreLeadingSpacesWhenRegistering = ignoreLeadingSpacesWhenRegistering
        }.store(in: &cancellables)

        $backToSelectingFromRegistering.dropFirst().sink { backToSelectingFromRegistering in
            UserDefaults.app.set(backToSelectingFromRegistering, forKey: UserDefaultsKeys.backToSelectingFromRegistering)
            logger.log("単語登録中に前候補キーもしくはバックスペースキーで候補選択に戻る設定を\(backToSelectingFromRegistering ? "有効" : "無効", privacy: .public)に変更しました")
            Global.backToSelectingFromRegistering = backToSelectingFromRegistering
        }.store(in: &cancellables)

        $yomiCompletionByTabInRegistering.dropFirst().sink { yomiCompletionByTabInRegistering in
            UserDefaults.app.set(yomiCompletionByTabInRegistering, forKey: UserDefaultsKeys.yomiCompletionByTabInRegistering)
            logger.log("辞書登録時にタブキーで読みを補完する設定を\(yomiCompletionByTabInRegistering ? "有効" : "無効", privacy: .public)に変更しました")
            Global.yomiCompletionByTabInRegistering = yomiCompletionByTabInRegistering
        }.store(in: &cancellables)

        $selectedKanaRule.dropFirst().sink { [weak self] selectedKanaRule in
            guard let self else { return }
            if selectedKanaRule.isEmpty {
                logger.log("ローマ字かな変換ルールをデフォルトに変更しました")
                UserDefaults.app.set("", forKey: UserDefaultsKeys.kanaRule)
                Global.kanaRule = Global.defaultKanaRule
            } else {
                if let kanaRule = self.kanaRules.first(where: { $0.id == selectedKanaRule }) {
                    logger.log("ローマ字かな変換ルールを\(selectedKanaRule, privacy: .public)に変更しました")
                    UserDefaults.app.set(selectedKanaRule, forKey: UserDefaultsKeys.kanaRule)
                    Global.kanaRule = kanaRule
                }
            }
        }.store(in: &cancellables)

        $inputModeColorSets.dropFirst().sink { settings in
            var dict: [String: Any] = [:]
            for (mode, setting) in settings {
                dict[mode.rawValue] = setting.encode()
            }
            UserDefaults.app.set(dict, forKey: UserDefaultsKeys.inputModePanel)
            Global.inputModePanel.updateColorSets(settings)
        }.store(in: &cancellables)

        $syncSettingsWithiCloud.dropFirst().removeDuplicates().sink { [weak self] syncSettingsWithiCloud in
            logger.log("設定のiCloud同期を\(syncSettingsWithiCloud ? "有効" : "無効", privacy: .public)にしました")
            UserDefaults.app.set(syncSettingsWithiCloud, forKey: UserDefaultsKeys.syncSettingsWithiCloud)
            // 開始はenableSyncSettingsWithiCloud(initialSync:)と
            // startSyncSettingsWithiCloudIfEnabled()だけが行う。
            // ここでstartすると、どちらの設定を使うかユーザーに確認せずに開始してしまう。
            if !syncSettingsWithiCloud {
                self?.settingsSync?.stop()
            }
        }.store(in: &cancellables)

        $syncedSettingsCategories.dropFirst().removeDuplicates().sink { [weak self] categories in
            UserDefaults.app.set(categories.map { $0.rawValue }.sorted(), forKey: UserDefaultsKeys.syncedSettingsCategories)
            logger.log("iCloudで同期する設定のカテゴリを\(categories.count)件に変更しました")
            self?.settingsSync?.setCategories(categories)
        }.store(in: &cancellables)

        NotificationCenter.default.publisher(for: notificationNameFileDictStatus).receive(on: RunLoop.main).sink { [weak self] notification in
            if let loadEvent = notification.object as? FileDict.StatusEvent, let self {
                if let userDict = Global.dictionary.userDict as? FileDict, userDict.id == loadEvent.id {
                    self.userDictLoadingStatus = loadEvent.status
                    // 読み込み失敗通知はファイル読み込み (.load) のときだけ出す。
                    if loadEvent.trigger == .load {
                        if case .fail(let error) = loadEvent.status {
                            UNNotifier.sendNotificationForUserDict(readError: error)
                        } else if case .loaded(_, let failureCount) = loadEvent.status, failureCount > 0 {
                            UNNotifier.sendNotificationForUserDict(failureEntryCount: failureCount)
                        }
                    }
                } else {
                    self.dictLoadingStatuses[loadEvent.id] = loadEvent.status
                }
            }
        }
        .store(in: &cancellables)

        // 同期の開始はGlobal.dictionaryなどの初期化が終わったあとに
        // startSyncSettingsWithiCloudIfEnabled()を呼んで行う
        settingsSync = keyValueStore.map {
            SettingsSync(store: $0, settingsViewModel: self, categories: syncedSettingsCategories)
        }
    }

    /// iCloudとこのMacで値が異なる設定のキーをカテゴリごとに返す。
    /// 空なら衝突がないのでどちらの設定を使うかをユーザーに聞く必要はない。
    func syncConflicts(categories: Set<SettingsSync.Category>) -> [SettingsSync.Category: [String]] {
        settingsSync?.conflicts(categories: categories) ?? [:]
    }

    /// 設定のiCloud同期が有効なら開始する。
    /// 取り込んだ設定がGlobalの各要素を更新するため、Global.dictionaryなどの初期化が終わってから呼ぶこと。
    func startSyncSettingsWithiCloudIfEnabled() {
        guard syncSettingsWithiCloud else {
            return
        }
        // アプリが動いていない間に他のMacで変更された設定を取り込んだかもしれないので知らせる
        if let appliedCategories = settingsSync?.start(initialSync: .pullRemote), !appliedCategories.isEmpty {
            notifyRemoteSettingsApplied(appliedCategories)
        }
    }

    /// ユーザー辞書のiCloud同期が利用可能かどうか。macOS 14以降でCloudKitのentitlementがあるビルドのみ利用可能
    static var isUserDictSyncAvailable: Bool {
        if #available(macOS 14, *) {
            UserDictSyncer.isAvailable
        } else {
            false
        }
    }

    /// ユーザー辞書のiCloud同期が有効なら開始する。Global.dictionaryの初期化が終わってから呼ぶこと。
    func startSyncUserDictWithiCloudIfEnabled() {
        guard syncUserDictWithiCloud else { return }
        startUserDictSyncer()
    }

    /// ユーザー辞書のiCloud同期を有効にする
    /// - Parameter initialSyncMode: 同期開始前からあるユーザー辞書の変換候補をどう扱うか
    func enableSyncUserDictWithiCloud(initialSyncMode: UserDictInitialSyncMode) {
        guard !isDeletingUserDictFromiCloud else { return }
        logger.log("ユーザー辞書のiCloud同期を有効にしました")
        userDictSyncNotice = nil
        UserDefaults.app.set(initialSyncMode.rawValue, forKey: UserDefaultsKeys.userDictInitialSyncMode)
        setSyncUserDictWithiCloud(true)
        startUserDictSyncer()
    }

    /**
     * ユーザー辞書のiCloud同期を無効にする。
     *
     * 無効にしている間の変換・削除は同期しないので、同期状態を破棄して、
     * 次に有効にするときは初回同期からやり直す。iCloud上のデータは削除しない。
     */
    func disableSyncUserDictWithiCloud() {
        guard !isDeletingUserDictFromiCloud else { return }
        logger.log("ユーザー辞書のiCloud同期を無効にしました")
        if #available(macOS 14, *) {
            if let syncer = currentUserDictSyncer {
                // 直後に有効化されても、止め終わってから新しいsyncerを始められるように覚えておく
                let previousStopTask = userDictSyncerStopTask
                userDictSyncerStopTask = Task {
                    await previousStopTask?.value
                    await syncer.reset()
                }
            } else {
                UserDictSyncer.removeState(from: .app)
            }
        }
        setSyncUserDictWithiCloud(false)
    }

    /// 同期の有効・無効を保存する。無効にするときは、syncerを手放し、初回同期のモード・最終同期の日時・同期の状態も消す
    private func setSyncUserDictWithiCloud(_ enabled: Bool) {
        syncUserDictWithiCloud = enabled
        UserDefaults.app.set(enabled, forKey: UserDefaultsKeys.syncUserDictWithiCloud)
        if !enabled {
            userDictSyncer = nil
            UserDefaults.app.removeObject(forKey: UserDefaultsKeys.userDictInitialSyncMode)
            UserDefaults.app.removeObject(forKey: UserDefaultsKeys.userDictLastSyncedAt)
            userDictSyncStatus = UserDictSyncStatus()
        }
    }

    /**
     * iCloudに保存したユーザー辞書をすべて削除し、このMacの同期を無効にする。
     *
     * 同期している他のMacは削除を検知して同期を停止する。各Macのユーザー辞書自体は削除しない。
     */
    func deleteUserDictFromiCloud() {
        guard #available(macOS 14, *), UserDictSyncer.isAvailable, !isDeletingUserDictFromiCloud else { return }
        isDeletingUserDictFromiCloud = true
        let syncer = currentUserDictSyncer
        let stopTask = userDictSyncerStopTask
        logger.log("iCloudからユーザー辞書の削除を開始します")
        Task {
            defer { isDeletingUserDictFromiCloud = false }
            do {
                if let syncer {
                    try await syncer.deleteAllFromiCloud()
                } else {
                    // 無効化直後だと前のsyncerがまだ止まり切っていないので、止め終わるのを待ってから消す
                    await stopTask?.value
                    try await UserDictSyncer.deleteAllFromiCloud(
                        database: CKContainer(identifier: UserDictSyncer.containerIdentifier).privateCloudDatabase)
                }
                setSyncUserDictWithiCloud(false)
                logger.log("iCloudからユーザー辞書の削除が完了し、このMacのユーザー辞書の同期を無効にしました")
                userDictSyncNotice = .success(String(localized: "UserDictDeletedFromiCloud"))
            } catch {
                logger.error("iCloudからユーザー辞書を削除できませんでした: \(error)")
                userDictSyncNotice = .failure(error)
            }
        }
    }

    /// ユーザー辞書をiCloudと今すぐ同期する
    func syncUserDictWithiCloudNow() {
        guard !isDeletingUserDictFromiCloud else { return }
        if #available(macOS 14, *), let syncer = currentUserDictSyncer {
            Task { await syncer.syncNow() }
        }
    }

    /// ユーザー辞書のiCloud同期を開始する。前のsyncerを止めている途中なら、止め終わってから開始する
    private func startUserDictSyncer() {
        guard #available(macOS 14, *), UserDictSyncer.isAvailable, userDictSyncer == nil else { return }
        let initialSyncMode = UserDefaults.app.string(forKey: UserDefaultsKeys.userDictInitialSyncMode)
            .flatMap(UserDictInitialSyncMode.init(rawValue:))
        let syncer = UserDictSyncer(userDict: Global.dictionary, initialSyncMode: initialSyncMode)
        syncer.delegate = self
        // start()の中で状態を知らせるので、先に今のsyncerにしておく
        userDictSyncer = syncer
        // 前のsyncerのreset()が終わる前にstart()すると、同じユーザー辞書に2つのセッションが動き、
        // resetが消す同期状態が新しいセッションのものを巻き込むので、止め終わるのを待ってから始める
        let stopTask = userDictSyncerStopTask
        Task { [weak self] in
            await stopTask?.value
            guard let self, self.syncUserDictWithiCloud, self.userDictSyncer === syncer else { return }
            if self.userDictSyncerStopTask == stopTask { self.userDictSyncerStopTask = nil }
            syncer.start()
        }
    }

    /// 設定のiCloud同期を有効にする。
    /// iCloudの設定を取り込んでもユーザー自身の操作によるものなので通知しない。
    /// - Parameter initialSync: 有効にした時点でこのMacとiCloudのどちらの設定を優先するか
    func enableSyncSettingsWithiCloud(initialSync: SettingsSync.InitialSync) {
        settingsSync?.start(initialSync: initialSync)
        syncSettingsWithiCloud = true
    }

    /**
     * iCloudに保存した設定をすべて削除する。
     *
     * 削除したあとに同期が再開すると同じ値が送り直されてしまうので、
     * 同期を無効にし、選択していたカテゴリもすべて外す。
     */
    func removeAllSyncedSettingsFromiCloud() {
        settingsSync?.removeAllRemoteSettings()
        syncSettingsWithiCloud = false
        syncedSettingsCategories = []
    }

    /// iCloudに保存されている値をJSON文字列で返す。デバッグ用。
    func remoteSyncedValuesJSON() -> String {
        settingsSync?.remoteValuesJSON() ?? "{}"
    }

    /// 同期する設定のカテゴリを有効にする
    /// - Parameters:
    ///   - category: 有効にするカテゴリ
    ///   - resolution: iCloudとこのMacで値が異なるときにどちらを優先するか
    func enableSyncedSettingsCategory(_ category: SettingsSync.Category, resolution: SettingsSync.InitialSync) {
        var categories = syncedSettingsCategories
        categories.insert(category)
        settingsSync?.setCategories(categories, resolution: resolution)
        // syncedSettingsCategoriesのsinkもsetCategoriesを呼ぶが、
        // すでに反映済みなので何も起きない
        syncedSettingsCategories = categories
    }

    /// 他のMacで変更された設定をiCloudから取り込んだときに ``SettingsSync`` から呼ばれる
    func didApplyRemoteSettings(categories: Set<SettingsSync.Category>) {
        notifyRemoteSettingsApplied(categories)
    }

    /**
     * iCloudから取り込んだ設定をUserDefaultsから読み直して反映する。
     *
     * 値の保存とGlobalへの反映は各プロパティのsinkが行うため、ここではプロパティの更新だけを行う。
     * ``SettingsSync/syncedKeys`` のキーはすべて扱うこと。
     *
     * - Returns: 反映方法が実装されているキーならtrue
     */
    @discardableResult
    func applySyncedValue(key: String) -> Bool {
        switch key {
        case UserDefaultsKeys.showAnnotation:
            showAnnotation = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.inlineCandidateCount:
            inlineCandidateCount = UserDefaults.app.integer(forKey: key)
        case UserDefaultsKeys.displayCandidateCount:
            displayCandidateCount = UserDefaults.app.integer(forKey: key)
        case UserDefaultsKeys.candidatesFontFamily:
            candidatesFontFamily = UserDefaults.app.string(forKey: key) ?? ""
        case UserDefaultsKeys.candidatesFontSize:
            candidatesFontSize = UserDefaults.app.integer(forKey: key)
        case UserDefaultsKeys.overridesCandidatesBackgroundColor:
            overridesCandidatesBackgroundColor = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.candidatesBackgroundColor:
            if let serialized = UserDefaults.app.string(forKey: key), let color = ColorEncoding.decode(serialized) {
                candidatesBackgroundColor = color
            }
        case UserDefaultsKeys.annotationFontFamily:
            annotationFontFamily = UserDefaults.app.string(forKey: key) ?? ""
        case UserDefaultsKeys.annotationFontSize:
            annotationFontSize = UserDefaults.app.integer(forKey: key)
        case UserDefaultsKeys.overridesAnnotationBackgroundColor:
            overridesAnnotationBackgroundColor = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.annotationBackgroundColor:
            if let serialized = UserDefaults.app.string(forKey: key), let color = ColorEncoding.decode(serialized) {
                annotationBackgroundColor = color
            }
        case UserDefaultsKeys.selectCandidateKeys:
            // 手で書き換えられた値などで候補パネルの表示が範囲外アクセスしないように不正な値はデフォルト値にする。
            selectCandidateKeys = SelectCandidateKeys.sanitize(UserDefaults.app.string(forKey: key))
        case UserDefaultsKeys.enterNewLine:
            enterNewLine = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.showCompletion:
            showCompletion = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.showCandidateForCompletion:
            showCandidateForCompletion = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.fixedCompletionByPeriod:
            fixedCompletionByPeriod = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.findCompletionFromAllDicts:
            findCompletionFromAllDicts = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.registerKatakana:
            registerKatakana = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.ignoreLeadingSpacesWhenRegistering:
            ignoreLeadingSpacesWhenRegistering = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.backToSelectingFromRegistering:
            backToSelectingFromRegistering = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.yomiCompletionByTabInRegistering:
            yomiCompletionByTabInRegistering = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.selectingBackspace:
            if let selectingBackspace = SelectingBackspace(rawValue: UserDefaults.app.integer(forKey: key)) {
                self.selectingBackspace = selectingBackspace
            }
        case UserDefaultsKeys.punctuation:
            let rawValue = UserDefaults.app.integer(forKey: key)
            if let comma = Punctuation.Comma(rawValue: rawValue), let period = Punctuation.Period(rawValue: rawValue) {
                self.comma = comma
                self.period = period
            }
        case UserDefaultsKeys.candidateListDirection:
            if let candidateListDirection = CandidateListDirection(rawValue: UserDefaults.app.integer(forKey: key)) {
                self.candidateListDirection = candidateListDirection
            }
        case UserDefaultsKeys.showsMarkedTextMarker:
            showMarkedTextMarker = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.showInputModePanel:
            showInputIconModal = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.inputModePanel:
            inputModeColorSets = Self.loadInputModeColorSets()
        case UserDefaultsKeys.keyBindingSets:
            keyBindingSets = Self.loadKeyBindingSets()
            // 選択中のキーバインドが更新された場合に備えて選択し直す
            if let selectedKeyBindingSet = keyBindingSets.first(where: { $0.id == self.selectedKeyBindingSet.id }) {
                self.selectedKeyBindingSet = selectedKeyBindingSet
            }
        case UserDefaultsKeys.selectedKeyBindingSetId:
            let selectedKeyBindingSetId = UserDefaults.app.string(forKey: key) ?? KeyBindingSet.defaultId
            if let selectedKeyBindingSet = keyBindingSets.first(where: { $0.id == selectedKeyBindingSetId }) {
                self.selectedKeyBindingSet = selectedKeyBindingSet
            } else {
                logger.log("iCloudから取り込んだキーバインド \(selectedKeyBindingSetId, privacy: .public) が見つかりません")
            }
        case UserDefaultsKeys.dateConversions:
            (dateYomis, dateConversions) = Self.loadDateConversions()
        case UserDefaultsKeys.workarounds:
            workaroundApplications = Self.loadWorkaroundApplications()
        case UserDefaultsKeys.directModeBundleIdentifiers:
            if let bundleIdentifiers = UserDefaults.app.array(forKey: key) as? [String] {
                directModeApplications = bundleIdentifiers.map { DirectModeApplication(bundleIdentifier: $0) }
            }
        case UserDefaultsKeys.systemDict:
            if let systemDictId = UserDefaults.app.string(forKey: key), let systemDict = SystemDict.Kind(rawValue: systemDictId) {
                self.systemDict = systemDict
            }
        case UserDefaultsKeys.ignoreUserDictInPrivateMode:
            ignoreUserDictInPrivateMode = UserDefaults.app.bool(forKey: key)
        case UserDefaultsKeys.completionConfirmationTimeLimit:
            completionConfirmationTimeLimit = UserDefaults.app.integer(forKey: key)
        case UserDefaultsKeys.skkservAutoDisableThreshold:
            skkservAutoDisableThreshold = UserDefaults.app.integer(forKey: key)
        default:
            logger.error("iCloudから取り込んだ設定 \(key, privacy: .public) の反映方法が実装されていません")
            return false
        }
        return true
    }

    /// UserDefaultsからiCloudで同期する設定のカテゴリを読み込む。
    /// ユーザーが選んだものだけを同期したいので、設定がない場合はどのカテゴリも同期しない。
    private static func loadSyncedSettingsCategories() -> Set<SettingsSync.Category> {
        guard let rawValues = UserDefaults.app.array(forKey: UserDefaultsKeys.syncedSettingsCategories) as? [String] else {
            return []
        }
        return Set(rawValues.compactMap { SettingsSync.Category(rawValue: $0) })
    }

    /// UserDefaultsからワークアラウンドの設定を読み込む
    private static func loadWorkaroundApplications() -> [WorkaroundApplication] {
        UserDefaults.app.array(forKey: UserDefaultsKeys.workarounds)?.compactMap {
            ($0 as? [String: Any]).flatMap(WorkaroundApplication.init)
        } ?? []
    }

    /// UserDefaultsからキーバインドの設定を読み込む。デフォルトのキーバインドを先頭に含む。
    private static func loadKeyBindingSets() -> [KeyBindingSet] {
        let customizedKeyBindingSets = UserDefaults.app.array(forKey: UserDefaultsKeys.keyBindingSets)?.compactMap {
            if let dict = $0 as? [String: Any] {
                KeyBindingSet(dict: dict)
            } else {
                nil
            }
        }
        return [KeyBindingSet.defaultKeyBindingSet] + (customizedKeyBindingSets ?? [])
    }

    /// UserDefaultsから日時変換の設定を読み込む
    private static func loadDateConversions() -> (yomis: [DateConversion.Yomi], conversions: [DateConversion]) {
        if let dateConversionDict = UserDefaults.app.dictionary(forKey: UserDefaultsKeys.dateConversions),
           let dateConversionsRaw = dateConversionDict["conversions"] as? [[String: Any]],
           let dateYomisRaw = dateConversionDict["yomis"] as? [[String: Any]] {
            return (dateYomisRaw.compactMap({ DateConversion.Yomi(dict: $0) }),
                    dateConversionsRaw.compactMap({ DateConversion(dict: $0) }))
        } else {
            return ([], [])
        }
    }

    /// UserDefaultsから入力モードのモーダルの色設定を読み込む
    private static func loadInputModeColorSets() -> [InputMode: InputModeColorSet] {
        var inputModeColorSets: [InputMode: InputModeColorSet] = [:]
        let dict = UserDefaults.app.dictionary(forKey: UserDefaultsKeys.inputModePanel)
        for mode in InputMode.allCases {
            if let modeDict = dict?[mode.rawValue] as? [String: Any], let setting = InputModeColorSet(modeDict) {
                inputModeColorSets[mode] = setting
            } else {
                inputModeColorSets[mode] = .defaultColorSet
            }
        }
        return inputModeColorSets
    }

    // PreviewProvider用
    internal init() throws {
        dictionariesDirectoryUrl = try FileManager.default.url(
            for: .documentDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: false
        ).appending(path: "Dictionaries")
        notifyRemoteSettingsApplied = { _ in }
        notifyRemoteUserDictApplied = { _ in }
        selectedInputSourceId = InputSource.defaultInputSourceId
        showAnnotation = true
        inlineCandidateCount = 3
        displayCandidateCount = 9
        workaroundApplications = []
        candidatesFontSize = 13
        candidatesFontFamily = ""
        overridesCandidatesBackgroundColor = false
        candidatesBackgroundColor = .blue
        annotationFontSize = 13
        annotationFontFamily = ""
        overridesAnnotationBackgroundColor = false
        annotationBackgroundColor = .blue
        skkservDictSetting = SKKServDictSetting(
            enabled: true,
            address: "127.0.0.1",
            port: 1178,
            requestEncoding: .japaneseEUC,
            responseEncoding: .japaneseEUC,
            saveToUserDict: true,
            enableCompletion: false)
        selectCandidateKeys = SelectCandidateKeys.default
        findCompletionFromAllDicts = false
        keyBindingSets = [KeyBindingSet.defaultKeyBindingSet]
        selectedKeyBindingSet = KeyBindingSet.defaultKeyBindingSet
        enterNewLine = false
        showCompletion = true
        showCandidateForCompletion = true
        fixedCompletionByPeriod = true
        registerKatakana = false
        ignoreLeadingSpacesWhenRegistering = true
        backToSelectingFromRegistering = false
        yomiCompletionByTabInRegistering = false
        systemDict = .daijirin
        selectingBackspace = SelectingBackspace.default
        comma = Punctuation.default.comma
        period = Punctuation.default.period
        ignoreUserDictInPrivateMode = false
        showInputIconModal = true
        showMarkedTextMarker = true
        candidateListDirection = .vertical
        dateYomis = [
            DateConversion.Yomi(yomi: "today", relative: .now),
            DateConversion.Yomi(yomi: "tomorrow", relative: .tomorrow),
            DateConversion.Yomi(yomi: "yesterday", relative: .yesterday),
        ]
        dateConversions = [
            DateConversion(format: "yyyy-MM-dd", locale: .enUS, calendar: .gregorian),
            DateConversion(format: "Gy年M月d日(E)", locale: .jaJP, calendar: .japanese),
        ]
        selectedKanaRule = ""
        inputModeColorSets = Dictionary(uniqueKeysWithValues: InputMode.allCases.map { ($0, .defaultColorSet) })
        skkservAutoDisableThreshold = 3
        completionConfirmationTimeLimit = 500
        syncSettingsWithiCloud = false
        syncedSettingsCategories = Set(SettingsSync.Category.allCases)
        syncUserDictWithiCloud = false
    }

    // InputModeSettingsViewのPreviewProvider用
    internal convenience init(inputModeColorSets: [InputMode: InputModeColorSet]) throws {
        try self.init()
        self.inputModeColorSets = inputModeColorSets
    }

    // DictionaryViewのPreviewProvider用
    internal convenience init(dictSettings: [DictSetting]) throws {
        try self.init()
        self.dictSettings = dictSettings
    }

    // DirectModeViewのPreviewProvider用
    internal convenience init(directModeApplications: [DirectModeApplication]) throws {
        try self.init()
        self.directModeApplications = directModeApplications
    }

    // GeneralViewのPreviewProvider用
    internal convenience init(inputSources: [InputSource]) throws {
        try self.init()
        self.inputSources = inputSources
    }

    // WorkaroundViewのPreviewProvider用
    internal convenience init(workaroundApplications: [WorkaroundApplication]) throws {
        try self.init()
        self.workaroundApplications = workaroundApplications
    }

    // SKKServDictViewのPreviewProvider用
    internal convenience init(skkservDictSetting: SKKServDictSetting) throws {
        try self.init()
        self.skkservDictSetting = skkservDictSetting
    }

    // KeyBindingViewのPreviewProvider用
    internal convenience init(keyBindings: [KeyBinding]) throws {
        try self.init()
        let keyBindingSet = KeyBindingSet(id: "preview", values: keyBindings)
        keyBindingSets = [keyBindingSet]
        selectedKeyBindingSet = keyBindingSet
    }

    // KeyBindingSetViewのPreviewProvider用
    internal convenience init(selectedKeyBindingSet: KeyBindingSet?) throws {
        try self.init()
        self.selectedKeyBindingSet = selectedKeyBindingSet ?? KeyBindingSet.defaultKeyBindingSet
    }

    /**
     * 辞書ファイルが追加・削除された通知を受け取りdictSettingsを更新する処理をセットアップします。
     *
     * dictSettingsが設定されてから呼び出すこと。じゃないとSKK-JISYO.Lのようなファイルが
     * refreshDictionariesDirectoryでfileDictsにない辞書ディレクトリにあるファイルとして
     * enabled=falseでfileDictsに追加されてしまい、読み込みスキップされたというログがでてしまうため。
     */
    func setupNotification() {
        NotificationCenter.default.publisher(for: notificationNameDictFileDidAppear).receive(on: RunLoop.main)
            .sink { [weak self] notification in
                if let self, let url = notification.object as? URL {
                    let lowercasedFilename = url.lastPathComponent.lowercased()
                    if self.dictSettings.allSatisfy({ $0.filename != url.lastPathComponent }) {
                        let type: FileDictType =
                        if lowercasedFilename.hasSuffix(".json") || lowercasedFilename.hasSuffix(".json.gz") {
                            .json
                        } else if url.lastPathComponent.contains("utf8") {
                            .traditional(.utf8)
                        } else {
                            .traditional(.japaneseEUC)
                        }
                        self.dictSettings.append(DictSetting(filename: url.lastPathComponent,
                                                             enabled: false,
                                                             type: type,
                                                             saveToUserDict: true))
                    }
                }
            }.store(in: &cancellables)

        NotificationCenter.default.publisher(for: notificationNameDictFileDidMove).receive(on: RunLoop.main)
            .sink { [weak self] notification in
                if let self, let url = notification.object as? URL {
                    // 辞書設定から移動したファイルを削除する
                    // FIXME: 削除ではなくリネームなら追従する
                    self.dictSettings = self.dictSettings.filter({ $0.filename != url.lastPathComponent })
                }
            }.store(in: &cancellables)

        NotificationCenter.default.publisher(for: notificationNameKanaRuleDidAppear).receive(on: RunLoop.main)
            .sink { [weak self] notification in
                if let self, let kanaRule = notification.object as? Romaji {
                    if self.kanaRules.allSatisfy({ $0.id != kanaRule.id }) {
                        self.kanaRules.append(kanaRule)
                    }
                }
            }.store(in: &cancellables)

        NotificationCenter.default.publisher(for: notificationNameKanaRuleDidChange).receive(on: RunLoop.main)
            .sink { [weak self] notification in
                if let self, let kanaRule = notification.object as? Romaji {
                    if let index = self.kanaRules.firstIndex(where: { $0.id == kanaRule.id }) {
                        self.kanaRules[index] = kanaRule
                    } else {
                        self.kanaRules.append(kanaRule)
                    }
                    if self.selectedKanaRule == kanaRule.id {
                        Global.kanaRule = kanaRule
                    }
                }
            }.store(in: &cancellables)

        NotificationCenter.default.publisher(for: notificationNameKanaRuleDidMove).receive(on: RunLoop.main)
            .sink { [weak self] notification in
                if let self, let kanaRuleId = notification.object as? Romaji.ID {
                    self.kanaRules = self.kanaRules.filter({ $0.id != kanaRuleId })
                    if self.selectedKanaRule == kanaRuleId {
                        self.selectedKanaRule = ""
                    }
                }
            }.store(in: &cancellables)
    }

    /**
     * リリースの確認を行う
     */
    func fetchLatestRelease() async throws -> Release {
        fetchingRelease = true
        defer {
            fetchingRelease = false
        }
        let release = try await LatestReleaseFetcher.shared.fetch()
        latestRelease = release
        return release
    }

    func addDateConversion(format: String, locale: DateConversion.DateConversionLocale, calendar: DateConversion.DateConversionCalendar) {
        if format.isEmpty {
            logger.error("書式が空の日付変換候補は追加できません")
        } else {
            dateConversions.append(DateConversion(format: format, locale: locale, calendar: calendar))
        }
    }

    func updateDateConversion(id: UUID, format: String, locale: DateConversion.DateConversionLocale, calendar: DateConversion.DateConversionCalendar) {
        if format.isEmpty {
            logger.error("書式が空の日付変換候補は更新できません")
        } else {
            guard let index = dateConversions.firstIndex(where: { $0.id == id }) else { return }
            dateConversions[index] = DateConversion(id: id, format: format, locale: locale, calendar: calendar)
        }
    }

    func updateDirectModeApplication(index: Int, displayName: String, icon: NSImage) {
        directModeApplications[index].displayName = displayName
        directModeApplications[index].icon = icon
    }

    func updateWorkaroundApplication(index: Int, displayName: String, icon: NSImage) {
        workaroundApplications[index].displayName = displayName
        workaroundApplications[index].icon = icon
    }

    /// 互換性設定を追加 or 更新する
    func upsertWorkaroundApplication(bundleIdentifier: String, insertBlankString: Bool, treatFirstCharacterAsMarkedText: Bool, showMarkerWhenEmpty: Bool) {
        if let index = workaroundApplications.firstIndex(where: { $0.bundleIdentifier == bundleIdentifier }) {
            let application = workaroundApplications[index]
            workaroundApplications[index] = WorkaroundApplication(bundleIdentifier: application.bundleIdentifier,
                                                                  insertBlankString: insertBlankString,
                                                                  treatFirstCharacterAsMarkedText: treatFirstCharacterAsMarkedText,
                                                                  showMarkerWhenEmpty: showMarkerWhenEmpty,
                                                                  icon: application.icon,
                                                                  displayName: application.displayName)
        } else {
            workaroundApplications.append(WorkaroundApplication(bundleIdentifier: bundleIdentifier,
                                                                insertBlankString: insertBlankString,
                                                                treatFirstCharacterAsMarkedText: treatFirstCharacterAsMarkedText,
                                                                showMarkerWhenEmpty: showMarkerWhenEmpty))
        }
    }

    /// 選択中のKeyBindingSetのキーバインドを更新する
    func updateKeyBindingInputs(action: KeyBinding.Action, inputs: [KeyBinding.Input]) {
        guard selectedKeyBindingSet.id != KeyBindingSet.defaultId else {
            logger.error("デフォルトのキーバインドは変更できません")
            return
        }
        if let index = keyBindingSets.firstIndex(of: selectedKeyBindingSet) {
            keyBindingSets[index] = selectedKeyBindingSet.update(for: action, inputs: inputs)
            selectedKeyBindingSet = keyBindingSets[index]
            logger.log("キーバインドのセット \"\(self.selectedKeyBindingSet.id, privacy: .public)\" の \"\(action.localizedAction, privacy: .public)\" のキーバインドが更新されました")
        } else {
            logger.error("キーバインドのセット \"\(self.selectedKeyBindingSet.id, privacy: .public)\" が見つかりません")
        }
    }

    // 選択中のKeyBindingSetのactionへの割り当てをデフォルトのものにリセットする
    func resetKeyBindingInputs(action: KeyBinding.Action) {
        if let index = keyBindingSets.firstIndex(of: selectedKeyBindingSet) {
            if let defaultKeyBinding = KeyBindingSet.defaultKeyBindingSet.values.first(where: { $0.action == action }) {
                logger.log("キーバインドのセット \"\(self.selectedKeyBindingSet.id, privacy: .public)\" の \"\(action.localizedAction, privacy: .public)\" のキーバインドをリセットしました")
                keyBindingSets[index] = selectedKeyBindingSet.update(for: action, inputs: defaultKeyBinding.inputs)
                selectedKeyBindingSet = keyBindingSets[index]
            } else {
                logger.error("キーバインドのセット \"\(self.selectedKeyBindingSet.id, privacy: .public)\" が見つかりません")
            }
        }
    }

    /// 選択中のKeyBindingSetを削除して、ひとつ前のKeyBindingSetを選択する
    func deleteSelectedKeyBindingSet() {
        guard selectedKeyBindingSet.canDelete, let index = keyBindingSets.firstIndex(where: { $0.id == selectedKeyBindingSet.id }), index > 0 else {
            logger.error("キーバインドのセット \"\(self.selectedKeyBindingSet.id, privacy: .public)\" を削除できません")
            return
        }
        logger.log("キーバインドのセット \"\(self.selectedKeyBindingSet.id, privacy: .public)\" を削除しました")
        // keyBindingSetsのsinkが起動時に選んでいたセットをGlobal.keyBindingに入れてしまうので、
        // 削除してから選び直してselectedKeyBindingSetのsinkで上書きする
        keyBindingSets.remove(at: index)
        selectedKeyBindingSet = keyBindingSets[index - 1]
    }

    /// 利用可能なキー配列を読み込む
    func loadInputSources() {
        if let inputSources = InputSource.fetch() {
            // ABC (Qwerty) が一番上に来るようにソートする
            if let defaultInputSource = inputSources.first(where: { $0.id == InputSource.defaultInputSourceId }) {
                self.inputSources = [defaultInputSource] + inputSources.filter { $0.id != InputSource.defaultInputSourceId }
            } else {
                self.inputSources = inputSources
            }
        }
    }

    func saveDateConversions(dateYomis: [DateConversion.Yomi], dateConversions: [DateConversion]) {
        let dict = [
            "yomis": dateYomis.map { $0.encode() },
            "conversions": dateConversions.map({ $0.encode() }),
        ]
        UserDefaults.app.set(dict, forKey: UserDefaultsKeys.dateConversions)
    }
}

@available(macOS 14, *)
extension SettingsViewModel: UserDictSyncerDelegate {
    // 前のsyncerの完了通知が、新しく有効化したときに書いたuserDictInitialSyncModeを消さないよう、今のsyncerから届いたものだけを扱う
    func userDictSyncerDidCompleteInitialSync(_ syncer: UserDictSyncer) {
        guard userDictSyncer === syncer else { return }
        UserDefaults.app.removeObject(forKey: UserDefaultsKeys.userDictInitialSyncMode)
    }

    // 止めたsyncerはセッションを手放していて、セッションからの反映の通知を捨てるので届かない。そのため今のsyncerかは確かめない
    func userDictSyncer(_ syncer: UserDictSyncer, didApplyRemoteChanges changes: MemoryDict.CandidateChanges) {
        notifyRemoteUserDictApplied(changes)
    }

    // 無効化してすぐ有効化すると、止めている途中の前のsyncerから届くことがあるので、今のsyncerから届いたものだけを扱う
    func userDictSyncer(_ syncer: UserDictSyncer, didChangeStatus status: UserDictSyncStatus) {
        guard userDictSyncer === syncer else { return }
        userDictSyncStatus = status
    }

    // 無効化してすぐ有効化すると、止めている途中の前のsyncerから届くことがあるので、今のsyncerから届いたものだけを扱う
    func userDictSyncer(_ syncer: UserDictSyncer, didResetBecause reason: UserDictSyncResetReason) {
        guard userDictSyncer === syncer else { return }
        setSyncUserDictWithiCloud(false)
        userDictSyncNotice = .success(reason.localizedMessage)
        UNNotifier.sendNotificationForUserDictSyncStopped(reason: reason)
    }
}
