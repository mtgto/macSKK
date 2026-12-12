// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

@testable import macSKK

final class WordTests: XCTestCase {
    func testInit() {
        XCTAssertEqual(Word("多", okuri: "く").okuri, "く")
        XCTAssertNil(Word("多").okuri)
        XCTAssertNil(Word("多", okuri: "").okuri, "送り仮名が空文字列なら送り仮名なしとして扱う")
        XCTAssertEqual(Word("多", okuri: ""), Word("多"))
    }
}
