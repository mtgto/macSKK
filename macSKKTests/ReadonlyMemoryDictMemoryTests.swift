// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import XCTest

@testable import macSKK

// ReadonlyMemoryDict(読み込み専用辞書) のロード時のメモリ使用量を計測するテスト。
//
// 通常のテスト実行ではスキップされる。計測したいときだけ次のようにして実行すること。
//
// 実行方法:
//   1. 環境変数 `MACSKK_MEMORY_TEST=1` を設定する。
//      xcodebuild なら TEST_RUNNER_ プレフィックス付きで渡す:
//        TEST_RUNNER_MACSKK_MEMORY_TEST=1 xcodebuild test -scheme macSKK -destination 'platform=macOS' \
//          -only-testing:macSKKTests/ReadonlyMemoryDictMemoryTests/testLoadSKKJisyoL -resultBundlePath out.xcresult
//      結果は `xcrun xcresulttool export attachments --path out.xcresult --output-path <dir>` で取り出せる。
//      Xcodeなら Product > Scheme > Edit Scheme > Test > Arguments > Environment Variables に追加する。
//   2. 辞書ファイル SKK-JISYO.L (EUC-JIS-2004) を
//      `FileManager.default.temporaryDirectory/macSKKTests/SKK-JISYO.L` に置く。
//      サンドボックス下のテストでは通常
//      `~/Library/Containers/net.mtgto.inputmethod.macSKK/Data/tmp/macSKKTests/SKK-JISYO.L`
//   3. このテストクラスだけを単体で実行する。peakResidentBytes (ru_maxrss) はプロセス内の累積最大値なので、
//      他のテストと一緒に走らせると正しい値にならない。
//
// 結果の読み方:
//   - コンソールログの `MEMORY_METRIC key=value` 行
//   - テスト結果に添付される JSON (memory-metrics.json, XCTAttachment .keepAlways)
//   retainedBytes のみ上限をassertしており、他の指標は表示のみ。
//   - retainedBytes: 辞書を解放したときに減るヒープ。辞書そのものが持っているメモリ
//   - heapDeltaBytes: 読み込み前後のヒープの差。読み込み中の一時的な確保の影響で数MB揺れることがある
//   - referNanosPerCall, completionNanosPerCall: 検索1回あたりの時間

class ReadonlyMemoryDictMemoryTests: XCTestCase {
    /// 全mallocゾーンの使用中バイト数の合計
    private func heapInUse() -> Int {
        var total = 0
        var zones: UnsafeMutablePointer<vm_address_t>?
        var count: UInt32 = 0
        malloc_get_all_zones(mach_task_self_, nil, &zones, &count)
        guard let zones else { return 0 }
        for i in 0..<Int(count) {
            guard let zone = UnsafeMutablePointer<malloc_zone_t>(bitPattern: UInt(zones[i])),
                let introspect = zone.pointee.introspect
            else { continue }
            var stats = malloc_statistics_t()
            introspect.pointee.statistics(zone, &stats)
            total += Int(stats.size_in_use)
        }
        return total
    }

    /// ru_maxrss (macOSではバイト単位)
    private func peakResidentSize() -> Int {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return usage.ru_maxrss
    }

    /// retainedBytes の上限。
    ///
    /// 実測は約7.8MBだが、mallocが解放済みの大きなブロックを使い回すと文字列のバイト列の確保が約9MBになり、
    /// 約11.4MBになることがある。その約1.3倍にしている。
    private static let retainedBytesUpperBound = 15_000_000

    func testLoadSKKJisyoL() throws {
        guard ProcessInfo.processInfo.environment["MACSKK_MEMORY_TEST"] == "1" else {
            throw XCTSkip("環境変数 MACSKK_MEMORY_TEST=1 を指定したときだけ実行します (xcodebuild なら TEST_RUNNER_MACSKK_MEMORY_TEST=1)。詳細はこのファイルの冒頭コメントを参照")
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("macSKKTests/SKK-JISYO.L")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("\(url.path) に SKK-JISYO.L を置いてください")
        }
        let source = try Data(contentsOf: url).eucJis2004String()
        let before = heapInUse()
        let clock = ContinuousClock()
        var dict: ReadonlyMemoryDict?
        let elapsed = clock.measure {
            dict = ReadonlyMemoryDict(dictName: "SKK-JISYO.L", source: source)
        }
        let heapDeltaBytes = heapInUse() - before
        withExtendedLifetime(source) {}
        let entryCount = try XCTUnwrap(dict).entryCount
        let loadMillis = elapsed.components.seconds * 1000 + elapsed.components.attoseconds / 1_000_000_000_000_000
        let (referNanos, completionNanos) = measureSearch(try XCTUnwrap(dict))
        // 辞書の配列を共有する変数が残っていると解放されないので、dictだけが持っている状態で測る
        let withDict = heapInUse()
        dict = nil
        let retainedBytes = withDict - heapInUse()
        let metrics: [String: Int64] = [
            "retainedBytes": Int64(retainedBytes),
            "heapDeltaBytes": Int64(heapDeltaBytes),
            "entryCount": Int64(entryCount),
            "loadMillis": Int64(loadMillis),
            "peakResidentBytes": Int64(peakResidentSize()),
            "referNanosPerCall": referNanos,
            "completionNanosPerCall": completionNanos,
        ]
        for key in metrics.keys.sorted() {
            print("MEMORY_METRIC \(key)=\(metrics[key]!)")
        }
        let attachment = XCTAttachment(data: try JSONSerialization.data(withJSONObject: metrics, options: [.sortedKeys, .prettyPrinted]),
                                       uniformTypeIdentifier: "public.json")
        attachment.name = "memory-metrics.json"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertLessThan(retainedBytes, Self.retainedBytesUpperBound)
    }

    /// 全読みを1回ずつ引いたときと、送りなしの読みの先頭1文字で補完したときの1回あたりの時間 (ナノ秒)
    private func measureSearch(_ dict: ReadonlyMemoryDict) -> (refer: Int64, completion: Int64) {
        let yomis = dict.okuriNashiYomis + dict.okuriAriYomis
        let prefixes = Set(dict.okuriNashiYomis.map { String($0.prefix(1)) }).sorted()
        let clock = ContinuousClock()
        var found = 0
        let referElapsed = clock.measure {
            for yomi in yomis where dict.words(of: yomi) != nil {
                found += 1
            }
        }
        XCTAssertEqual(found, yomis.count)
        let completionElapsed = clock.measure {
            for prefix in prefixes {
                _ = dict.findCompletions(prefix: prefix)
            }
        }
        func nanosPerCall(_ duration: Duration, _ count: Int) -> Int64 {
            (duration.components.seconds * 1_000_000_000 + duration.components.attoseconds / 1_000_000_000) / Int64(max(count, 1))
        }
        return (nanosPerCall(referElapsed, yomis.count), nanosPerCall(completionElapsed, prefixes.count))
    }
}
