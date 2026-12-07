// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

@testable import macSKK

@MainActor
final class SettingsWindowOpenerTests: XCTestCase {
    override func tearDown() async throws {
        NSWindow.removeFrame(usingName: SettingsWindowOpener.frameAutosaveName)
    }

    func testWindowAndContentAreReleasedAfterClose() throws {
        let opener = SettingsWindowOpener(settingsViewModel: try SettingsViewModel())
        weak var closedWindow: NSWindow?
        weak var closedContent: NSViewController?
        autoreleasepool {
            opener.open()
            closedWindow = opener.window
            closedContent = opener.window?.contentViewController
            opener.window?.performClose(nil)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        XCTAssertNil(closedWindow)
        XCTAssertNil(closedContent)

        opener.open()
        XCTAssertNotNil(opener.window?.contentViewController)
        opener.window?.close()
    }

    func testOpenTwiceReusesWindow() throws {
        let opener = SettingsWindowOpener(settingsViewModel: try SettingsViewModel())
        opener.open()
        let window = opener.window
        opener.open()
        XCTAssertTrue(opener.window === window)
        opener.window?.close()
    }

    func testWindowIsCenteredHorizontally() throws {
        let window = SettingsWindow(settingsViewModel: try SettingsViewModel())
        window.makeKeyAndOrderFront(nil)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        let screenFrame = try XCTUnwrap(window.screen?.visibleFrame)
        XCTAssertEqual(window.frame.midX, screenFrame.midX, accuracy: 1)
        window.close()
    }

    func testWindowFrameIsRestoredAfterReopen() throws {
        let opener = SettingsWindowOpener(settingsViewModel: try SettingsViewModel())
        weak var closedWindow: NSWindow?
        var closedFrame = NSRect.zero
        autoreleasepool {
            opener.open()
            opener.window?.setFrameOrigin(NSPoint(x: 123, y: 700))
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
            closedFrame = opener.window!.frame
            closedWindow = opener.window
            opener.window?.performClose(nil)
        }
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        XCTAssertNil(closedWindow)

        opener.open()
        XCTAssertEqual(opener.window?.frame, closedFrame)
        opener.window?.close()
    }
}
