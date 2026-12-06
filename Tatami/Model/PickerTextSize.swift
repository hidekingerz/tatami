// Tatami/Model/PickerTextSize.swift
import Foundation
import SwiftUI

/// ピッカーの文字サイズ。倍率でフォントと余白とグリフをまとめて拡大する。fuda の `PanelTextSize` と同じ段階と倍率。
enum PickerTextSize: String, CaseIterable, Identifiable, Sendable {
    case standard
    case large
    case extraLarge

    static let defaultsKey = "picker.textSize"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .standard: "標準"
        case .large: "大"
        case .extraLarge: "特大"
        }
    }

    var scale: CGFloat {
        switch self {
        case .standard: 1.0
        case .large: 1.2
        case .extraLarge: 1.4
        }
    }

    /// 保存された文字サイズ。未設定や不正な値は大（fuda の初期値と同じ）。
    static func current(_ defaults: UserDefaults = .standard) -> PickerTextSize {
        PickerTextSize(rawValue: defaults.string(forKey: defaultsKey) ?? "") ?? .large
    }
}

private struct PickerTextScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1.0
}

extension EnvironmentValues {
    /// ピッカーの中身に掛ける文字サイズの倍率。
    var pickerTextScale: CGFloat {
        get { self[PickerTextScaleKey.self] }
        set { self[PickerTextScaleKey.self] = newValue }
    }
}
