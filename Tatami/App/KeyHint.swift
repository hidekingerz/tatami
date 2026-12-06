// Tatami/App/KeyHint.swift
import SwiftUI

/// キーをチップで、意味を secondary の文字で並べるヒント。fuda のパネルの `KeyHint` と同じ見た目。
/// 文字の大きさは周りの `.font` を受け継ぎ、キーのチップだけ文字サイズの倍率で決める。
struct KeyHint: View {
    @Environment(\.pickerTextScale) private var scale
    let key: String
    let label: String

    var body: some View {
        HStack(spacing: 4) {
            Text(key)
                .font(.system(size: 10 * scale, weight: .medium, design: .rounded))
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(RoundedRectangle(cornerRadius: 3).fill(.quaternary))
            Text(label)
                .foregroundStyle(.secondary)
        }
    }
}
