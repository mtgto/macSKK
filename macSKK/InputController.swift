// SPDX-FileCopyrightText: 2022 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

import Combine
import Foundation
import InputMethodKit

// AppleのAPIドキュメントにはIMKのコールバックがメインスレッドで呼ばれるとは明記されていないため、
// nonisolatedなコールバックからはmainSyncを経由してMainActorで処理を実行する。
// メインスレッドで呼ばれた場合はそのまま実行し、そうでない場合は警告ログを出してメインスレッドに同期実行する。
@MainActor
@objc(InputController)
class InputController: IMKInputController {
    /// 入力元のアプリケーション情報
    struct TargetApplication {
        // Android StudioのAndroidエミュレータのようにbundle identifierをもたないGUIアプリケーションはnil
        let bundleIdentifier: String?
        // FIXME: NSRunningApplicationから取得するので、表示名が取れないときもあるかもしれない?
        let localizedName: String?
    }

    private let stateMachine = StateMachine()
    private var targetApp: TargetApplication! = nil
    private var cancellables: Set<AnyCancellable> = []
    // Global.completionPanelが@MainActorなためnonisolatedなinitのプロパティ初期化式では生成できない。
    // setUp(inputClient:)で初期化する。
    private var completionPresenter: CompletionPresenter!
    private static let notFoundRange = NSRange(location: NSNotFound, length: NSNotFound)
    /// 変換候補として選択されている単語を流すストリーム
    private let selectedWord = PassthroughSubject<Word.Word?, Never>()
    /// 入力モードを表示するときに流すストリーム。
    private let displayInputModePanel = PassthroughSubject<InputMode, Never>()
    /// setValueで呼ばれたときに流すストリーム。非同期処理するために使用。
    private let inputModeChangedOutside = PassthroughSubject<InputMode, Never>().throttle(for: 0.1, scheduler: DispatchQueue.global(), latest: true)
    /// 入力を処理しないで直接入力させるかどうか
    private var directMode: Bool = false
    /// モード変更時に空白文字を一瞬追加するワークアラウンドを適用するかどうか
    private var insertBlankString: Bool = false
    /// 1文字目を常に未確定扱いするワークアラウンドを適用するかどうか
    private var treatFirstCharacterAsMarkedText: Bool = false
    /// 空のときには▽▼を表示するワークアラウンドを適用するかどうか
    private var showMarkerWhenEmpty: Bool = false

    /// nonisolatedなIMKコールバックから@MainActorな処理を同期実行するためのヘルパー。
    /// IMKのコールバックは経験上メインスレッドで呼ばれるが、APIドキュメントには明記されていないため、
    /// メインスレッド以外から呼ばれた場合は警告ログを出した上でメインスレッドに同期実行する。
    ///
    /// self(非Sendable)の受け渡しもここで行うため、workは@MainActor隔離された状態のselfを引数で受け取る。
    /// 呼び出し側でnonisolated(unsafe)を書く必要があるのはIMK由来の引数などself以外の値だけ。
    @discardableResult
    private nonisolated func mainSync<T: Sendable>(function: String = #function, _ work: @MainActor (InputController) -> T) -> T {
        // InputControllerはIMKInputControllerを継承しSendableでないため、selfを退避してクロージャへ渡す。
        nonisolated(unsafe) let this = self
        if Thread.isMainThread {
            return MainActor.assumeIsolated { work(this) }
        } else {
            logger.warning("\(function, privacy: .public) がメインスレッド以外から呼び出されました。メインスレッドで同期実行します。")
            return DispatchQueue.main.sync {
                MainActor.assumeIsolated { work(this) }
            }
        }
    }

    // IMKInputControllerのイニシャライザはnonisolatedなので、オーバーライドもnonisolatedにする必要がある。
    nonisolated override init!(server: IMKServer!, delegate: Any!, client inputClient: Any!) {
        super.init(server: server, delegate: delegate, client: inputClient)
        nonisolated(unsafe) let inputClient = inputClient
        mainSync {
            $0.setUp(inputClient: inputClient)
        }
    }

    private func setUp(inputClient: Any!) {
        guard let textInput = inputClient as? any IMKTextInput else {
            return
        }
        if let bundleIdentifier = textInput.bundleIdentifier() {
            targetApp = TargetApplication(bundleIdentifier: bundleIdentifier, localizedName: nil)
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier) {
                if let localizedName = app.localizedName {
                    targetApp = TargetApplication(bundleIdentifier: bundleIdentifier, localizedName: localizedName)
                    break
                }
            }
        } else {
            logger.log("Bundle Identifierをもたないアプリケーションから接続されました")
            targetApp = TargetApplication(bundleIdentifier: nil, localizedName: nil)
        }

        stateMachine.inputMethodEvent.sink { [weak self] event in
            if let self {
                switch event {
                case .fixedText(let text):
                    if stateMachine.state.inputMode != .direct && textInput.bundleIdentifier() == "com.jetbrains.intellij" {
                        // AquaSKKと同様に、非確定文字列に確定予定文字列を先に表示する
                        textInput.setMarkedText(
                            text,
                            selectionRange: NSRange(location: text.count, length: 0),
                            replacementRange: Self.notFoundRange)
                    }
                    textInput.insertText(text, replacementRange: Self.notFoundRange)
                case .markedText(let markedText):
                    let showMarker: Bool
                    if showMarkerWhenEmpty && !Global.showMarkedTextMarker {
                        showMarker = markedText.elements.compactMap(\.text).allSatisfy(\.isEmpty)
                    } else {
                        showMarker = Global.showMarkedTextMarker
                    }
                    let attributedText = markedText.attributedString(showMarker)
                    let cursorRange: NSRange = markedText.cursorRange(showMarker) ?? Self.notFoundRange
                    // Thingsのメモ欄などで最初の一文字をShift押しながら入力すると "▽あ" が直接入力されてしまうことがあるのを回避するワークグラウンド
                    if showMarker, case .markerCompose = markedText.elements.first, markedText.elements.count == 2,
                       case let .plain(text) = markedText.elements[1], text.count == 1 {
                        textInput.setMarkedText(NSAttributedString(MarkedText([.markerCompose]).attributedString(showMarker)),
                                                selectionRange: cursorRange,
                                                replacementRange: Self.notFoundRange)
                    }
                    textInput.setMarkedText(NSAttributedString(attributedText), selectionRange: cursorRange, replacementRange: Self.notFoundRange)
                case .undoFixedText(let markedText, let replacementRange):
                    // 確定アンドゥ。すでにクライアントに送った確定文字列を未確定文字列で置き換える。
                    // 範囲を指定するのは最初の一回だけでよく、以降はその範囲が未確定文字列として扱われる。
                    // ChromiumのWebコンテンツはキー処理中に受けたsetMarkedTextのうち最後の1回しか反映しないので、
                    // 同じキー処理の中で範囲を指定しないsetMarkedTextを続けて呼んではいけない
                    let showMarker = Global.showMarkedTextMarker
                    textInput.setMarkedText(NSAttributedString(markedText.attributedString(showMarker)),
                                            selectionRange: markedText.cursorRange(showMarker) ?? Self.notFoundRange,
                                            replacementRange: replacementRange)
                case .modeChanged(let inputMode):
                    // KittyやAlacrittyなど、q/lによるモード切り替えでq/lが入力されたり、C-jで改行が入力されるのを回避するワークアラウンド
                    // AquaSKKの空文字列挿入を参考にしています。
                    // https://github.com/codefirst/aquaskk/blob/4.7.5/platform/mac/src/server/SKKInputController.mm#L405-L412
                    if self.stateMachine.state.specialState == nil && self.insertBlankString {
                        textInput.setMarkedText(String(format: "%c", 0x0c), selectionRange: Self.notFoundRange, replacementRange: Self.notFoundRange)
                        textInput.setMarkedText("", selectionRange: Self.notFoundRange, replacementRange: Self.notFoundRange)
                    }
                    if !self.directMode {
                        textInput.selectMode(inputMode.rawValue)
                        
                        let showInputModePanel = UserDefaults.app.bool(forKey: UserDefaultsKeys.showInputModePanel)
                        if showInputModePanel {
                            displayInputModePanel.send(inputMode)
                        }
                    }
                }
            }
        }.store(in: &cancellables)
        stateMachine.candidateEvent.sink { [weak self] candidates in
            guard let self else { return }
            let showAnnotation = UserDefaults.app.bool(forKey: UserDefaultsKeys.showAnnotation)
            Global.candidatesPanel.setShowAnnotationPopover(showAnnotation)
            if let candidates {
                // 下線のスタイルがthickのときに被らないように1ピクセル下に余白を設ける
                var cursorPosition = cursorPosition(for: textInput).offsetBy(dx: 0, dy: -1)
                cursorPosition.size.height += 1
                Global.candidatesPanel.setCursorPosition(cursorPosition)

                if let page = candidates.page {
                    let currentCandidates: CurrentCandidates = .panel(words: page.words,
                                                                      currentPage: page.current,
                                                                      totalPageCount: page.total)
                    Global.candidatesPanel.setCandidates(currentCandidates, selected: candidates.selected)
                    Global.candidatesPanel.show(windowLevel: windowLevel(for: textInput))
                } else {
                    if candidates.selected.annotations.isEmpty || !showAnnotation {
                        Global.candidatesPanel.orderOut(nil)
                    } else {
                        Global.candidatesPanel.show(windowLevel: windowLevel(for: textInput))
                    }
                    Global.candidatesPanel.setCandidates(.inline, selected: candidates.selected)
                }
            } else {
                // 変換→キャンセル→再変換しても注釈が表示されなくならないように状態を変えておく
                self.selectedWord.send(nil)
                Global.candidatesPanel.orderOut(nil)
            }
        }.store(in: &cancellables)
        Global.candidatesPanel.viewModel.$selected.compactMap { $0 }.sink { [weak self] selected in
            self?.stateMachine.didSelectCandidate(selected)
            // TODO: バックグラウンドで引いて表示のときだけフォアグラウンドで処理をさせたい
            // TODO: 一度引いた単語を二度引かないようにしたい
            self?.selectedWord.send(selected.word)
        }.store(in: &cancellables)
        Global.candidatesPanel.viewModel.$doubleSelected.compactMap { $0 }.sink { [weak self] doubleSelected in
            self?.stateMachine.didDoubleSelectCandidate(doubleSelected, textInput: textInput)
        }.store(in: &cancellables)
        selectedWord.removeDuplicates().compactMap({ $0 }).sink { [weak self] word in
            if UserDefaults.app.bool(forKey: UserDefaultsKeys.showAnnotation) {
                if let self, let systemAnnotation = SystemDict.lookup(word, for: Global.systemDict), !systemAnnotation.isEmpty {
                    Global.candidatesPanel.setSystemAnnotation(systemAnnotation, for: word)
                    Global.candidatesPanel.show(windowLevel: windowLevel(for: textInput))
                }
            }
        }.store(in: &cancellables)
        Global.directModeBundleIdentifiers.sink { [weak self] bundleIdentifiers in
            if let bundleIdentifier = self?.targetApp.bundleIdentifier {
                self?.directMode = bundleIdentifiers.contains(bundleIdentifier)
            }
        }.store(in: &cancellables)
        Global.insertBlankStringBundleIdentifiers.sink { [weak self] bundleIdentifiers in
            if let bundleIdentifier = self?.targetApp.bundleIdentifier {
                self?.insertBlankString = bundleIdentifiers.contains(bundleIdentifier)
            }
        }.store(in: &cancellables)
        Global.treatFirstCharacterAsMarkedTextBundleIdentifiers.sink { [weak self] bundleIdentifiers in
            if let self, let bundleIdentifier = self.targetApp.bundleIdentifier {
                let enabled = bundleIdentifiers.contains(bundleIdentifier)
                self.treatFirstCharacterAsMarkedText = enabled
                self.stateMachine.enableMarkedTextWorkaround = enabled
            }
        }.store(in: &cancellables)
        Global.showMarkerWhenEmptyBundleIdentifiers.sink { [weak self] bundleIdentifiers in
            if let bundleIdentifier = self?.targetApp.bundleIdentifier {
                self?.showMarkerWhenEmpty = bundleIdentifiers.contains(bundleIdentifier)
            }
        }.store(in: &cancellables)
        // 読みが更新・補完されたときの処理。
        // 補完候補の検索(MainActor外で実行する@concurrentな関数)と
        // 補完候補パネルへの反映はCompletionPresenterに委譲している。
        completionPresenter = CompletionPresenter(panel: Global.completionPanel)
        stateMachine.yomiEvent
            .sink { [weak self] event in
                guard let self else { return }
                self.completionPresenter.handle(
                    event,
                    state: self.stateMachine,
                    cursorPosition: { [weak self] in self?.cursorPosition(for: textInput) ?? .zero },
                    windowLevel: { [weak self] in self?.windowLevel(for: textInput) ?? .floating })
            }
            .store(in: &cancellables)
        // Safariでアドレスバーに移動するときなど、処理が固まることがあるので非同期で実行する
        // https://github.com/mtgto/macSKK/issues/336
        displayInputModePanel
            .merge(with: inputModeChangedOutside)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] inputMode in
                if let self {
                    Global.inputModePanel.show(at: cursorPosition(for: textInput).origin,
                                               mode: inputMode,
                                               privateMode: Global.privateMode.value,
                                               windowLevel: windowLevel(for: textInput))
                }
            }.store(in: &cancellables)

        stateMachine.inlineCandidateCount = UserDefaults.app.integer(forKey: UserDefaultsKeys.inlineCandidateCount)
        NotificationCenter.default.publisher(for: notificationNameInlineCandidateCount)
            .sink { [weak self] notification in
                if let inlineCandidateCount = notification.object as? Int, inlineCandidateCount >= 0 {
                    self?.stateMachine.inlineCandidateCount = inlineCandidateCount
                }
            }.store(in: &cancellables)
    }

    nonisolated override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        // event・sender(非Sendable)は同期的に使うだけなので退避して渡す。
        nonisolated(unsafe) let event = event
        nonisolated(unsafe) let sender = sender
        return mainSync { this in
            // 文字ビューアで入力した場合など、eventがnilの場合がありえる
            guard let event else {
                return false
            }
            return this.handle(event: event, textInput: sender as? any IMKTextInput)
        }
    }

    /// キーイベントを処理して、入力を横取りしたかどうかを返す。
    private func handle(event: NSEvent, textInput: (any IMKTextInput)?) -> Bool {
        let keyBind = Global.keyBinding.action(event: event, inputMode: stateMachine.state.inputMode, inputMethod: stateMachine.state.inputMethod)
        if directMode {
            if let keyBind, keyBind == .kana || keyBind == .eisu {
                // 英数・かなキーは握り潰さないとエディタによって空白が入ってしまう
                return true
            }
            return false
        }
        if keyBind == nil && event.charactersIgnoringModifiers == nil {
            return stateMachine.handleUnhandledEvent(event)
        }

        return stateMachine.handle(Action(keyBind: keyBind, event: event, textInput: textInput))
    }

    // NSMenuはSendableでないためmainSyncの戻り値として直接返せない。
    // メインスレッドで生成したメニューをnonisolated(unsafe)なローカルに受け渡して返す。
    nonisolated override func menu() -> NSMenu! {
        nonisolated(unsafe) var result: NSMenu?
        mainSync {
            result = $0.buildMenu()
        }
        return result
    }

    private func buildMenu() -> NSMenu {
        let preferenceMenu = NSMenu()
        preferenceMenu.addItem(
            withTitle: String(localized: "MenuItemPreference", comment: "Preferences…"),
            action: #selector(showSettings), keyEquivalent: "")
        if Global.dictionary.hasUnsavedChanges {
            preferenceMenu.addItem(
                withTitle: String(localized: "MenuItemSaveDict", comment: "Save User Dictionary"),
                action: #selector(saveDict), keyEquivalent: "")
        }
        if !Global.privateMode.value && !Global.dictionary.recentRegisteredCandidates.isEmpty {
            preferenceMenu.addItem(.separator())
            let recentRegisteredCandidatesHeaderItem = NSMenuItem(title: String(localized: "MenuItemUndoRecentRegisteredCandidate"),
                                                                   action: nil,
                                                                   keyEquivalent: "")
            recentRegisteredCandidatesHeaderItem.isEnabled = false
            preferenceMenu.addItem(recentRegisteredCandidatesHeaderItem)
            for (index, entry) in Global.dictionary.recentRegisteredCandidates.enumerated() {
                let item = NSMenuItem(title: entry.menuTitle,
                                      action: #selector(deleteRecentRegisteredCandidate),
                                      keyEquivalent: "")
                item.tag = index
                preferenceMenu.addItem(item)
            }
            preferenceMenu.addItem(.separator())
        }
        let privateModeItem = NSMenuItem(title: String(localized: "MenuItemPrivateMode", comment: "Private mode"),
                                         action: #selector(togglePrivateMode),
                                         keyEquivalent: "")
        privateModeItem.state = Global.privateMode.value ? .on : .off
        preferenceMenu.addItem(privateModeItem)
        if targetApp.bundleIdentifier != nil {
            let directModeItem = NSMenuItem(title: String(format: String(localized: "MenuItemDirectInput", comment: "\"%@\"では直接入力"), targetApp.localizedName ?? "?"),
                                            action: #selector(toggleDirectMode),
                                            keyEquivalent: "")
            directModeItem.state = directMode ? .on : .off
            preferenceMenu.addItem(directModeItem)
            // NOTE: IMKInputControllerのmenuではsubmenuを指定してもOSに無視されるみたい
            let insertBlankStringMenuItem = NSMenuItem(title: String(localized: "MenuItemInsertBlankString", comment: "空文字挿入 (互換性)"), action: #selector(toggleInsertBlankString), keyEquivalent: "")
            insertBlankStringMenuItem.state = insertBlankString ? .on : .off
            preferenceMenu.addItem(insertBlankStringMenuItem)
            let treatFirstCharacterAsMarkedTextMenuItem = NSMenuItem(title: String(localized: "MenuItemTreadFirstCharacterAsMarkedText"), action: #selector(toggleTreatFirstCharacterAsMarkedText), keyEquivalent: "")
            treatFirstCharacterAsMarkedTextMenuItem.state = treatFirstCharacterAsMarkedText ? .on : .off
            preferenceMenu.addItem(treatFirstCharacterAsMarkedTextMenuItem)
            let showMarkerWhenEmptyMenuItem = NSMenuItem(title: String(localized: "MenuItemShowMarkerWhenEmpty"), action: #selector(toggleShowMarkerWhenEmpty), keyEquivalent: "")
            showMarkerWhenEmptyMenuItem.state = showMarkerWhenEmpty ? .on : .off
            preferenceMenu.addItem(showMarkerWhenEmptyMenuItem)
        }
        let skkservMenuItem = NSMenuItem(
            title: String(localized: "MenuItemSKKServ", comment: "SKKServ"),
            action: #selector(toggleSKKServ),
            keyEquivalent: "")
        skkservMenuItem.state = Global.skkservDict != nil ? .on : .off
        preferenceMenu.addItem(skkservMenuItem)
        #if DEBUG
        // デバッグ用
        preferenceMenu.addItem(
            withTitle: "Show Panel",
            action: #selector(showPanel), keyEquivalent: "")
        #endif
        return preferenceMenu
    }

    // MARK: - IMKStateSetting
    nonisolated override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
    }

    nonisolated override func deactivateServer(_ sender: Any!) {
        // 他の入力に切り替わるときには入力候補や補完候補は消す + 現在表示中の候補を確定させる
        nonisolated(unsafe) let sender = sender
        mainSync { _ in
            Global.candidatesPanel.orderOut(sender)
            Global.completionPanel.orderOut(sender)
        }
        super.deactivateServer(sender)
    }

    /// クライアントが入力中状態を即座に確定してほしいときに呼ばれる
    nonisolated override func commitComposition(_ sender: Any!) {
        // 現在未確定の入力を強制的に確定させて状態を入力前の状態にする
        mainSync {
            $0.stateMachine.commitComposition()
        }
    }

    nonisolated override func setValue(_ value: Any!, forTag tag: Int, client sender: Any!) {
        nonisolated(unsafe) let value = value
        nonisolated(unsafe) let sender = sender
        mainSync {
            $0.handleSetValue(value, client: sender)
        }
    }

    private func handleSetValue(_ value: Any!, client sender: Any!) {
        guard let value = value as? String else { return }
        guard let inputMode = InputMode(rawValue: value) else { return }
        logger.debug("入力モードが変更されました \(inputMode.rawValue)")
        stateMachine.setMode(inputMode)
        guard let textInput = sender as? any IMKTextInput else {
            logger.warning("setValueの引数clientがIMKTextInputではありません")
            return
        }
        
        let showInputModePanel = UserDefaults.app.bool(forKey: UserDefaultsKeys.showInputModePanel)
        if showInputModePanel && !directMode {
            // Safariでアドレスバーに移動するときなど、処理が固まることがあるので非同期で実行する
            // ただしIMKTextInputへのアクセスはsetValue内で同期で行う必要がある
            displayInputModePanel.send(inputMode)
        }
        // キー配列を設定する
        setCustomInputSource(textInput: textInput)
    }

    @objc func showSettings() {
        if #available(macOS 14, *) {
            NotificationCenter.default.post(name: notificationNameOpenSettings, object: nil)
        } else {
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    @objc func saveDict() {
        Global.dictionary.save()
    }

    @objc func deleteRecentRegisteredCandidate(_ sender: Any?) {
        // IMKInputControllerでNSMenuItemにアクセスするにはkIMKCommandMenuItemNameを使う必要がある
        if let sender = sender as? [String: Any],
           let menuItem = sender[kIMKCommandMenuItemName] as? NSMenuItem {
            let index = menuItem.tag
            guard index < Global.dictionary.recentRegisteredCandidates.count else {
                logger.error("直近登録エントリの削除メニューが選択されましたが、削除対象のindex \(index) が範囲外です")
                return
            }

            let entry = Global.dictionary.recentRegisteredCandidates[index]
            if !Global.dictionary.delete(yomi: entry.yomi, word: entry.word) {
                logger.error("直近登録エントリ \(entry.yomi, privacy: .public) \(entry.word.word, privacy: .public) を削除できませんでした")
            }
        }
    }

    @objc func togglePrivateMode() {
        Global.privateMode.send(!Global.privateMode.value)
    }

    /// 現在最前面にあるアプリからの入力をハンドルしないかどうかを切り替える
    @objc func toggleDirectMode() {
        if let bundleIdentifier = targetApp.bundleIdentifier {
            NotificationCenter.default.post(name: notificationNameToggleDirectMode, object: bundleIdentifier)
        }
    }

    /// 現在最前面にあるアプリで、ワークアラウンドの空文字挿入の有効無効を切り換える
    @objc func toggleInsertBlankString() {
        if let bundleIdentifier = targetApp.bundleIdentifier {
            NotificationCenter.default.post(name: notificationNameToggleInsertBlankString, object: bundleIdentifier)
        }
    }

    /// 現在最前面にあるアプリで、ワークアラウンドの1文字目を常に未確定扱いするかの有効無効を切り替える
    @objc func toggleTreatFirstCharacterAsMarkedText() {
        if let bundleIdentifier = targetApp.bundleIdentifier {
            NotificationCenter.default.post(name: notificationNameToggleTreatFirstCharacterAsMarkedText, object: bundleIdentifier)
        }
    }

    /// 現在最前面にあるアプリで、ワークアラウンドの空のときには▽▼を表示するかの有効無効を切り替える
    @objc func toggleShowMarkerWhenEmpty() {
        if let bundleIdentifier = targetApp.bundleIdentifier {
            NotificationCenter.default.post(name: notificationNameToggleShowMarkerWhenEmpty, object: bundleIdentifier)
        }
    }

    /// SKKServの有効無効を切り替える
    @objc func toggleSKKServ() {
        NotificationCenter.default.post(name: notificationNameToggleSKKServ, object: nil)
    }

    #if DEBUG
    @objc func showPanel() {
        let point = NSPoint(x: 100, y: 500)
        Global.inputModePanel.show(at: point, mode: .hiragana, privateMode: Global.privateMode.value, windowLevel: .floating)
    }
    #endif

    // MARK: -
    private func isPrintable(_ text: String) -> Bool {
        let printable = [CharacterSet.alphanumerics, CharacterSet.symbols, CharacterSet.punctuationCharacters]
            .reduce(CharacterSet()) { $0.union($1) }
        return !text.unicodeScalars.contains { !printable.contains($0) }
    }

    // キー配列を設定する
    private func setCustomInputSource(textInput: any IMKTextInput) {
        if let inputSourceID = UserDefaults.app.string(forKey: UserDefaultsKeys.selectedInputSource) {
            logger.info("InputSourceIDを \(inputSourceID, privacy: .public) に設定します")
            textInput.overrideKeyboard(withKeyboardNamed: inputSourceID)
        } else {
            logger.info("InputSourceIDは選択されていません")
        }
    }

    /// 現在のカーソル位置。正常に取得できない場合はNSRect.zeroになっている。
    private func cursorPosition(for textInput: any IMKTextInput) -> NSRect {
        // 左下座標基準でwidth=1, height=(通常だとフォントサイズ)のNSRect
        // TODO: 単語登録中など、現在のカーソル位置が0ではないときはそれに合わせて座標を取得したい
        // forCharacterIndexを0以外で取得しようとすると取得できないことがあるためひとまず断念
        var cursorPosition: NSRect = .zero
        _ = textInput.attributes(forCharacterIndex: 0, lineHeightRectangle: &cursorPosition)
        return cursorPosition
    }

    /// 変換候補パネルや補完候補などを表示するべきウィンドウレベル。
    private func windowLevel(for textInput: any IMKTextInput) -> NSWindow.Level {
        NSWindow.Level(rawValue: Int(textInput.windowLevel() + 1))
    }
}
