// SPDX-FileCopyrightText: 2023 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

import Cocoa
import SwiftUI

class SettingsWindow: NSWindow {
    init(settingsViewModel: SettingsViewModel) {
        let rootView = SettingsView(settingsViewModel: settingsViewModel)
        let viewController = NSHostingController(rootView: rootView)
        super.init(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView, .unifiedTitleAndToolbar], backing: .buffered, defer: true)
        contentViewController = viewController
        // NSHostingControllerは表示後に非同期で大きさを決めるので、先に大きさを決めてから中央に置く
        setContentSize(viewController.view.fittingSize)
        isExcludedFromWindowsMenu = true
        center()
    }
}

/// 設定ウィンドウは表示するときに作り、閉じたら破棄する。
/// SwiftUIの設定画面は数十MBのメモリを使うので、表示していない間は持たないようにする。
class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let settingsViewModel: SettingsViewModel

    init(settingsViewModel: SettingsViewModel) {
        self.settingsViewModel = settingsViewModel
        super.init(window: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func showWindow(_ sender: Any?) {
        guard window == nil else {
            super.showWindow(sender)
            return
        }
        let window = SettingsWindow(settingsViewModel: settingsViewModel)
        window.delegate = self
        self.window = window
        super.showWindow(sender)
        // SwiftUIがウィンドウの大きさを決めたあとでないと位置が正しく復元されないので、表示してから設定する
        window.setFrameAutosaveName("Settings")
    }

    func windowWillClose(_ notification: Notification) {
        // NSWindowControllerはcontentViewControllerをウィンドウとは別に保持するので両方外す
        contentViewController = nil
        window = nil
    }
}
