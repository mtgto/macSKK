// SPDX-FileCopyrightText: 2023 mtgto <hogerappa@gmail.com>
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// 注釈表示
struct AnnotationView: View {
    @Binding var annotations: [Annotation]
    @Binding var systemAnnotation: String?
    @Binding var font: Font
    @Environment(\.colorScheme) var colorScheme

    /// 1つの辞書の注釈
    private struct DictAnnotations {
        let dictId: FileDict.ID
        var texts: [String]
    }

    /// 注釈を辞書ごとにまとめる
    private var annotationsByDict: [DictAnnotations] {
        var result: [DictAnnotations] = []
        for annotation in annotations {
            if let index = result.firstIndex(where: { $0.dictId == annotation.dictId }) {
                result[index].texts.append(annotation.text)
            } else {
                result.append(DictAnnotations(dictId: annotation.dictId, texts: [annotation.text]))
            }
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading) {
            ScrollView {
                if let systemAnnotation {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading) {
                            Text("System Dict")
                                .font(font.bold())
                            Text(systemAnnotation)
                                .textSelection(.enabled)
                                .font(font)
                                // ↓ ダークモードではテキスト選択時に文字色が白から黒に変わってしまう問題があるので暫定対処
                                .foregroundColor(colorScheme == .dark ? .white : nil)
                                .fixedSize(horizontal: false, vertical: true)
                                .layoutPriority(1)
                                .padding(.leading)
                        }
                        Spacer()
                    }
                }
                HStack(alignment: .top) {
                    VStack(alignment: .leading) {
                        ForEach(annotationsByDict, id: \.dictId) { dictAnnotations in
                            Text(dictAnnotations.dictId)
                                .font(font.bold())
                            ForEach(Array(dictAnnotations.texts.enumerated()), id: \.offset) { _, text in
                                Text(text)
                                    .textSelection(.enabled)
                                    .font(font)
                                    .foregroundColor(colorScheme == .dark ? .white : nil)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .layoutPriority(1)
                                    .padding(.leading)
                            }
                        }
                    }
                    Spacer()
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

struct AnnotationView_Previews: PreviewProvider {
    static let annotationFont: Font = .system(size: CGFloat(13))
    static var previews: some View {
        AnnotationView(
            annotations: .constant([Annotation(dictId: "SKK-JISYO.L", text: "これは辞書の注釈です。")]),
            systemAnnotation: .constant(nil),
            font: .constant(annotationFont)
        )
        .frame(width: 300)
        .previewDisplayName("SKK辞書の注釈のみ")
        AnnotationView(
            annotations: .constant([Annotation(dictId: "SKK-JISYO.L", text: "これは辞書の注釈です。"),
                                    Annotation(dictId: Annotation.userDictId, text: "これはユーザー辞書の注釈です。")]),
            systemAnnotation: .constant(nil),
            font: .constant(annotationFont)
        )
        .frame(width: 300)
        .previewDisplayName("SKK辞書の注釈 + ユーザー辞書の注釈")
        AnnotationView(
            annotations: .constant([Annotation(dictId: "SKK-JISYO.L", text: "これは辞書の注釈です。"),
                                    Annotation(dictId: Annotation.userDictId, text: "これはユーザー辞書の注釈です。"),
                                    Annotation(dictId: "SKK-JISYO.L", text: "これは同じ辞書の別の注釈です。")]),
            systemAnnotation: .constant(nil),
            font: .constant(annotationFont)
        )
        .frame(width: 300)
        .previewDisplayName("同じ辞書の複数の注釈")
        AnnotationView(
            annotations: .constant([Annotation(dictId: "SKK-JISYO.L", text: "これは辞書の注釈です。")]),
            systemAnnotation: .constant(String(repeating: "これはシステム辞書の注釈です。", count: 10)),
            font: .constant(annotationFont)
        )
        .frame(width: 300)
        .previewDisplayName("SKK辞書の注釈 & システム辞書の注釈")
        AnnotationView(
            annotations: .constant([]),
            systemAnnotation: .constant(String(repeating: "これはシステム辞書の注釈です。", count: 10)),
            font: .constant(annotationFont)
        )
        .frame(width: 300)
        .previewDisplayName("システム辞書のみ")
        AnnotationView(
            annotations: .constant([]),
            systemAnnotation: .constant(nil),
            font: .constant(annotationFont)
        )
        .frame(width: 300)
        .previewDisplayName("注釈なし")
        AnnotationView(
            annotations: .constant([Annotation(dictId: "SKK-JISYO.L", text: "フォントサイズ19")]),
            systemAnnotation: .constant(nil),
            font: .constant(.system(size: 19))
        )
        .frame(width: 300)
        .previewDisplayName("フォントサイズ19")
    }
}
