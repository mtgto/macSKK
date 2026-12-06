// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/**
 * 読み込み専用の実ファイルをもたないSKK辞書。
 *
 * SKK-JISYO.Lのような大きな辞書を少ないメモリで持つために、
 * 読みと変換候補の文字列をUTF-8で1本のバイト列 ``bytes`` に詰め、それぞれの位置だけを `UInt32` の配列で持つ。
 * 読みや変換候補ごとに `String` を持つと、1つあたり16バイトの本体に加えて長い文字列はヒープ確保が必要になるため、
 * テキストそのものより入れ物のほうが大きくなる。
 * 文字列は検索で必要になったときにバイト列から作る。
 *
 * 読みは昇順に並べて二分探索する。送りなし・送りありの読みは同じテーブルに持つ。
 * 読みの比較は `Dictionary` のキーの同一性と揃えるため `String` の `<` (正規等価) を使う。
 * エントリの追加・削除はできない。
 */
struct ReadonlyMemoryDict: SearchableDict, DictProtocol, Sendable {
    /// 読みと変換候補のUTF-8を連結したもの。前半にすべての読み、後半にすべての変換候補を置く
    ///
    /// 変換候補は `変換候補 [0xFE 送り仮名] [0xFF 注釈]` の形で持つ。
    /// 0xFE, 0xFF はUTF-8に現れないバイトなので区切りに使える。
    /// 送り仮名・注釈がないときは区切りごと省き、空文字列のときは区切りだけを置く。
    private let bytes: [UInt8]
    /// `i` 番目の読みは `bytes[keyStarts[i]..<keyStarts[i+1]]`。`keyStarts.count == entryCount + 1`
    private let keyStarts: [UInt32]
    /// `i` 番目の読みの変換候補は `starts[i]..<starts[i+1]` 番目の変換候補。`starts.count == entryCount + 1`
    private let starts: [UInt32]
    /// `j` 番目の変換候補は `bytes[wordStarts[j]..<wordStarts[j+1]]`。`wordStarts.count == 変換候補の総数 + 1`
    private let wordStarts: [UInt32]
    /// 注釈に表示する辞書名。変換候補を返すときに ``Annotation/dictId`` にする
    private let dictName: String
    /**
     * 読み込みに失敗した行数。コメント行、空行は除いた行数。
     */
    let failedEntryCount: Int
    /// この辞書から返した変換候補をユーザー辞書に保存するかどうか
    let saveToUserDict: Bool

    /// - Parameter dictName: 注釈に表示する辞書名
    init(dictName: String, source: String, saveToUserDict: Bool = true) {
        // 読み込み中のピークメモリを抑えるためDictionaryを経由せず登場順に溜める
        var entries: [(yomi: String, words: [Word])] = []
        var lineNumber = 0
        var failedEntryCount = 0

        source.enumerateLines { line, stop in
            lineNumber += 1
            if line.isEmpty || line.hasPrefix(";") {
                return
            }
            if let entry = Entry(line: line, dictId: dictName) {
                // 空文字列への変換候補をもつ場合、entry.candidatesは空になっているのでスキップする
                if !entry.candidates.isEmpty {
                    entries.append((yomi: entry.yomi, words: entry.candidates))
                }
            } else {
                failedEntryCount += 1
                logger.warning("辞書 \(dictName, privacy: .public) の読み込みで \(lineNumber)行目を正常に読み込めなかったためこの行をスキップします")
            }
        }
        self.init(table: Self.makeTable(entries: entries), dictName: dictName, failedEntryCount: failedEntryCount, saveToUserDict: saveToUserDict)
    }

    /// - Parameter dictName: 注釈に表示する辞書名。`entries` の変換候補の注釈の ``Annotation/dictId`` は使わず、この辞書名に置き換える
    init(entries: [String: [Word]], dictName: String = "", saveToUserDict: Bool = true) {
        self.init(table: Self.makeTable(entries: entries.map { (yomi: $0.key, words: $0.value) }), dictName: dictName, failedEntryCount: 0, saveToUserDict: saveToUserDict)
    }

    /// JSON形式の辞書用。
    ///
    /// JSON辞書ではセクションと読みの形 (`String.isOkuriAri`) が一致しないことがあるが、
    /// 送りなし・送りありを同じテーブルに持つのでどちらのセクションの読みも引ける。
    /// 両セクションに同じ読みがある場合は送りありセクションの変換候補を採用し、送りなしセクションのものは捨てる。
    ///
    /// - Parameter dictName: 注釈に表示する辞書名。変換候補の注釈の ``Annotation/dictId`` は使わず、この辞書名に置き換える
    init(okuriAriEntries: [String: [Word]], okuriNashiEntries: [String: [Word]], dictName: String = "", saveToUserDict: Bool = true) {
        let entries = okuriAriEntries.map { (yomi: $0.key, words: $0.value) }
            + okuriNashiEntries.filter { okuriAriEntries[$0.key] == nil }.map { (yomi: $0.key, words: $0.value) }
        self.init(table: Self.makeTable(entries: entries), dictName: dictName, failedEntryCount: 0, saveToUserDict: saveToUserDict)
    }

    /// ``bytes``, ``keyStarts``, ``starts``, ``wordStarts`` の組。
    private typealias Table = (bytes: [UInt8], keyStarts: [UInt32], starts: [UInt32], wordStarts: [UInt32])

    private init(table: Table, dictName: String, failedEntryCount: Int, saveToUserDict: Bool) {
        self.bytes = table.bytes
        self.keyStarts = table.keyStarts
        self.starts = table.starts
        self.wordStarts = table.wordStarts
        self.dictName = dictName
        self.failedEntryCount = failedEntryCount
        self.saveToUserDict = saveToUserDict
    }

    private static let okuriSeparator: UInt8 = 0xFE
    private static let annotationSeparator: UInt8 = 0xFF

    /// 登場順のエントリからテーブルを組み立てる。
    ///
    /// 読みでソートし (ソート済みならそのまま)、同じ読みが複数あれば候補を登場順に連結する。
    private static func makeTable(entries: [(yomi: String, words: [Word])]) -> Table {
        var isSorted = true
        for i in entries.indices.dropFirst() where entries[i].yomi < entries[i - 1].yomi {
            isSorted = false
            break
        }
        let order: [Int]
        if isSorted {
            order = Array(entries.indices)
        } else {
            // 同じ読みの登場順を保つため元の添字をタイブレークにする
            order = entries.indices.sorted { lhs, rhs in
                let (l, r) = (entries[lhs].yomi, entries[rhs].yomi)
                return l < r || (!(r < l) && lhs < rhs)
            }
        }
        // 直前と同じ読み (正規等価) なら同じエントリとして候補を連結する。先頭は必ず新しい読み
        let isNewKey = order.indices.map { position in
            position == 0 || entries[order[position - 1]].yomi < entries[order[position]].yomi
        }

        // 倍々で伸ばすと必要量の最大2倍近く確保されるので、先に大きさを数えてぴったり確保する
        var byteCount = 0
        var keyCount = 0
        var wordCount = 0
        for (position, index) in order.enumerated() {
            if isNewKey[position] {
                byteCount += entries[index].yomi.utf8.count
                keyCount += 1
            }
            for word in entries[index].words {
                byteCount += word.word.utf8.count
                byteCount += word.okuri.map { $0.utf8.count + 1 } ?? 0
                byteCount += word.annotation.map { $0.text.utf8.count + 1 } ?? 0
            }
            wordCount += entries[index].words.count
        }
        precondition(byteCount <= UInt32.max, "辞書が大きすぎます")

        var bytes: [UInt8] = []
        bytes.reserveCapacity(byteCount)
        var keyStarts: [UInt32] = []
        keyStarts.reserveCapacity(keyCount + 1)
        var starts: [UInt32] = []
        starts.reserveCapacity(keyCount + 1)
        var wordStarts: [UInt32] = []
        wordStarts.reserveCapacity(wordCount + 1)
        // 読みの終わりを次の読みの始まりで表すため、読みをすべて詰めてから変換候補を詰める
        for (position, index) in order.enumerated() where isNewKey[position] {
            keyStarts.append(UInt32(bytes.count))
            bytes.append(contentsOf: entries[index].yomi.utf8)
        }
        keyStarts.append(UInt32(bytes.count))
        for (position, index) in order.enumerated() {
            if isNewKey[position] {
                starts.append(UInt32(wordStarts.count))
            }
            for word in entries[index].words {
                wordStarts.append(UInt32(bytes.count))
                bytes.append(contentsOf: word.word.utf8)
                if let okuri = word.okuri {
                    bytes.append(okuriSeparator)
                    bytes.append(contentsOf: okuri.utf8)
                }
                if let annotation = word.annotation {
                    bytes.append(annotationSeparator)
                    bytes.append(contentsOf: annotation.text.utf8)
                }
            }
        }
        starts.append(UInt32(wordStarts.count))
        wordStarts.append(UInt32(bytes.count))
        return (bytes: bytes, keyStarts: keyStarts, starts: starts, wordStarts: wordStarts)
    }

    nonisolated var entryCount: Int { keyStarts.count - 1 }

    nonisolated func with(saveToUserDict: Bool) -> ReadonlyMemoryDict {
        ReadonlyMemoryDict(table: (bytes: bytes, keyStarts: keyStarts, starts: starts, wordStarts: wordStarts),
                           dictName: dictName,
                           failedEntryCount: failedEntryCount,
                           saveToUserDict: saveToUserDict)
    }

    private nonisolated func string(_ range: Range<Int>) -> String {
        String(decoding: bytes[range], as: UTF8.self)
    }

    /// `index` 番目の読み
    private nonisolated func key(at index: Int) -> String {
        string(Int(keyStarts[index])..<Int(keyStarts[index + 1]))
    }

    /// 読みに対応する変換候補を二分探索で返す。見つからなければnilを返す。
    nonisolated func words(of yomi: String) -> [Word]? {
        var low = 0
        var high = entryCount
        while low < high {
            let mid = low + (high - low) / 2
            if key(at: mid) < yomi {
                low = mid + 1
            } else {
                high = mid
            }
        }
        guard low < entryCount, !(yomi < key(at: low)) else { return nil }
        return words(at: low)
    }

    /// `index` 番目の読みの変換候補
    private nonisolated func words(at index: Int) -> [Word] {
        (Int(starts[index])..<Int(starts[index + 1])).map(word(at:))
    }

    /// `index` 番目の変換候補
    private nonisolated func word(at index: Int) -> Word {
        let end = Int(wordStarts[index + 1])
        let start = Int(wordStarts[index])
        let wordEnd = bytes[start..<end].firstIndex { $0 >= Self.okuriSeparator } ?? end
        var okuri: String?
        var annotationStart: Int?
        if wordEnd < end {
            if bytes[wordEnd] == Self.okuriSeparator {
                let okuriEnd = bytes[(wordEnd + 1)..<end].firstIndex(of: Self.annotationSeparator) ?? end
                okuri = string((wordEnd + 1)..<okuriEnd)
                annotationStart = okuriEnd < end ? okuriEnd + 1 : nil
            } else {
                annotationStart = wordEnd + 1
            }
        }
        let annotation = annotationStart.map { Annotation(dictId: dictName, text: string($0..<end)) }
        return Word(string(start..<wordEnd), okuri: okuri, annotation: annotation)
    }

    // MARK: DictProtocol
    nonisolated func reverseRefer(_ word: String) -> String? {
        // NOTE: 全探索のうえ、読みごとに `words(at:)` で候補の `Array` を作るため、辞書全体では読みの数だけヒープ確保が発生する。
        for index in 0..<entryCount where words(at: index).contains(where: { $0.word == word }) {
            return key(at: index)
        }
        return nil
    }

    /// 読み込み専用のため追加できない。呼ばれた場合はなにもしない。
    @MainActor mutating func add(yomi: String, word: Word) {
        assertionFailure("読み込み専用の辞書にエントリを追加しようとしました")
    }

    /// 読み込み専用のため追加できない。呼ばれた場合はなにもしない。
    @MainActor mutating func addAsOldest(yomi: String, word: Word) {
        assertionFailure("読み込み専用の辞書にエントリを追加しようとしました")
    }

    /// 読み込み専用のため削除できない。呼ばれた場合はなにもせずfalseを返す。
    @MainActor mutating func delete(yomi: String, word: Word) -> Bool {
        assertionFailure("読み込み専用の辞書からエントリを削除しようとしました")
        return false
    }

    /**
     * 現在入力中のprefixに続く入力候補を返す。見つからなければ空配列を返す。
     *
     * - prefixが空文字列なら空配列を返す
     * - 送りなしの読みのうち、prefixから始まるものを辞書順に返す (二分探索)
     * - prefixと読みが完全に一致する場合は補完候補とはしない
     * - 数値変換用の読みは補完候補としない
     */
    nonisolated func findCompletions(prefix: String) -> [String] {
        if prefix.isEmpty {
            return []
        }
        // 二分探索で始点と終点を見つける
        var low = 0
        var high = entryCount
        while low < high {
            let mid = low + (high - low) / 2
            if key(at: mid) <= prefix {
                low = mid + 1
            } else {
                high = mid
            }
        }

        var upperBound = entryCount
        var lowerBound = low
        while lowerBound < upperBound {
            let mid = lowerBound + (upperBound - lowerBound) / 2
            if key(at: mid).hasPrefix(prefix) {
                lowerBound = mid + 1
            } else {
                upperBound = mid
            }
        }

        return (low..<upperBound).map(key(at:)).filter({ !$0.contains("#") && !$0.isOkuriAri })
    }
}

// MARK: - テスト用
extension ReadonlyMemoryDict {
    /// 辞書のエントリ一覧。キーは読み、値は変換候補 (優先度の高い順)
    ///
    /// 呼ぶたびに組み立てるので、検索には使わないこと。本番コードでは使わない。
    var entries: [String: [Word]] {
        var entries: [String: [Word]] = Dictionary(minimumCapacity: entryCount)
        for index in 0..<entryCount {
            entries[key(at: index)] = words(at: index)
        }
        return entries
    }

    /// 重複を含まない送りなしの読みの配列。辞書順。本番コードでは使わない。
    var okuriNashiYomis: [String] { (0..<entryCount).map(key(at:)).filter { !$0.isOkuriAri } }

    /// 重複を含まない送りありの読みの配列。辞書順。本番コードでは使わない。
    var okuriAriYomis: [String] { (0..<entryCount).map(key(at:)).filter { $0.isOkuriAri } }
}
