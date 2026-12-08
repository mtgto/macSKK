// SPDX-FileCopyrightText: 2023 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// 実ファイルをもたないSKK辞書
struct MemoryDict: SearchableDict, DictProtocol, Sendable {
    /**
     * 辞書のエントリ一覧。キーは読み、値は変換候補 (優先度の高い順)
     */
    private(set) var entries: [String: [Word]]
    /**
     * 読み込みに失敗した行数。コメント行、空行は除いた行数。
     */
    private(set) var failedEntryCount: Int
    /**
     * 重複を含まない送りなしの読みの配列。最近変換したものが後に登場する。
     *
     * シリアライズするときはddskkに合わせて最近変換したものが前に登場するようにする。
     * ユーザー辞書だと更新されるのでNSOrderedSetにしたほうが先頭への追加が早いかも?
     */
    private(set) var okuriNashiYomis: [String] = []
    /// 送りありの読みの配列。最近変換したものが後に登場する。
    private(set) var okuriAriYomis: [String] = []
    /// この辞書から返した変換候補をユーザー辞書に保存するかどうか
    let saveToUserDict: Bool

    init(dictId: FileDict.ID, source: String, saveToUserDict: Bool = true) {
        self.saveToUserDict = saveToUserDict
        var dict: [String: [Word]] = [:]
        var okuriNashiYomis: [String] = []
        var okuriAriYomis: [String] = []
        var lineNumber = 0
        var failedEntryCount = 0

        source.enumerateLines { line, stop in
            lineNumber += 1
            if line.isEmpty || line.hasPrefix(";") {
                return
            }
            if let entry = Entry(line: line, dictId: dictId) {
                // 空文字列への変換候補をもつ場合、entry.candidatesは空になっているのでスキップする
                if !entry.candidates.isEmpty {
                    // すでに同じ読みの行があるときは1つにまとめる
                    if let candidates = dict[entry.yomi] {
                        dict[entry.yomi] = Self.appendingUniqueWords(candidates, entry.candidates)
                    } else {
                        dict[entry.yomi] = Self.appendingUniqueWords([], entry.candidates)
                        if entry.yomi.isOkuriAri {
                            okuriAriYomis.append(entry.yomi)
                        } else {
                            okuriNashiYomis.append(entry.yomi)
                        }
                    }
                }
            } else {
                failedEntryCount += 1
                logger.warning("辞書 \(dictId, privacy: .public) の読み込みで \(lineNumber)行目を正常に読み込めなかったためこの行をスキップします")
            }
        }
        entries = dict
        self.failedEntryCount = failedEntryCount
        self.okuriNashiYomis = okuriNashiYomis.reversed()
        self.okuriAriYomis = okuriAriYomis.reversed()
    }

    init(entries: [String: [Word]], saveToUserDict: Bool = true) {
        self.entries = entries
        self.saveToUserDict = saveToUserDict
        failedEntryCount = 0
        for yomi in entries.keys {
            if yomi.isOkuriAri {
                okuriAriYomis.append(yomi)
            } else {
                okuriNashiYomis.append(yomi)
            }
        }
    }

    init(okuriAriEntries: [String: [Word]], okuriNashiEntries: [String: [Word]], saveToUserDict: Bool = true) {
        self.entries = okuriAriEntries.merging(okuriNashiEntries) { current, _  in current }
        failedEntryCount = 0
        okuriAriYomis = Array(okuriAriEntries.keys)
        okuriNashiYomis = Array(okuriNashiEntries.keys)
        self.saveToUserDict = saveToUserDict
    }

    init(entries: [String: [Word]], failedEntryCount: Int, okuriNashiYomis: [String], okuriAriYomis: [String], saveToUserDict: Bool) {
        self.entries = entries
        self.failedEntryCount = failedEntryCount
        self.okuriNashiYomis = okuriNashiYomis
        self.okuriAriYomis = okuriAriYomis
        self.saveToUserDict = saveToUserDict
    }

    /// wordsの末尾にnewWordsのうちまだ含まれていない変換候補を追加する。
    ///
    /// 変換結果・送り仮名ブロック・注釈の本文がすべて同じなら同じ変換候補とみなす。
    /// "/テスト;注釈1/テスト;注釈2/" のように注釈だけが違う変換候補は両方残し、変換候補を引くときに注釈がまとめられる。
    /// 注釈のない変換候補は、変換結果と送り仮名ブロックが同じ変換候補があれば追加しない。
    /// 逆に注釈のある変換候補は、同じ変換結果で注釈のないものがあればその位置に注釈をつける。
    private static func appendingUniqueWords(_ words: [Word], _ newWords: [Word]) -> [Word] {
        var result = words
        for word in newWords {
            let sameWordIndices = result.indices.filter { result[$0].word == word.word && result[$0].okuri == word.okuri }
            if sameWordIndices.isEmpty {
                result.append(word)
                continue
            }
            guard let annotation = word.annotation else { continue }
            if sameWordIndices.contains(where: { result[$0].annotation?.text == annotation.text }) {
                continue
            }
            if let index = sameWordIndices.first(where: { result[$0].annotation == nil }) {
                result[index] = word
            } else {
                result.append(word)
            }
        }
        return result
    }

    var entryCount: Int { return entries.count }

    nonisolated func with(saveToUserDict: Bool) -> MemoryDict {
        MemoryDict(
            entries: entries,
            failedEntryCount: failedEntryCount,
            okuriNashiYomis: okuriNashiYomis,
            okuriAriYomis: okuriAriYomis,
            saveToUserDict: saveToUserDict
        )
    }

    /// SKK辞書形式に変換する。
    @MainActor func serialize() -> String {
        var result: [String] = FileDict.headers + [FileDict.okuriAriHeader]
        for yomi in okuriAriYomis.reversed() {
            if let words = entries[yomi] {
                result.append(Entry(yomi: yomi, candidates: words).serialize())
            }
        }
        result.append(FileDict.okuriNashiHeader)
        for yomi in okuriNashiYomis.reversed() {
            if let words = entries[yomi] {
                result.append(Entry(yomi: yomi, candidates: words).serialize())
            }
        }
        result.append("")
        return result.joined(separator: "\n")
    }

    // MARK: SearchableDict
    nonisolated func words(of yomi: String) -> [Word]? {
        entries[yomi]
    }

    // MARK: DictProtocol
    nonisolated func reverseRefer(_ word: String) -> String? {
        // 全探索
        for (yomi, candidates) in entries {
            if candidates.contains(where: { $0.word == word }) {
                return yomi
            }
        }
        return nil
    }

    /// 辞書にエントリを追加する。
    ///
    /// すでに同じ読みが登録されている場合、
    /// ユーザー辞書で最近変換したものが次回も変換候補になるように値の配列の先頭に追加する。
    /// 送り仮名ブロックが設定された変換候補は設定されてない同じ変換結果のものと共存する。
    ///
    /// 同じ変換結果の変換候補は、注釈が違うものも含めてすべて先頭に移す。
    /// 注釈の扱いは読み込み時と同じく ``appendingUniqueWords(_:_:)`` の規則に従う。
    /// - 注釈が違う変換候補は置き換えずに両方残す (ddskkと同じ)
    /// - 注釈なしで追加したときは、すでにある注釈を残す
    ///
    /// - Parameters:
    ///   - yomi: SKK辞書の見出し。複数のひらがな、もしくは複数のひらがな + ローマ字からなる文字列
    ///   - word: SKK辞書の変換候補。
    @MainActor mutating func add(yomi: String, word: Word) {
        // 空の見出しはSKK辞書エントリとして不正 (引くことができず、シリアライズすると
        // " /候補/" のような壊れた行になり、次回読み込みで失敗する)。呼び出し側で
        // 防いでいるが、念のためここでも登録を拒否する。
        guard !yomi.isEmpty else { return }
        if var words = entries[yomi] {
            let isSameWord: (Word) -> Bool = { $0.word == word.word && $0.okuri == word.okuri }
            let sameWords = words.filter(isSameWord)
            words.removeAll(where: isSameWord)
            entries[yomi] = Self.appendingUniqueWords([word], sameWords) + words
            if yomi.isOkuriAri {
                if let index = okuriAriYomis.firstIndex(of: yomi) {
                    okuriAriYomis.remove(at: index)
                }
            } else {
                if let index = okuriNashiYomis.firstIndex(of: yomi) {
                    okuriNashiYomis.remove(at: index)
                }
            }
        } else {
            entries[yomi] = [word]
        }
        if yomi.isOkuriAri {
            okuriAriYomis.append(yomi)
        } else {
            okuriNashiYomis.append(yomi)
        }
    }

    /**
     * 辞書に最も古く変換したものとしてエントリを追加する。既にある変換候補は動かさない。
     *
     * 同じ読みがあれば変換候補の末尾に追加し、なければ読みを最も古く変換したものとして追加する。
     * 他の端末で「すべて同期」したときに受け取る、変換した日時がわからない変換候補を反映するのに使う。
     *
     * - Parameters:
     *   - yomi: SKK辞書の見出し。複数のひらがな、もしくは複数のひらがな + ローマ字からなる文字列
     *   - word: SKK辞書の変換候補。
     */
    @MainActor mutating func addAsOldest(yomi: String, word: Word) {
        guard !yomi.isEmpty else { return }
        if let words = entries[yomi] {
            guard !words.contains(where: { $0.word == word.word && $0.okuri == word.okuri }) else { return }
            entries[yomi] = words + [word]
        } else {
            entries[yomi] = [word]
            if yomi.isOkuriAri {
                okuriAriYomis.insert(yomi, at: 0)
            } else {
                okuriNashiYomis.insert(yomi, at: 0)
            }
        }
    }

    /**
     * 辞書からエントリを削除する。
     *
     * 送り仮名ブロックつきの同じ変換候補がある場合も、okuri が一致する候補だけを削除する。
     *
     * - Parameters:
     *   - yomi: SKK辞書の見出し。複数のひらがな、もしくは複数のひらがな + ローマ字からなる文字列
     *   - word: SKK辞書の変換候補。
     * - Returns: エントリを削除できたかどうか
     */
    @MainActor mutating func delete(yomi: String, word: Word) -> Bool {
        if let words = entries[yomi] {
            let filtered = words.filter { $0.word != word.word || $0.okuri != word.okuri }
            if words.count != filtered.count {
                if filtered.isEmpty {
                    entries.removeValue(forKey: yomi)
                    if yomi.isOkuriAri {
                        if let index = okuriAriYomis.firstIndex(of: yomi) {
                            okuriAriYomis.remove(at: index)
                        }
                    } else {
                        if let index = okuriNashiYomis.firstIndex(of: yomi) {
                            okuriNashiYomis.remove(at: index)
                        }
                    }
                } else {
                    entries[yomi] = filtered
                }
                return true
            }
        }
        return false
    }

    /**
     * 現在入力中のprefixに続く入力候補を返す。見つからなければ空配列を返す。
     *
     * 以下のように補完候補を探します。
     * ※将来この仕様は変更する可能性が大いにあります。
     *
     * - prefixが空文字列なら空配列を返す
     * - ユーザー辞書の送りなしの読みのうち、最近変換したものから選択する。
     * - prefixと読みが完全に一致する場合は補完候補とはしない
     * - 数値変換用の読みは補完候補としない
     */
    nonisolated func findCompletions(prefix: String) -> [String] {
        if prefix.isEmpty {
            return []
        }
        var results: [String] = []
        for yomi in okuriNashiYomis.reversed() {
            if yomi.count > prefix.count && yomi.hasPrefix(prefix) && !yomi.contains("#") {
                results.append(yomi)
            }
        }
        return results
    }
}
