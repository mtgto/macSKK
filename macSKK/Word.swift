// SPDX-FileCopyrightText: 2023 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// 見出し語の注釈
struct Annotation: Equatable {
    static let userDictId: FileDict.ID = String(localized: "User Dictionary", comment: "ユーザー辞書")
    /// 注釈がつけられた辞書のID。現状はユーザー辞書以外はファイル名になっておりSKK-JISYO.Lなどになる。
    let dictId: FileDict.ID
    let text: String
}

/// 辞書に登録する言葉。
///
/// - NOTE: 将来プログラム辞書みたいな機能が増えるかもしれない。
struct Word: Hashable {
    typealias Word = String
    let word: Word
    /// 送り仮名ブロックのひらがな ("った" のように2文字以上のことがある)。送り仮名がなければnilで、空文字列にはならない
    let okuri: String?
    let annotation: Annotation?

    /// - Parameter okuri: 送り仮名。空文字列の場合は送り仮名なし (nil) として扱う
    init(_ word: Self.Word, okuri: String? = nil, annotation: Annotation? = nil) {
        self.word = word
        self.annotation = annotation
        self.okuri = okuri?.isEmpty == true ? nil : okuri
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(word)
        if let okuri {
            hasher.combine(okuri)
        }
    }
}
