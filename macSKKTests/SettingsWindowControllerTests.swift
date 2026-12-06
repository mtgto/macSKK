// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

@testable import macSKK

@MainActor
final class SettingsWindowControllerTests: XCTestCase {
    func testWindowAndContentAreReleasedAfterClose() throws {
        let controller = SettingsWindowController(settingsViewModel: try SettingsViewModel())
        weak var closedWindow: NSWindow?
        weak var closedContent: NSViewController?
        autoreleasepool {
            controller.showWindow(nil)
            closedWindow = controller.window
            closedContent = controller.window?.contentViewController
            controller.window?.performClose(nil)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        XCTAssertNil(closedWindow)
        XCTAssertNil(closedContent)

        controller.showWindow(nil)
        XCTAssertNotNil(controller.window?.contentViewController)
        controller.window?.close()
    }

    func testWindowIsCenteredHorizontally() throws {
        let window = SettingsWindow(settingsViewModel: try SettingsViewModel())
        // NSWindowControllerを通さないので、閉じたときにAppKitが解放しないようにする
        window.isReleasedWhenClosed = false
        window.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        let screenFrame = try XCTUnwrap(window.screen?.visibleFrame)
        XCTAssertEqual(window.frame.midX, screenFrame.midX, accuracy: 1)
        window.close()
    }

    func testWindowFrameIsRestoredAfterReopen() throws {
        let controller = SettingsWindowController(settingsViewModel: try SettingsViewModel())
        weak var closedWindow: NSWindow?
        var closedFrame = NSRect.zero
        autoreleasepool {
            controller.showWindow(nil)
            controller.window?.setFrameOrigin(NSPoint(x: 123, y: 700))
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
            closedFrame = controller.window!.frame
            closedWindow = controller.window
            controller.window?.performClose(nil)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        XCTAssertNil(closedWindow)

        controller.showWindow(nil)
        XCTAssertEqual(controller.window?.frame, closedFrame)
        controller.window?.close()
    }
}
