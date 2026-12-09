// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import zlib

@testable import macSKK

final class DataGzipTests: XCTestCase {
    /// "hello" を `gzip -n` で圧縮したもの
    let helloGzip = Data([
        0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03, 0xcb, 0x48,
        0xcd, 0xc9, 0xc9, 0x07, 0x00, 0x86, 0xa6, 0x10, 0x36, 0x05, 0x00, 0x00,
        0x00,
    ])

    func testGunzipped() throws {
        XCTAssertTrue(helloGzip.isGzipped)
        XCTAssertEqual(try helloGzip.gunzipped(), Data("hello".utf8))
    }

    func testGunzippedSlice() throws {
        // startIndexが0ではないData
        let slice = (Data([0x00, 0x00]) + helloGzip)[2...]
        XCTAssertNotEqual(slice.startIndex, 0)
        XCTAssertTrue(slice.isGzipped)
        XCTAssertEqual(try slice.gunzipped(), Data("hello".utf8))
    }

    func testGunzippedConcatenated() {
        // 連結されたgzipは未対応なのでエラーにする
        XCTAssertThrowsError(try (helloGzip + helloGzip).gunzipped()) { error in
            XCTAssertEqual(error as? GzipError, .invalidData)
        }
    }

    func testGunzippedWithoutMagicBytes() {
        let data = Data([0x00, 0x01, 0x02, 0x03])
        XCTAssertThrowsError(try data.gunzipped()) { error in
            XCTAssertEqual(error as? GzipError, .invalidData)
        }
    }

    func testGunzippedWithMagicBytesButInvalidData() {
        // 正当なgzipヘッダー (CM=0x08) + 不正なdeflateデータ (0xff) + フッター (ISIZE=4)
        // inflate が deflateストリームを解析するとZ_DATA_ERRORを返す
        let data = Data([
            0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03,  // gzipヘッダー
            0xff, 0xff,                                                  // 不正なdeflateデータ
            0x00, 0x00, 0x00, 0x00,                                      // CRC32
            0x04, 0x00, 0x00, 0x00,                                      // ISIZE = 4
        ])

        XCTAssertThrowsError(try data.gunzipped()) { error in
            XCTAssertEqual(error as? GzipError, .decompressFailed(Z_DATA_ERROR))
        }
    }

    func testGunzippedIfNeeded() throws {
        // "hello" を `gzip -n` で圧縮したもの
        let gzipped = Data([
            0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03, 0xcb, 0x48,
            0xcd, 0xc9, 0xc9, 0x07, 0x00, 0x86, 0xa6, 0x10, 0x36, 0x05, 0x00, 0x00,
            0x00,
        ])
        XCTAssertEqual(try gzipped.gunzippedIfNeeded(), Data("hello".utf8))
        let plain = Data("hello".utf8)
        XCTAssertEqual(try plain.gunzippedIfNeeded(), plain, "gzipでなければそのまま返す")
    }
}
