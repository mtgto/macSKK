// SPDX-FileCopyrightText: 2023 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

import Cocoa
import SwiftUI

class SettingsWindow: NSWindow {
    init(settingsViewModel: SettingsViewModel) {
        let rootView = SettingsView(settingsViewModel: settingsViewModel)
        let viewController = NSHostingController(rootView: rootView)
        super.init(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView, .unifiedTitleAndToolbar], backing: .buffered, defer: true)
        // 解放は持ち主が参照を外して行う。trueのままだと閉じたときにAppKitも解放して二重解放になる
        isReleasedWhenClosed = false
        contentViewController = viewController
        // NSHostingControllerは表示後に非同期で大きさを決めるので、先に大きさを決めてから中央に置く
        setContentSize(viewController.view.fittingSize)
        isExcludedFromWindowsMenu = true
        center()
    }
}

/// 設定ウィンドウは開くときに作り、閉じたら破棄する。
/// SwiftUIの設定画面は数十MBのメモリを使うので、表示していない間は持たないようにする。
@MainActor
final class SettingsWindowOpener: NSObject, NSWindowDelegate {
    private let settingsViewModel: SettingsViewModel
    private(set) var window: SettingsWindow?

    init(settingsViewModel: SettingsViewModel) {
        self.settingsViewModel = settingsViewModel
    }

    func open() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let window = SettingsWindow(settingsViewModel: settingsViewModel)
        window.delegate = self
        self.window = window
        window.makeKeyAndOrderFront(nil)
        // SwiftUIがウィンドウの大きさを決めたあとでないと位置が正しく復元されないので、表示してから設定する
        window.setFrameAutosaveName("Settings")
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }
}
