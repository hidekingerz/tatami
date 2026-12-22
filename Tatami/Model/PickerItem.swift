// Tatami/Model/PickerItem.swift
import Foundation

/// ピッカーの 1 行。レイアウトセットか、区画 1 つ。
enum PickerItem: Hashable, Identifiable, Sendable {
    case set(LayoutSet)
    case region(SnapAction)

    var id: String {
        switch self {
        case .set(let set): "set:\(set.id.uuidString)"
        case .region(let action): "region:\(action.rawValue)"
        }
    }

    var setValue: LayoutSet? {
        if case .set(let set) = self { set } else { nil }
    }

    var region: SnapAction? {
        if case .region(let action) = self { action } else { nil }
    }

    /// 行の見出し。選択が動いたときに VoiceOver で読み上げる。
    var title: String {
        switch self {
        case .set(let set): set.name
        case .region(let action): action.title
        }
    }
}

