// Tatami/App/KeyChip.swift
import SwiftUI

/// 割当キーの表記を角丸の地に載せた小さなチップ。ピッカーのセット行と区画行で共有する。
/// 選択行（アクセント色の塗り）の上では、コントラストを保つため白い文字をそのままの濃さで出す。
struct KeyChip: View {
    @Environment(\.pickerTextScale) private var scale
    let label: String
    let isSelected: Bool

    var body: some View {
        Text(label)
            .font(.system(size: 11 * scale, weight: .medium, design: .rounded))
            .foregroundStyle(isSelected ? Color.white : Color.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(isSelected ? Color.white.opacity(0.2) : Color.primary.opacity(0.08))
            )
            .accessibilityLabel("キー \(label)")
    }
}
